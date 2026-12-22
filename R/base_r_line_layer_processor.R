#' Base R Line Plot Layer Processor
#'
#' @description
#' Processes Base R line plot layers based on recorded plot calls
#'
#' @keywords internal
BaseRLineLayerProcessor <- R6::R6Class(
  "BaseRLineLayerProcessor",
  inherit = LayerProcessor,
  public = list(
    #' @description Process the layer: read its data, selectors, axis titles and main title from
    #'   the recorded call
    #' @param plot Unused; present for the processor interface
    #' @param layout Unused; present for the processor interface
    #' @param built Unused; present for the processor interface
    #' @param gt Gtable of the replayed drawing, searched for selectors (optional)
    #' @param grob_id Unused; present for the processor interface
    #' @param panel_id Unused; present for the processor interface
    #' @param panel_ctx Unused; present for the processor interface
    #' @param layer_info Layer information with the recorded call
    #' @return List describing the layer for the MAIDR payload
    process = function(plot,
                       layout,
                       built = NULL,
                       gt = NULL,
                       grob_id = NULL,
                       panel_id = NULL,
                       panel_ctx = NULL,
                       layer_info = NULL) {
      data <- self$extract_data(layer_info)
      selectors <- self$generate_selectors(layer_info, gt)
      axes <- self$extract_axis_titles(layer_info)
      title <- self$extract_main_title(layer_info)

      # A line titled Recall against Precision is a precision-recall curve
      # by its own names (`titled_pr_curve()`); an `abline()` is a reference
      # drawn over the chart, never a curve.
      pr_curve <- !identical(layer_info$function_name, "abline") &&
        titled_pr_curve(axes, data)

      list(
        data = data,
        selectors = selectors,
        type = if (pr_curve) "pr_curve" else "line",
        title = title,
        axes = axes
      )
    },
    #' @description Whether the plot data must be reordered before drawing; a Base R layer is read
    #'   from the recorded call and never is
    #' @return FALSE
    needs_reordering = function() {
      FALSE
    },
    #' @description One series per line: a vector, each column of a matrix, a time series, or the
    #'   endpoints of `abline()`
    #' @param layer_info Layer information with the recorded call
    #' @return List of series
    extract_data = function(layer_info) {
      if (is.null(layer_info)) {
        return(list())
      }

      plot_call <- layer_info$plot_call
      args <- plot_call$args
      function_name <- layer_info$function_name

      # Handle abline() calls for regression lines
      if (function_name == "abline") {
        return(self$extract_abline_data(layer_info))
      }

      # curve()'s own arguments hold no coordinates -- the first one is an
      # unevaluated expression -- so the wrapper stores the x/y curve()
      # returned after drawing them. See curve_recorded_values().
      curve_data <- args$.maidr_curve_data
      if (!is.null(curve_data)) {
        return(self$extract_single_line_data(
          curve_data$x,
          curve_data$y,
          self$name_x_ticks(curve_data$x, layer_info)
        ))
      }

      # Resolve x/y the way plot()/lines() do: named args win, then the
      # first two UNNAMED arguments. Positional args[[2]] would grab
      # graphical parameters instead (plot(x, type = "l") -> y = "l") and
      # crash for single-argument calls like lines(v).
      xy <- resolve_xy_args(args)
      x <- xy$x
      y <- xy$y

      if (is.null(x) || is.language(x) || is.language(y)) {
        # Formula interface / NSE-recorded expressions carry no plottable
        # values here; emit no points rather than garbage.
        return(list())
      }

      is_multiline <- is.matrix(y) || (is.array(y) && length(dim(y)) == 2)

      # matplot()/matlines()/matpoints() draw one series per COLUMN against
      # the row index, so a lone matrix argument is a set of series, not an
      # xy.coords pair. Letting xy.coords() interpret it would read a
      # two-column matrix as x = column 1, y = column 2 -- discarding every
      # series but one and announcing series 1's values as x coordinates.
      # plot()/lines() keep the xy.coords reading, which is correct there.
      matrix_series_call <- function_name %in%
        c("matplot", "matlines", "matpoints")

      if (
        is.null(y) &&
          matrix_series_call &&
          (is.matrix(x) || (is.array(x) && length(dim(x)) == 2))
      ) {
        y <- x
        x <- seq_len(nrow(y))
        is_multiline <- TRUE
      }

      if (is.null(y) && !is_multiline) {
        # Single-vector call (plot(v, type = "l"), lines(v)):
        # x becomes the index and the vector supplies the y values.
        coords <- tryCatch(
          grDevices::xy.coords(x, NULL),
          error = function(e) NULL
        )
        if (is.null(coords)) {
          return(list())
        }
        x <- coords$x
        y <- coords$y
      }

      # The names the author gave the x ticks the points sit on.
      x_labels <- self$name_x_ticks(x, layer_info)

      series <- if (is_multiline) {
        self$extract_multiline_data(x, y, x_labels)
      } else {
        self$extract_single_line_data(x, y, x_labels)
      }
      self$name_y_ticks(series, layer_info)
    },
    #' @description Name each point after the tick of a y axis the author
    #'   named that it sits on
    #'
    #' `axis(2, at = 1:5, labels = c("N3", "N2", "N1", "REM", "Awake"))`
    #' draws a y axis that codes an ordered category with a number, as a
    #' hypnogram's sleep stages. When every point sits on one of those ticks
    #' (`tick_names_at()`), each carries the tick's name as its `label`, which
    #' is announced in place of the number, as a factor's level is on a
    #' ggplot2 line; `y` stays the number, which places the tone and the
    #' braille.
    #'
    #' @param series List of series, as `extract_single_line_data()` and
    #'   `extract_multiline_data()` return them
    #' @param layer_info Layer information containing group data
    #' @return The series, every point named where every point can be
    name_y_ticks = function(series, layer_info) {
      ticks <- self$get_axis_ticks(layer_info, axis_side = 2)
      if (is.null(ticks) || length(series) == 0) {
        return(series)
      }
      sizes <- vapply(series, length, integer(1))
      y <- unlist(lapply(series, function(points) {
        vapply(points, function(point) {
          if (length(point$y) == 1L) as.numeric(point$y) else NA_real_
        }, numeric(1))
      }))
      tick_names <- tick_names_at(y, ticks$at, ticks$labels)
      if (is.null(tick_names)) {
        return(series)
      }
      before <- cumsum(sizes) - sizes
      lapply(seq_along(series), function(s) {
        points <- series[[s]]
        for (i in seq_along(points)) {
          name <- tick_names[before[s] + i]
          if (!is.na(name)) {
            points[[i]]$label <- name
          }
        }
        points
      })
    },
    #' @description The positions and names of the ticks an `axis()` call
    #'   drawn on this plot named with text
    #'
    #' A factor, or any other classed value, given as `labels` is drawn as
    #' the text `as.character()` makes of it, as R makes it
    #' (`grDevices::as.graphicsAnnot()`): a factor's values by their levels'
    #' names, a date as it prints.
    #' @param layer_info Layer information containing group data
    #' @param axis_side Which axis (1=bottom/x, 2=left/y, 3=top, 4=right)
    #' @return `list(at, labels)`, or NULL when no such call named its ticks
    get_axis_ticks = function(layer_info, axis_side = 2) {
      for (call in layer_info$group$low_calls) {
        if (identical(call$function_name, "axis") && !isTRUE(call$overlay)) {
          args <- call$args
          at <- args[["at"]]
          labels <- args[["labels"]]
          if (is.object(labels)) {
            labels <- as.character(labels)
          }
          if (identical(as.numeric(args[[1]]), as.numeric(axis_side)) &&
            is.character(labels) && is.numeric(at) && length(labels) == length(at)) {
            return(list(at = at, labels = labels))
          }
        }
      }
      NULL
    },
    #' @description The names of the x ticks an `axis()` call drawn on this
    #'   plot named, for the points that sit on them
    #'
    #' Each label names the tick at its `at`, as R draws it: under
    #' `axis(1, at = 1:12, labels = month.abb)` the point at 7 is July,
    #' whichever point it is. The labels were handed to the points in turn,
    #' the first label to the first point, so a line from July on was read
    #' from "Jan". The points are named only when every one of them sits on
    #' a named tick (`tick_names_at()`), as on the y axis
    #' (`name_y_ticks()`). Labels given without `at` name the ticks R puts
    #' where it chooses, which the recording does not keep, so they name no
    #' point.
    #' @param x The points' x positions
    #' @param layer_info Layer information containing group data
    #' @return A character vector as long as `x`, NA where a value is
    #'   missing, or NULL
    name_x_ticks = function(x, layer_info) {
      ticks <- self$get_axis_ticks(layer_info, axis_side = 1)
      if (is.null(ticks)) {
        return(NULL)
      }
      tick_names_at(x, ticks$at, ticks$labels)
    },
    #' @description The points of one line, pairing each x with its y
    #' @param x x positions
    #' @param y y values
    #' @param x_labels The names to announce in place of the x positions,
    #'   one per position (`name_x_ticks()`), or NULL
    #' @return List holding one series
    extract_single_line_data = function(x, y, x_labels = NULL) {
      data_points <- list()

      # Ensure x and y are same length
      n <- min(length(x), length(y))

      # Use custom axis labels if available, otherwise use x values
      use_labels <- !is.null(x_labels) && length(x_labels) >= n

      for (i in seq_len(n)) {
        x_value <- if (use_labels && !is.na(x_labels[i])) x_labels[i] else line_x_value(x[i])
        data_points[[i]] <- list(
          x = x_value,
          y = as.numeric(y[i])
        )
      }

      list(data_points)
    },
    #' @description One series per column of `y_matrix`, named after the columns
    #' @param x x positions
    #' @param y_matrix One column of y values per series
    #' @param x_labels The names to announce in place of the x positions,
    #'   one per position (`name_x_ticks()`), or NULL
    #' @return List of series
    extract_multiline_data = function(x, y_matrix, x_labels = NULL) {
      series_names <- colnames(y_matrix)
      if (is.null(series_names)) {
        series_names <- paste0("Col", seq_len(ncol(y_matrix)))
      }

      # Each column is a series
      series_list <- list()

      for (col_idx in seq_len(ncol(y_matrix))) {
        series_y <- y_matrix[, col_idx]
        series_name <- series_names[col_idx]

        series_points <- list()

        # Ensure x and y are same length
        n <- min(length(x), length(series_y))

        # Use custom axis labels if available, otherwise use x values
        use_labels <- !is.null(x_labels) && length(x_labels) >= n

        for (i in seq_len(n)) {
          x_value <- if (use_labels && !is.na(x_labels[i])) x_labels[i] else line_x_value(x[i])
          series_points[[i]] <- list(
            x = x_value,
            y = as.numeric(series_y[i]),
            z = as.character(series_name)
          )
        }

        series_list[[col_idx]] <- series_points
      }

      series_list
    },
    #' @description The axis titles, taken from the HIGH-level call for an overlay such as
    #'   `abline()`
    #' @param layer_info Layer information with the recorded call
    #' @return Canonical axes list
    extract_axis_titles = function(layer_info) {
      if (is.null(layer_info)) {
        return(build_axes())
      }

      function_name <- layer_info$function_name

      # For LOW-level calls (abline, lines, etc.), get axis labels from the HIGH call (plot(x, y))
      # since LOW-level functions don't have xlab/ylab parameters
      if (function_name %in% c("abline", "lines", "points")) {
        group <- layer_info$group
        if (!is.null(group) && !is.null(group$high_call)) {
          high_args <- group$high_call$args
          written <- written_axis_titles(group$high_call)
          return(build_axes(
            x = recorded_axis_label(high_args, "xlab", written$x),
            y = plot_ts_panel_title(group$high_call) %||%
              recorded_axis_label(high_args, "ylab", written$y)
          ))
        }
      }

      plot_call <- layer_info$plot_call
      args <- plot_call$args

      # curve() derives its labels internally (x name, deparsed
      # expression) rather than taking them from the call, so they are
      # recorded alongside the drawn points. An explicit xlab/ylab still
      # wins, exactly as it does inside curve().
      #
      # A line drawn by plot() is titled after how its arguments were
      # written, which the recorded call keeps (`written_axis_titles()`).
      # Nothing else here carries a default: a line drawn by matplot() runs
      # over whatever the caller measured, and the renderer's generic is the
      # honest answer, so no label is emitted. Several time series are drawn
      # a panel each, titled after their series (`plot_ts_panel_title()`).
      curve_labels <- args$.maidr_curve_data$labels
      written <- written_axis_titles(plot_call)

      build_axes(
        x = recorded_axis_label(args, "xlab", curve_labels$x %||% written$x),
        y = plot_ts_panel_title(plot_call) %||%
          recorded_axis_label(args, "ylab", curve_labels$y %||% written$y)
      )
    },
    #' @description The endpoints of an `abline()` call across the axis the HIGH-level call set up
    #' @param layer_info Layer information with the recorded call
    #' @return List holding one two-point series, or empty
    extract_abline_data = function(layer_info) {
      plot_call <- layer_info$plot_call
      args <- plot_call$args
      group <- layer_info$group

      intercept <- NULL
      slope <- NULL

      first_arg <- args[[1]]
      if (!is.null(first_arg) && inherits(first_arg, "lm")) {
        coefs <- coef(first_arg)
        intercept <- coefs[1]
        if (length(coefs) > 1) {
          slope <- coefs[2]
        } else {
          slope <- 0
        }
      } else {
        if (!is.null(args$a)) {
          intercept <- args$a
        } else if (length(args) > 0 && is.numeric(args[[1]])) {
          intercept <- args[[1]]
        }

        if (!is.null(args$b)) {
          slope <- args$b
        } else if (length(args) > 1 && is.numeric(args[[2]])) {
          slope <- args[[2]]
        } else {
          slope <- 0
        }
      }

      # Handle horizontal and vertical lines
      if (!is.null(args$h)) {
        # Horizontal line: y = constant
        y_val <- args$h
        x_range <- self$get_x_range_from_group(group)
        if (is.null(x_range)) {
          return(list())
        }
        data_points <- list(
          list(x = x_range[1], y = y_val),
          list(x = x_range[2], y = y_val)
        )
        return(list(data_points))
      }

      if (!is.null(args$v)) {
        # Vertical line: x = constant
        x_val <- args$v
        y_range <- self$get_y_range_from_group(group)
        if (is.null(y_range)) {
          return(list())
        }
        data_points <- list(
          list(x = x_val, y = y_range[1]),
          list(x = x_val, y = y_range[2])
        )
        return(list(data_points))
      }

      # For regression lines: use actual endpoints (like SVG has only 2 points)
      if (is.null(intercept) || is.null(slope)) {
        return(list())
      }

      x_range <- self$get_x_range_from_group(group)
      if (is.null(x_range)) {
        return(list())
      }

      # Use the actual endpoints that R renders (same as what's in the SVG)
      # abline() renders only 2 points: the endpoints of the line
      y_min <- intercept + slope * x_range[1]
      y_max <- intercept + slope * x_range[2]

      data_points <- list(
        list(x = x_range[1], y = y_min),
        list(x = x_range[2], y = y_max)
      )

      list(data_points)
    },
    #' @description The x extent of the group's HIGH-level call, as the axis was drawn
    #' @param group The recorded plot group holding the HIGH-level call
    #' @return Numeric vector of two, or NULL
    get_x_range_from_group = function(group) {
      if (is.null(group) || is.null(group$high_call)) {
        return(NULL)
      }

      high_args <- group$high_call$args
      self$axis_extent(high_args$xlim, resolve_xy_args(high_args)$x)
    },
    #' @description The y extent of the group's HIGH-level call, as the axis was drawn
    #' @param group The recorded plot group holding the HIGH-level call
    #' @return Numeric vector of two, or NULL
    get_y_range_from_group = function(group) {
      if (is.null(group) || is.null(group$high_call)) {
        return(NULL)
      }

      high_args <- group$high_call$args
      y <- resolve_xy_args(high_args)$y
      if (identical(group$high_call$function_name, "hist")) {
        # A histogram's vertical axis is its bars', which its call holds none of.
        bars <- BaseRHistogramLayerProcessor$new(group$high_call)
        bins <- bars$extract_data(list(plot_call = group$high_call))
        y <- c(0, vapply(bins, function(bin) as.numeric(bin$y), numeric(1)))
      }
      self$axis_extent(high_args$ylim, y)
    },
    #' @description The extent of an axis the way `plot.default()` sets it: an explicit
    #' `xlim`/`ylim`, or the finite data extended by 4 % each way, which is
    #' what `abline()` draws its clipped line across.
    #' @param limits An explicit `xlim`/`ylim`, or NULL
    #' @param data The plotted values on that axis
    #' @return Numeric vector of two, or NULL when nothing finite was plotted
    axis_extent = function(limits, data) {
      if (is.numeric(limits) && length(limits) == 2L && all(is.finite(limits))) {
        return(grDevices::extendrange(limits, f = 0.04))
      }
      if (is.null(data) || !is.numeric(data)) {
        return(NULL)
      }
      data <- data[is.finite(data)]
      if (length(data) == 0L) {
        return(NULL)
      }
      grDevices::extendrange(range(data), f = 0.04)
    },
    #' @description The main title, taken from the HIGH-level call for `abline()`
    #' @param layer_info Layer information with the recorded call
    #' @return Character string
    extract_main_title = function(layer_info) {
      if (is.null(layer_info)) {
        return("")
      }

      function_name <- layer_info$function_name

      # For abline() calls, get title from the HIGH call (plot(x, y))
      # since abline() doesn't have main parameter
      if (function_name == "abline") {
        group <- layer_info$group
        if (!is.null(group) && !is.null(group$high_call)) {
          high_args <- group$high_call$args
          main_title <- recorded_main_title(high_args)
          return(main_title)
        }
      }

      plot_call <- layer_info$plot_call
      args <- plot_call$args

      main_title <- recorded_main_title(args)
      main_title
    },
    #' @description One selector per polyline, in series order
    #' @param layer_info Layer information with the recorded call
    #' @param gt Gtable of the replayed drawing (optional)
    #' @return List of selectors
    generate_selectors = function(layer_info, gt = NULL) {
      selectors <- list()

      group_index <- if (!is.null(layer_info$group_index)) {
        layer_info$group_index
      } else {
        layer_info$index
      }

      # Search for polyline grobs in the grob tree
      if (!is.null(gt)) {
        selectors <- self$generate_selectors_from_grob(gt, group_index, layer_info)
      }

      # One `abline()` line is one grob, the one that draws the line this
      # layer reads (`abline_grobs_drawn_by()`). Every `-abline-` grob of the
      # plot was taken, so beside a second `abline()`, a `qqline()`, or the
      # `v` line of its own `abline(h = , v = )`, the layer named more grobs
      # than its one series and the frontend outlined none of them. Where no
      # grob draws the line, the list is left as it was.
      if (identical(self$selector_grob_type(layer_info), "abline") && length(selectors) > 1L) {
        line <- abline_drawn_line(layer_info, self$extract_data(layer_info))
        own <- abline_grobs_drawn_by(gt, group_index, line)
        # Two calls drawing the same line both match; the first is taken, and
        # the two are drawn in the same place.
        if (length(own) > 0L) {
          selectors <- list(paste0("#", gsub("\\.", "\\\\.", paste0(own[[1]], ".1")), " polyline"))
        }
      }

      selectors
    },
    #' @description Find every grob of the given family drawn by the plot group at `group_index`
    #' @param grob The grob tree to search
    #' @param group_index Index of the recorded plot group, which numbers the panel's grobs
    #' @param grob_type The grob family to match: "lines", "abline", "segments", "spike" or "step"
    #' @return Character vector of grob names
    find_lines_grobs = function(grob, group_index, grob_type = "lines") {
      names <- character(0)

      grob_name <- grob$name
      if (!is.null(grob_name)) {
        if (grob_type == "abline") {
          # Pattern for abline: graphics-plot-{group_index}-abline-*
          pattern <- paste0("^graphics-plot-", group_index, "-abline-")
        } else if (grob_type == "spike") {
          # `type = "h"` draws its verticals under `-spike-`, the same way a
          # stairstep lands under `-step-`. One grob holds every spike of the
          # layer, so one name is expected here rather than one per point
          # (#239).
          pattern <- paste0("^graphics-plot-", group_index, "-spike-[0-9]+$")
        } else if (grob_type == "segments") {
          # `segments()` is its own drawing call, not a `lines()` variant, so
          # gridGraphics names its grobs `-segments-` and the line search
          # finds none. `monthplot(type = "h")` is the caller that needs it:
          # it draws each cycle position's spikes with `segments()` rather
          # than handing `type = "h"` to `lines()`, so neither the line name
          # nor the `-spike-` one above applies. One grob per call, holding
          # every segment that call drew.
          pattern <- paste0("^graphics-plot-", group_index, "-segments-[0-9]+$")
        } else if (grob_type == "step") {
          # gridGraphics names a stairstep grob after the `type` letter that
          # drew it -- `-step-` for type = "s", `-Step-` for type = "S" --
          # never `-lines-`. A step layer searching for the line name finds
          # nothing, and a layer that emits zero selectors is dropped by the
          # frontend's `selectors.length === series count` precondition,
          # which kills highlighting for the whole layer.
          pattern <- paste0("^graphics-plot-", group_index, "-[sS]tep-[0-9]+$")
        } else {
          # Pattern for lines: graphics-plot-{group_index}-lines-{index}
          pattern <- paste0("^graphics-plot-", group_index, "-lines-[0-9]+$")
        }
        if (grepl(pattern, grob_name)) {
          names <- c(names, grob_name)
        }
      }

      # Recursively search children
      if (inherits(grob, "gList")) {
        for (i in seq_along(grob)) {
          names <- c(names, self$find_lines_grobs(grob[[i]], group_index, grob_type))
        }
      }

      if (inherits(grob, "gTree")) {
        if (!is.null(grob$children)) {
          for (i in seq_along(grob$children)) {
            names <- c(names, self$find_lines_grobs(grob$children[[i]], group_index, grob_type))
          }
        }
      }

      # Also check grobs field (like histogram processor)
      if (!is.null(grob$grobs)) {
        for (i in seq_along(grob$grobs)) {
          names <- c(names, self$find_lines_grobs(grob$grobs[[i]], group_index, grob_type))
        }
      }

      names
    },
    #' @description Which family of grob names this layer's selectors are drawn from:
    #' "abline", "lines", "segments", "spike" or "step". Overridden by
    #' subclasses whose geometry lands under a different grob name (see
    #' BaseRStepLayerProcessor).
    #' @param layer_info Layer information with the recorded call
    #' @return "abline" or "lines"
    selector_grob_type = function(layer_info) {
      function_name <- if (!is.null(layer_info)) layer_info$function_name else "lines"
      if (function_name == "abline") "abline" else "lines"
    },
    #' @description One selector per matching polyline, sorted by the grob number
    #' @param grob The grob tree to search
    #' @param group_index Index of the recorded plot group, which numbers the panel's grobs
    #' @param layer_info Layer information with the recorded call
    #' @return List of selectors
    generate_selectors_from_grob = function(grob, group_index, layer_info) {
      grob_type <- self$selector_grob_type(layer_info)

      # Returns ALL matching grobs (for multiline support)
      lines_names <- self$find_lines_grobs(grob, group_index, grob_type)

      if (length(lines_names) == 0) {
        return(list())
      }

      # Sort by the trailing grob number: lexicographic sort would place
      # "...-lines-10" before "...-lines-2", mapping series 10+ to the
      # wrong polylines.
      grob_numbers <- suppressWarnings(
        as.integer(sub(".*-([0-9]+)$", "\\1", lines_names))
      )
      lines_names <- lines_names[order(grob_numbers)]

      # One series drawn by `plot()` or `lines()` is one grob, the one drawn
      # through its points (`graphics_plot_grobs_through()`). Every `lines`
      # grob of the plot was taken, so beside another curve -- a second
      # `lines()`, or a smoother drawn with one -- the layer named more
      # polylines than it has series, and the frontend outlined none of them.
      # Where no grob is drawn through its points, the list is left as it was.
      if (identical(grob_type, "lines") && length(lines_names) > 1L) {
        points <- line_call_points(layer_info)
        if (!is.null(points)) {
          own <- graphics_plot_grobs_through(grob, "lines", group_index, points$x, points$y)
          # Two calls drawing the same points (a repeated `lines(x, y)`)
          # both match; the first is taken, and the two draw the same path.
          if (length(own) > 0L) {
            lines_names <- own[1]
          }
        }
      }

      # Each grob becomes one selector
      selectors <- lapply(lines_names, function(name) {
        svg_id <- paste0(name, ".1")
        # Escape dots for CSS selector syntax
        escaped <- gsub("\\.", "\\\\.", svg_id)
        selector <- paste0("#", escaped, " polyline")
        selector
      })

      selectors
    }
  )
)

#' The points a `plot()` or `lines()` call drew as one series
#'
#' Read as the call reads them, through `grDevices::xy.coords()`, or from what
#' `curve()` returned. A call that draws several series -- a matrix, as
#' `matplot()` and `matlines()` take one -- or none, as a formula or a call
#' of another function, gives none, and neither does one `xy.coords()`
#' cannot read.
#'
#' @param layer_info Layer information with the recorded call
#' @return `list(x = , y = )`, or NULL
#' @keywords internal
#' @noRd
line_call_points <- function(layer_info) {
  if (is.null(layer_info) || is.null(layer_info$plot_call)) {
    return(NULL)
  }
  args <- layer_info$plot_call$args
  curve_data <- args$.maidr_curve_data
  if (!is.null(curve_data)) {
    return(list(x = curve_data$x, y = curve_data$y))
  }
  if (!isTRUE(layer_info$function_name %in% c("plot", "lines"))) {
    return(NULL)
  }
  xy <- resolve_xy_args(args)
  several <- function(values) {
    is.matrix(values) || is.data.frame(values) ||
      (is.array(values) && length(dim(values)) == 2L)
  }
  if (is.null(xy$x) || is.language(xy$x) || is.language(xy$y) ||
        several(xy$x) || several(xy$y)) {
    return(NULL)
  }
  coords <- tryCatch(
    suppressWarnings(grDevices::xy.coords(xy$x, xy$y)),
    error = function(e) NULL
  )
  if (is.null(coords)) {
    return(NULL)
  }
  list(x = coords$x, y = coords$y)
}
