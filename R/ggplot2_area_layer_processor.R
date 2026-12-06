#' ggplot2 Area Layer Processor
#'
#' Processes `geom_area()` into MAIDR's `area`, `stacked_area` and
#' `stacked_normalized_area` layers.
#'
#' Before this processor existed these layers fell through to
#' `Ggplot2UnknownLayerProcessor`, so an area chart carried no data at all.
#'
#' ## Why not read it as a line
#'
#' In a stacked area chart the band's **top edge** is a cumulative total while
#' the band's **height** is the series' own value. A line layer announces one
#' number per point with nothing to say which of those two it is, so the type
#' exists to keep them apart: MAIDR's area trace announces the series' value
#' and reports the running total beside it.
#'
#' ## The two traps in ggplot2's built data
#'
#' **`y` is not the value.** ggplot2 stacks by computing absolute band edges,
#' so `ymin`/`ymax` are the cumulative positions and `y` is the top edge. The
#' series' own value is `ymax - ymin`, and MAIDR sums the series itself to
#' reach the total. Emitting `y` would hand it a cumulative number to
#' accumulate again, announcing totals that grow with the number of series
#' rather than with the data.
#'
#' **Most of the rows are not data.** `geom_area()` defaults to
#' `stat = "align"`, which inserts interpolation vertices so the bands stack
#' cleanly and closes each polygon on the baseline. A four-point, two-series
#' chart produces twenty-four rows:
#'
#' ```
#'        x      y  ymin   ymax group align_padding
#'  1999.997  0.000 0.000  0.000     1          TRUE
#'  2000.000  5.000 2.000  5.000     1         FALSE
#'  2000.003  5.009 2.003  5.009     1         FALSE   <- not a data point
#'  2000.997  7.991 2.997  7.991     1         FALSE   <- not a data point
#' ```
#'
#' Read whole, a chart of four years announces twelve points per series,
#' including a reading of `5.009` at "year 2000.003" -- a value the data does
#' not hold at an x the chart does not have. `align_padding` does **not**
#' identify them: it marks only the two baseline-closing vertices.
#'
#' The rows that are data are those whose `x` the layer's own data carries,
#' which is verified to give the same answer as `stat = "identity"`.
#'
#' @keywords internal
Ggplot2AreaLayerProcessor <- R6::R6Class(
  "Ggplot2AreaLayerProcessor",
  inherit = Ggplot2LineLayerProcessor,
  public = list(
    #' @description Process the area layer.
    #' @param plot The ggplot2 object
    #' @param layout Layout information
    #' @param built Built plot data (optional)
    #' @param gt Gtable object (optional)
    #' @param grob_id Grob ID for faceted plots (optional)
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @param panel_ctx Panel context for panel-scoped selectors (optional)
    #' @return List with data, axes and type
    process = function(plot,
                       layout,
                       built = NULL,
                       gt = NULL,
                       grob_id = NULL,
                       panel_id = NULL,
                       panel_ctx = NULL) {
      if (is.null(built)) {
        built <- ggplot2::ggplot_build(plot)
      }

      layer_data <- self$get_layer_built_data(built, panel_id)
      series <- self$extract_series(built, layer_data, panel_id)

      axes <- self$extract_layer_axes(plot, layout)
      axes <- self$attach_fill_axis(plot, built, axes, panel_id)
      type <- self$resolve_area_type(plot, series)
      if (identical(type, "stacked_area")) {
        self$warn_nonadditive_stack(built, panel_id)
      }

      list(
        data = series,
        selectors = self$generate_selectors(plot, gt, panel_ctx, length(series)),
        title = if (!is.null(layout$title)) layout$title else "",
        axes = axes,
        type = type
      )
    },

    #' @description Warn when a stack's drawn top is not the sum of its bands.
    #'
    #' ggplot2 stacks bands after the y scale transforms them. Under
    #' `scale_y_log10()`, bands of 10 and 100 stack as 1 + 2 = 3, so the top
    #' is drawn at 1000, their product. MAIDR computes the total itself and
    #' announces the sum, 110, which is the data's total. The warning tells
    #' the author that the drawing and the total differ, and names
    #' `coord_transform()`, which stacks in data units. A scale that adds,
    #' such as `scale_y_reverse()`, does not warn.
    #'
    #' @param built Built plot data
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @return NULL, invisibly
    warn_nonadditive_stack = function(built, panel_id = NULL) {
      transformation <- panel_transformation(built, "y", panel_id)
      if (!transformation_adds(transformation)) {
        name <- transformation$name
        named <- if (is.character(name) && length(name) == 1L) paste0(" (", name, ")") else ""
        rlang::warn(
          paste0(
            "A stacked area is drawn under a y scale that does not add", named,
            ": ggplot2 stacks the bands after transforming them, so the top of ",
            "the stack is not drawn at their total. MAIDR reads each band's value ",
            "and their sum. Use `coord_transform(y = ...)` instead of the scale ",
            "to draw the stack at its total."
          ),
          class = "maidr_nonadditive_stack"
        )
      }
      invisible(NULL)
    },

    #' @description One selector per band, so navigation highlights a band.
    #'
    #' `geom_area` draws each series as its own `geom_ribbon.gTree` holding a
    #' filled `GRID.polygon`, which is the granularity the consumer wants:
    #' `AreaTrace` extends the line trace, whose multi-series highlight needs
    #' one selector per series and discards a list whose length disagrees.
    #'
    #' The polygon rather than the outline polyline each ribbon also draws:
    #' the band is the mark a reader is being pointed at, and outlining it
    #' would highlight a hairline around the shape instead of the shape.
    #'
    #' The existing curve machinery does not transfer.
    #' `Ggplot2LineLayerProcessor$curve_selectors()` counts curves inside one
    #' auto-named polyline grob, and `layer_polyline_grobs()` deliberately
    #' skips geom-named gTrees to avoid miscounting -- an area layer being
    #' exactly the shape that helper excludes.
    #'
    #' Emits nothing rather than a short or mispaired list, for the reason
    #' every processor here gives: the caller can tell an empty selector list
    #' apart from a wrong one, and a user cannot.
    #'
    #' @param plot The ggplot2 object
    #' @param gt Gtable object
    #' @param panel_ctx Panel context for panel-scoped selector generation
    #' @param n_series How many bands the data reports
    #' @return A list of selectors, one per band, or an empty list
    generate_selectors = function(plot, gt = NULL, panel_ctx = NULL,
                                  n_series = 0L) {
      if (is.null(gt) || n_series < 1L) {
        return(list())
      }

      tree <- tryCatch(
        self$find_layer_grob_tree(plot, gt, panel_ctx),
        error = function(e) NULL
      )
      if (is.null(tree) || !inherits(tree, "gTree")) {
        return(list())
      }

      polygons <- self$band_polygon_names(tree)
      if (length(polygons) != n_series) {
        # A band the geom did not draw, or one it drew twice. Either way the
        # pairing between series and mark is no longer positional, and a
        # highlight that lands on the neighbouring band is worse than none.
        return(list())
      }

      lapply(polygons, function(name) {
        # gridSVG suffixes the grob's group with ".1" and puts the drawn
        # element inside it.
        paste0("#", gsub("\\.", "\\\\.", paste0(name, ".1")), " polygon")
      })
    },

    #' @description Names of the band polygon grobs inside a grob, in draw
    #' order, which is series order.
    #'
    #' Matches the auto-generated `GRID.polygon.N` name exactly rather than by
    #' prefix, so a theme element's own polygon -- named after the element,
    #' not after grid's counter -- cannot be collected as a band. Anchoring
    #' both ends is what keeps this from widening the way a `grepl` on a bare
    #' prefix would.
    #'
    #' @param grob A grob to walk
    #' @return Character vector of grob names
    band_polygon_names = function(grob) {
      out <- character(0)
      if (!is.null(grob$name) && grepl("^GRID\\.polygon\\.\\d+$", grob$name)) {
        out <- c(out, grob$name)
      }
      if (inherits(grob, "gTree")) {
        for (child in grob$children) {
          out <- c(out, self$band_polygon_names(child))
        }
      }
      if (inherits(grob, "gList")) {
        for (i in seq_along(grob)) {
          out <- c(out, self$band_polygon_names(grob[[i]]))
        }
      }
      out
    },

    #' @description Decide which of the three area types this layer is.
    #'
    #' `position = "fill"` rescales every column to a common height, so a
    #' band's height is its share of that column and every column totals 1 by
    #' construction. Reading that as a plain stacked area would announce the
    #' shares as if they were values and imply the columns have equal totals,
    #' which is the one thing a filled chart is drawn to deny -- the same
    #' distinction `stacked_normalized_bar` draws for bars.
    #'
    #' A single series has nothing stacked on it whatever its position, so it
    #' is a plain area: announcing a running total equal to the value at every
    #' point would be noise.
    #'
    #' @param plot The ggplot2 object
    #' @param series The emitted series
    #' @return One of "area", "stacked_area", "stacked_normalized_area"
    resolve_area_type = function(plot, series) {
      layer <- self$get_own_layer(plot)
      position <- if (is.null(layer)) NULL else class(layer$position)[1]

      if (identical(position, "PositionFill")) {
        return("stacked_normalized_area")
      }
      if (length(series) > 1) {
        return("stacked_area")
      }
      "area"
    },

    #' @description Build the MAIDR series for this layer.
    #'
    #' Emits each series' **own** value rather than the cumulative band top,
    #' because MAIDR's area trace sums the series to reach the running total
    #' and announces the two separately.
    #'
    #' @param built Built plot data
    #' @param layer_data This layer's computed rows
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @return A list of series, each a list of MAIDR points
    extract_series = function(built, layer_data, panel_id = NULL) {
      rows <- self$drop_alignment_vertices(built, layer_data, panel_id)
      if (is.null(rows) || nrow(rows) == 0) {
        return(list())
      }

      group_col <- if ("group" %in% names(rows)) "group" else NULL
      groups <- if (is.null(group_col)) rep(1L, nrow(rows)) else rows[[group_col]]
      labels <- self$resolve_series_labels(built, rows, panel_id)
      filled <- self$is_filled(built)

      series <- list()
      for (key in unique(groups)) {
        subset <- rows[groups == key, , drop = FALSE]
        subset <- subset[order(subset$x), , drop = FALSE]
        label <- labels[[as.character(key)]]
        xs <- self$x_values(built, subset$x, panel_id)
        # The band's height, not its top edge, in data units.
        heights <- vapply(
          seq_len(nrow(subset)),
          function(i) self$band_height(subset, i),
          numeric(1)
        )
        ys <- if (filled) heights else self$y_values(built, heights, panel_id)

        points <- vector("list", nrow(subset))
        for (i in seq_len(nrow(subset))) {
          point <- list(
            x = xs[[i]],
            y = ys[[i]]
          )
          if (!is.null(label) && nzchar(label)) {
            point$z <- label
          }
          points[[i]] <- point
        }
        series[[length(series) + 1L]] <- points
      }

      series
    },

    #' @description Keep only the rows the chart was given.
    #'
    #' `StatAlign` inserts interpolation vertices and baseline-closing
    #' vertices, neither of which is an observation. The rows that are data are
    #' those whose `x` appears in the layer's own data; that filter is verified
    #' to give the same rows `stat = "identity"` produces.
    #'
    #' A layer whose x values cannot be recovered keeps every row rather than
    #' losing the chart -- a noisy reading being better than none -- which is
    #' why this returns the input unchanged rather than empty when the lookup
    #' fails.
    #'
    #' The built x is in the scale's transformed space, so the data's values
    #' are matched there too (`source_x_values()`).
    #'
    #' @param built Built plot data
    #' @param layer_data This layer's computed rows
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @return The data-bearing rows
    drop_alignment_vertices = function(built, layer_data, panel_id = NULL) {
      if (is.null(layer_data) || !"x" %in% names(layer_data)) {
        return(layer_data)
      }

      source_x <- self$source_x_values(built, panel_id)
      if (is.null(source_x)) {
        # The lookup failed and the axis could be anything. Filtering on a
        # rule chosen for one kind of axis would drop real rows from the
        # other, so keep the layer whole -- a noisy reading, but not a wrong
        # one.
        return(layer_data)
      }

      keep <- if (identical(source_x$kind, "discrete")) {
        # A discrete axis sits on whole-numbered positions assigned by the
        # scale, and `StatAlign`'s inserted vertices do not, so the integers
        # are the rows the chart was given.
        layer_data$x == round(layer_data$x)
      } else if (length(source_x$values) == 0) {
        return(layer_data)
      } else {
        layer_data$x %in% source_x$values
      }

      if (!any(keep, na.rm = TRUE)) {
        return(layer_data)
      }
      layer_data[which(keep), , drop = FALSE]
    },

    #' @description Read the x values the layer was given, before any stat.
    #'
    #' Reports a discrete axis as such rather than guessing its positions:
    #' those are assigned by the scale, and reconstructing them from the data
    #' column would drift the moment a factor level appeared in one and not
    #' the other. The caller has an exact rule for that case.
    #'
    #' "Discrete" and "could not be read" are answered differently, because
    #' the caller must do different things with them. The integer rule that is
    #' exact for a discrete axis would silently drop the fractional rows of a
    #' continuous one. An x mapped through an expression -- `aes(x = year /
    #' 2)`, `aes(x = d + 0)` -- names no column, and is read from the values
    #' the mapping gives on the data, as ggplot2 evaluates it. Read as "could
    #' not be read", it kept every vertex `StatAlign` adds, and a date axis
    #' wrote those a few minutes either side of a day as that day again.
    #' Dates and date-times are built as their numbers, so they are matched
    #' as numbers.
    #'
    #' ggplot2 transforms x before the stat runs, so under `scale_x_log10()`,
    #' `scale_x_sqrt()` or `scale_x_reverse()` the built x is the transformed
    #' value. Matched in data units, nothing matched, and the area kept every
    #' vertex `StatAlign` adds (#450). The values are put through the panel's
    #' transformation, the same function on the same values ggplot2 applied,
    #' so they match exactly. A value the transformation sends out of range,
    #' as `log10(0)`, is one ggplot2 drops too.
    #'
    #' @param built Built plot data
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @return `list(kind = "discrete")`, `list(kind = "numeric", values =)`,
    #'   or NULL when the axis could not be read at all
    source_x_values = function(built, panel_id = NULL) {
      plot <- built$plot
      if (is.null(plot)) {
        return(NULL)
      }

      index <- self$get_layer_index()
      layer <- if (!is.null(index) && index >= 1L &&
        index <= length(plot$layers)) {
        plot$layers[[index]]
      } else {
        NULL
      }

      data <- if (!is.null(layer) && is.data.frame(layer$data) &&
        nrow(layer$data) > 0) {
        layer$data
      } else {
        plot$data
      }
      if (!is.data.frame(data) || nrow(data) == 0) {
        return(NULL)
      }

      mapping <- if (!is.null(layer)) layer$mapping else NULL
      x_mapping <- if (!is.null(mapping) && !is.null(mapping$x)) {
        mapping$x
      } else {
        plot$mapping$x
      }
      column <- self$mapped_column(x_mapping)
      values <- if (!is.null(column) && column %in% names(data)) {
        data[[column]]
      } else if (!is.null(x_mapping)) {
        tryCatch(rlang::eval_tidy(x_mapping, data = data), error = function(e) NULL)
      }
      if (is.null(values) || length(values) != nrow(data)) {
        return(NULL)
      }

      if (inherits(values, c("Date", "POSIXt"))) {
        return(list(kind = "numeric", values = unique(as.numeric(values))))
      }
      if (is.numeric(values)) {
        transformation <- panel_transformation(built, "x", panel_id)
        if (!is.null(transformation) && is.function(transformation$transform)) {
          values <- tryCatch(
            transformation$transform(values),
            error = function(e) NULL
          )
          if (!is.numeric(values)) {
            return(NULL)
          }
          values <- values[is.finite(values)]
        }
        return(list(kind = "numeric", values = unique(as.numeric(values))))
      }

      # A discrete x is drawn at integer positions assigned by the *scale*,
      # not by the data, so reconstructing them from the column would go wrong
      # the moment a factor level is present in one and absent from the other.
      # Naming the kind lets the caller apply the rule that needs no
      # reconstruction: whatever positions the scale chose, they are whole
      # numbers, and `StatAlign`'s inserted vertices are not.
      list(kind = "discrete")
    },

    #' @description The band's own height at one row.
    #'
    #' Falls back to `y` when the edges are absent, since an unstacked layer
    #' whose baseline is the axis draws a band of exactly that height. The
    #' height is in the scale's units; `y_values()` returns it to data units.
    #'
    #' @param rows The rows of one series
    #' @param i Which row
    #' @return The series' value at that row, in the scale's units
    band_height = function(rows, i) {
      has_edges <- all(c("ymin", "ymax") %in% names(rows))
      if (has_edges && is.finite(rows$ymin[i]) && is.finite(rows$ymax[i])) {
        return(as.numeric(rows$ymax[i] - rows$ymin[i]))
      }
      if ("y" %in% names(rows)) {
        return(as.numeric(rows$y[i]))
      }
      NA_real_
    },

    #' @description Name each series after its fill level.
    #' @param built Built plot data
    #' @param rows This layer's data-bearing rows
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @return A named list of group key to label
    resolve_series_labels = function(built, rows, panel_id = NULL) {
      labels <- list()
      if (!"group" %in% names(rows)) {
        return(labels)
      }

      levels <- self$fill_levels(built)
      for (key in unique(rows$group)) {
        index <- suppressWarnings(as.integer(key))
        if (!is.na(index) && index >= 1 && index <= length(levels)) {
          labels[[as.character(key)]] <- as.character(levels[index])
        }
      }
      labels
    },

    #' @description The fill levels, in the order ggplot2 numbered the groups.
    #'
    #' ggplot2 numbers the groups in `add_group()` from the values the fill
    #' mapping gives on the data: the levels present, in a factor's order, or
    #' sorted. A scale's `limits` play no part, and a level no row holds
    #' numbers no group, so the levels are read from those values -- a
    #' column, or an expression such as `factor(wt %% 2)` -- and never from
    #' the scale.
    #'
    #' The values are those of the layer, as ggplot2 evaluates them: the
    #' layer's own fill mapping, else the plot's unless
    #' `inherit.aes = FALSE`, on the data the layer draws
    #' (`Layer$layer_data()`): its own `data`, the plot's data passed through
    #' a `data` function, or else the plot's data. Read from the plot's data
    #' and mapping, a layer with data or a fill of its own named its series
    #' after levels it does not draw, or named none (#449).
    #' @param built Built plot data
    #' @return A character vector of levels, possibly empty
    fill_levels = function(built) {
      plot <- built$plot
      layer <- self$get_own_layer(plot)
      if (is.null(layer)) {
        return(character(0))
      }
      mapping <- layer$mapping$fill
      if (is.null(mapping) && !isFALSE(layer$inherit.aes)) {
        mapping <- plot$mapping$fill
      }
      if (is.null(mapping)) {
        return(character(0))
      }

      data <- tryCatch(layer$layer_data(plot$data), error = function(e) NULL)
      if (!is.data.frame(data) || nrow(data) == 0) {
        return(character(0))
      }

      # A mapping that cannot be evaluated on the data names no series, as
      # a layer with no fill names none.
      values <- tryCatch(
        rlang::eval_tidy(mapping, data = data),
        error = function(e) NULL
      )
      if (is.null(values)) {
        return(character(0))
      }
      if (is.factor(values)) levels(droplevels(values)) else sort(unique(as.character(values)))
    },

    #' @description Add the legend title as the z axis, when there is one.
    #' @param plot The ggplot2 object
    #' @param built Built plot data
    #' @param axes The axes assembled so far
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @return The axes, with `z` added when a fill legend exists
    attach_fill_axis = function(plot, built, axes, panel_id = NULL) {
      # Only a mapped fill draws a legend. A scale or `labs()` given for a
      # fill the layer does not map titles nothing the chart shows
      # (`resolve_legend_label()`).
      layer <- plot$layers[[self$get_layer_index()]]
      mapped <- !is.null(layer$mapping$fill) ||
        (!isFALSE(layer$inherit.aes) && !is.null(plot$mapping$fill))
      if (!mapped) {
        return(axes)
      }
      label <- resolve_legend_label(
        plot = plot,
        built = built,
        aes_names = "fill"
      )
      if (!is.null(label) && nzchar(label)) {
        axes$z <- list(label = label)
      }
      axes
    },

    #' @description Name the source column an aesthetic is mapped to.
    #'
    #' `aes(x = factor(year))` maps a call rather than a bare name, and the
    #' column the data actually holds is its argument -- so the call is
    #' unwrapped rather than labelled, which would give `"factor(year)"` and
    #' match nothing. Any other expression names no column
    #' (`mapping_column()`).
    #'
    #' @param quo The mapped quosure, or NULL
    #' @return The column name, or NULL when there is no mapping
    mapped_column = function(quo) {
      mapping_column(quo)
    },

    #' @description The x of each point of a band, as the payload carries it.
    #'
    #' ggplot2 builds a date axis in days since 1970 and a date-time axis in
    #' seconds, and a band over either read those numbers: "t is
    #' 1,767,243,600" where a line over the same column read the date-time.
    #' A date or date-time is read back through the scale and written as a
    #' line writes it (`time_text()`), so a move between the two lands on the
    #' same x. Any other x is written in data units (`scalar()`): under
    #' `scale_x_log10()` a band built at 0.30103 is written at 2, as a point
    #' layer writes it (#158). The area had written the built number, so it
    #' read a log axis in logarithms and a reversed one in negatives (#450).
    #'
    #' @param built Built plot data
    #' @param x The band's built x values
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @return A list with one x per value
    x_values = function(built, x, panel_id = NULL) {
      values <- untransform_positions(x, built, "x", panel_id)
      if (inherits(values, c("Date", "POSIXt"))) {
        return(as.list(time_text(values)))
      }
      lapply(values, self$scalar)
    },

    #' @description Put each band's height into data units.
    #'
    #' ggplot2 transforms y before the stat and stacks after it, so a band's
    #' height in the built data is the transformed value: `log10(100) = 2`
    #' under `scale_y_log10()`, and `-y` under `scale_y_reverse()`. The
    #' panel's inverse returns it to the value the band was drawn from. The
    #' area had written the height as built, so a band of 100 read 2 on a log
    #' axis (#457). A date or date-time y has no value to restore, since a
    #' height of 3 days is not the date 3 days after the epoch, so it keeps
    #' the height.
    #'
    #' @param built Built plot data
    #' @param heights The bands' heights, in the scale's units
    #' @param panel_id Panel ID for faceted plots (optional)
    #' @return A numeric vector of values, one per height
    y_values = function(built, heights, panel_id = NULL) {
      restored <- untransform_positions(heights, built, "y", panel_id)
      if (!is.numeric(restored) || inherits(restored, c("Date", "POSIXt", "difftime"))) {
        return(heights)
      }
      as.numeric(restored)
    },

    #' @description Whether the layer is stacked to proportions.
    #'
    #' A `position_fill()` band is a share of its stack, which has no data
    #' units to restore, so its height is written as built.
    #'
    #' @param built Built plot data
    #' @return TRUE when the layer's position is `PositionFill`
    is_filled = function(built) {
      layer <- self$get_own_layer(built$plot)
      !is.null(layer) && inherits(layer$position, "PositionFill")
    },

    #' @description Convert one coordinate to a JSON-safe scalar.
    #' @param value A coordinate read off the built data
    #' @return A number, or a string when the coordinate is not numeric
    scalar = function(value) {
      if (is.factor(value)) {
        return(as.character(value))
      }
      if (is.numeric(value)) {
        return(as.numeric(value))
      }
      as.character(value)
    }
  )
)
