#' Base R Point/Scatter Plot Layer Processor
#'
#' Processes Base R scatter plot layers based on recorded plot calls
#'
#' @keywords internal
BaseRPointLayerProcessor <- R6::R6Class(
  "BaseRPointLayerProcessor",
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

      # The points of `plot(times, y)` are sent at their own numbers, days or
      # seconds, which maidr.js orders and measures, and each axis of dates
      # or times draws them as the dates or times they are
      # (`time_axis_format()`).
      xy <- self$resolve_coordinates(layer_info$plot_call)
      if (!is.null(xy$y)) {
        for (axis in c("x", "y")) {
          values <- xy[[axis]]
          kind <- time_kind_of(values)
          if (!is.null(kind)) {
            tz <- time_zone_of(if (identical(kind, "datetime")) attr(values, "tzone"))
            axes <- attach_axis_format(axes, axis, time_axis_format(kind, tz))
          }
        }
      }

      grouped <- self$legend_group_layers(layer_info, data, selectors, axes, title)
      if (!is.null(grouped)) {
        return(grouped)
      }

      list(
        data = data,
        selectors = selectors,
        type = "point",
        title = title,
        axes = axes
      )
    },

    #' @description All the points, then one point layer per colour the
    #'   plot's legend names
    #'
    #' `plot(x, y, col = colours[group])` with a `legend()` naming the colours
    #' is how Base R draws groups of points. When the legend drawn on the
    #' same plot names every colour the points are drawn in, the plot is read
    #' as a grouped `geom_point()` is (`point_group_layers()`): a layer named
    #' "All" holding every point, each carrying its legend entry as `zGroup`,
    #' and then a layer per entry, in the legend's order, named for the entry
    #' and the legend's title (`group_layer_name()`). Every layer carries the
    #' same `scatterGroups`: the legend's title, when it has one, the entries
    #' that have points, in the legend's order, and `views = FALSE`, which
    #' tells maidr.js the views are these layers and not to make its own.
    #' Two entries of one text are one group. Points of a colour the legend
    #' does not name, a legend entry with no text, or a plot with no legend,
    #' are read as before: a colour alone names no group.
    #'
    #' R draws the points in one grob, in the order given, and the export
    #' numbers each `<use>` by its place in it, so a group's points are named
    #' by those numbers and the All layer's by the grob.
    #'
    #' @param layer_info Layer information with the recorded call and its plot
    #'   group
    #' @param points The layer's points, from `extract_data()`
    #' @param selectors The layer's selectors, from `generate_selectors()`
    #' @param axes The layer's axes
    #' @param title The chart's title
    #' @return A multi-layer result, or NULL when no legend groups the points
    #'   into two groups or more
    legend_group_layers = function(layer_info, points, selectors, axes,
                                   title) {
      legend <- self$plot_legend(layer_info)
      if (is.null(legend) || length(points) < 2L) {
        return(NULL)
      }
      colours <- vapply(
        points,
        function(point) {
          if (is.null(point$color)) NA_character_ else as.character(point$color)
        },
        character(1)
      )
      paint <- function(col) {
        rgba <- tryCatch(
          grDevices::col2rgb(col, alpha = TRUE),
          error = function(e) NULL
        )
        if (is.null(rgba)) NULL else apply(rgba, 2L, paste, collapse = ",")
      }
      drawn <- if (anyNA(colours)) NULL else paint(colours)
      named <- paint(rep_len(legend$col, length(legend$text)))
      if (is.null(drawn) || is.null(named)) {
        return(NULL)
      }
      entry <- match(drawn, named)
      if (anyNA(entry)) {
        return(NULL)
      }
      # A group is what the legend calls it: two colours under one text are
      # one group, and an entry with no text names none.
      text <- trimws(legend$text)
      entry <- match(text[entry], text)
      present <- text[sort(unique(entry))]
      if (anyNA(present) || !all(nzchar(present)) || length(present) < 2L) {
        return(NULL)
      }
      groups <- text[entry]

      result <- list(
        data = Map(function(point, group) {
          point$zGroup <- group
          point
        }, points, groups),
        selectors = selectors,
        type = "point",
        title = title,
        axes = axes,
        scatterGroups = c(
          if (!is.null(legend$title)) list(label = legend$title),
          # A list keeps the levels an array under jsonlite's auto_unbox.
          list(levels = as.list(present))
        )
      )
      result$data <- unname(result$data)
      point_group_layers(result, groups, present)
    },

    #' @description The legend drawn on the plot a layer is drawn on
    #' @param layer_info Layer information with its plot group
    #' @return NULL, or a list: `text`, the legend's entries, `col`, the
    #'   colours of their points, and `title`
    plot_legend = function(layer_info) {
      for (call in layer_info$group$low_calls) {
        if (!identical(call$function_name, "legend") || isTRUE(call$overlay)) {
          next
        }
        args <- call$args
        # `legend("topright", c("a", "b"))` hands the text as `y`, which
        # legend() takes it for when `legend` is missing.
        text <- args[["legend"]]
        if (is.null(text) && is.character(args[["y"]])) {
          text <- args[["y"]]
        }
        if (!is.character(text) && !is.factor(text)) {
          return(NULL)
        }
        if (is.null(args[["col"]]) || length(text) == 0L) {
          return(NULL)
        }
        title <- args[["title"]]
        return(list(
          text = as.character(text),
          col = args[["col"]],
          title = if (is.character(title) && length(title) == 1L) title else NULL
        ))
      }
      NULL
    },
    #' @description Whether the plot data must be reordered before drawing; a Base R layer is read
    #'   from the recorded call and never is
    #' @return FALSE
    needs_reordering = function() {
      FALSE
    },
    #' @description One point per observation, from the recorded x and y or from the formula's
    #'   model frame
    #' @param layer_info Layer information with the recorded call
    #' @return List of points
    extract_data = function(layer_info) {
      if (is.null(layer_info)) {
        return(list())
      }

      plot_call <- layer_info$plot_call
      args <- plot_call$args

      # For plot()/points(): named x/y win, then unnamed positionals
      xy <- self$resolve_coordinates(plot_call)
      x <- xy$x
      y <- xy$y

      col <- args[["col"]]

      if (is.null(x) || is.language(x) || is.language(y)) {
        return(list())
      }

      if (is.null(y)) {
        # Single-vector call plot(v): index on x, values on y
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

      # Ensure x and y are same length
      n <- min(length(x), length(y))

      data_points <- list()

      for (i in seq_len(n)) {
        point <- list(
          x = as.numeric(x[i]),
          y = as.numeric(y[i])
        )

        if (!is.null(col)) {
          # Handle single color (repeat for all points)
          if (length(col) == 1) {
            point$color <- as.character(col)
          } else if (length(col) >= i) {
            point$color <- as.character(col[i])
          }
        }

        data_points[[i]] <- point
      }

      data_points
    },
    #' @description The x and y a recorded call plots, resolved as plot() resolves them.
    #'
    #' `plot(y ~ x, data = d)` carries a formula rather than two vectors, and
    #' its coordinates are the two columns of the model frame the recording
    #' kept (#254). Read from `resolve_xy_args()` alone, the formula is a
    #' language object and the layer came out with no points at all -- an
    #' interactive chart with nothing in it.
    #'
    #' @param plot_call The recorded call
    #' @return A list with `x` and `y`, either of which may be NULL
    resolve_coordinates = function(plot_call) {
      frame <- self$formula_variables(plot_call)
      if (!is.null(frame)) {
        return(list(x = frame$x, y = frame$y))
      }
      resolve_xy_args(plot_call$args)
    },
    #' @description The two numeric variables of a recorded formula call, or NULL.
    #'
    #' Only a numeric pair is a scatter: `plot(y ~ f)` on a factor draws a
    #' box plot through `plot.factor()`, and a frame with more than one
    #' predictor draws something else again. Both are left as they were.
    #'
    #' @param plot_call The recorded call
    #' @return A list with `x`, `y`, `x_name`, `y_name`, or NULL
    formula_variables = function(plot_call) {
      args <- plot_call$args
      handed <- resolve_xy_args(args)$x
      if (!is_formula_argument(handed) && !inherits(plot_call$formula, "formula")) {
        return(NULL)
      }
      frame <- plot_call$formula_frame
      if (!is.data.frame(frame) || ncol(frame) != 2) {
        return(NULL)
      }
      response <- attr(attr(frame, "terms"), "response")
      if (!is.numeric(response) || !response %in% c(1L, 2L)) {
        return(NULL)
      }
      predictor <- setdiff(1:2, response)
      x <- frame[[predictor]]
      y <- frame[[response]]
      if (!is.numeric(x) || !is.numeric(y)) {
        return(NULL)
      }
      list(
        x = x,
        y = y,
        x_name = names(frame)[predictor],
        y_name = names(frame)[response]
      )
    },
    #' @description Extract axis information from Base R plot call
    #'
    #' Returns per-axis objects with an optional label and optional grid
    #' navigation fields (min, max, tickStep). Grid fields are derived from
    #' xlim/ylim args or data range, and tick intervals via pretty(). Every
    #' field is included only when extraction succeeds, and an axis that ends
    #' up with none of them is left out of the payload entirely.
    #'
    #' @param layer_info Layer information with recorded plot call
    #' @return Canonical axes list
    extract_axis_titles = function(layer_info) {
      if (is.null(layer_info)) {
        return(build_axes())
      }

      plot_call <- layer_info$plot_call
      args <- plot_call$args

      # The titles plot() and qqplot() draw from how their arguments were
      # written, which the recorded call keeps beside the values: plot(v)
      # is titled "Index" against `v`, a matrix by its column names, as
      # xy.coords() decides. Any other call carries no name for what its
      # axes measured, and a guessed noun is worse than none, so the axis
      # is left for the renderer's generic. Several time series are drawn a
      # panel each, titled after their series (`plot_ts_panel_title()`).
      written <- written_axis_titles(plot_call)
      x_axis <- build_axis_config(label = recorded_axis_label(args, "xlab", written$x))
      y_axis <- build_axis_config(
        label = plot_ts_panel_title(plot_call) %||% recorded_axis_label(args, "ylab", written$y)
      )

      # `plot(y ~ x, data = d)` labels its axes with the two variable names,
      # which the recorded frame still carries, where R draws its titles
      # (`drawn_default_titles()`).
      frame <- self$formula_variables(plot_call)
      if (!is.null(frame)) {
        named <- list(x = frame$x_name, y = frame$y_name)
        if (identical(plot_call$function_name, "plot")) {
          named <- drawn_default_titles(args, named, plot_call$par_ann %||% TRUE)
        }
        if (is.null(x_axis$label)) {
          x_axis <- build_axis_config(label = named$x)
        }
        if (is.null(y_axis$label)) {
          y_axis <- build_axis_config(label = named$y)
        }
      }

      # --- Optionally extract grid navigation fields ---
      # The frame resolved above already holds a formula call's coordinates.
      xy <- if (!is.null(frame)) frame else resolve_xy_args(args)
      x_data <- xy$x
      y_data <- xy$y
      # Let R resolve the coordinates, the way extract_data() already does.
      # Re-deriving the single-argument fallback by hand got plot(matrix)
      # wrong: it read all 10 cells of a 5x2 matrix as y and indexed x over
      # 1:10, so the announced grid was twice as wide as the drawn one (#98).
      # xy.coords() is the resolution plot() itself uses, and it covers
      # matrices, data frames, ts and list inputs in the same step.
      # Warnings are muffled because this is our own probe, not the user's
      # call: categorical coordinates make xy.coords() report "NAs introduced
      # by coercion", and the drawn plot has already had its say.
      # Both aesthetics are tested, matching extract_data()'s guard above: an
      # unevaluated argument is not a coordinate, and xy.coords() would try
      # to coerce it. Raised in review of the PR for #98.
      if (!is.language(x_data) && !is.language(y_data)) {
        coords <- suppressWarnings(tryCatch(
          grDevices::xy.coords(x_data, y_data),
          error = function(e) NULL
        ))
        if (usable_xy_coords(coords)) {
          x_data <- coords$x
          y_data <- coords$y
        }
      }

      x_grid <- self$extract_base_r_axis_grid_info(x_data, args[["xlim"]])
      y_grid <- self$extract_base_r_axis_grid_info(y_data, args[["ylim"]])

      if (!is.null(x_grid)) {
        x_axis$min <- x_grid$min
        x_axis$max <- x_grid$max
        x_axis$tickStep <- x_grid$tickStep
      }

      if (!is.null(y_grid)) {
        y_axis$min <- y_grid$min
        y_axis$max <- y_grid$max
        y_axis$tickStep <- y_grid$tickStep
      }

      build_axes(x = x_axis, y = y_axis)
    },

    #' @description Extract grid navigation info for a Base R axis
    #'
    #' Computes min, max from xlim/ylim or data range, and tickStep from
    #' pretty() tick positions. Returns NULL if extraction fails.
    #'
    #' @param data Numeric vector of data values
    #' @param lim Optional axis limits (xlim or ylim)
    #' @return List with min, max, tickStep or NULL
    extract_base_r_axis_grid_info = function(data, lim = NULL) {
      tryCatch(
        {
          if (is.null(data) || !is.numeric(data) || length(data) < 1) {
            return(NULL)
          }

          # Determine range: use explicit limits if provided, otherwise pretty range
          if (!is.null(lim) && length(lim) == 2 && all(is.finite(lim))) {
            axis_min <- lim[1]
            axis_max <- lim[2]
          } else {
            # Use pretty() to get the axis range Base R would use
            pretty_vals <- pretty(range(data, na.rm = TRUE))
            axis_min <- min(pretty_vals)
            axis_max <- max(pretty_vals)
          }

          # Compute tick positions using pretty()
          tick_vals <- pretty(c(axis_min, axis_max))
          tick_vals <- tick_vals[!is.na(tick_vals)]

          if (length(tick_vals) < 2) {
            return(NULL)
          }

          tick_step <- diff(tick_vals)[1]

          # Validate
          if (!is.finite(axis_min) || !is.finite(axis_max) || !is.finite(tick_step)) {
            return(NULL)
          }
          if (axis_min >= axis_max) {
            return(NULL)
          }
          if (tick_step <= 0 || tick_step > (axis_max - axis_min)) {
            return(NULL)
          }

          list(min = axis_min, max = axis_max, tickStep = tick_step)
        },
        error = function(e) {
          NULL
        }
      )
    },
    #' @description The main title of the recorded call, or an empty string
    #' @param layer_info Layer information with the recorded call
    #' @return Character string
    extract_main_title = function(layer_info) {
      if (is.null(layer_info)) {
        return("")
      }

      plot_call <- layer_info$plot_call
      args <- plot_call$args

      main_title <- recorded_main_title(args)
      main_title
    },
    #' @description The selector for the points, scoped to this layer's plot group
    #' @param layer_info Layer information with the recorded call
    #' @param gt Gtable of the replayed drawing (optional)
    #' @return List of selectors
    generate_selectors = function(layer_info, gt = NULL) {
      if (is.null(gt)) {
        return(list())
      }

      # Use group_index for grob lookup (not layer index)
      # Multiple layers in same group share same grob with group-based naming
      group_index <- if (!is.null(layer_info$group_index)) {
        layer_info$group_index
      } else {
        layer_info$index
      }

      points_grob_name <- find_graphics_plot_grob(gt, "points", plot_index = group_index)

      # The points this call drew, found by their coordinates. gridGraphics
      # numbers a plot's `points` grobs in drawing order whichever call drew
      # them, so the plot's first is the points of `plot()`, and a
      # `points()` drawn over it outlined those instead of its own
      # (`graphics_plot_grobs_through()`). Read only for `plot()` and
      # `points()`, whose layer holds the coordinates the call drew; where
      # no grob is drawn through them, the first `points` grob is still
      # taken.
      if (!is.null(points_grob_name) &&
            isTRUE(layer_info$function_name %in% c("plot", "points")) &&
            length(find_graphics_plot_grobs(gt, "points", group_index)) > 1L) {
        points <- self$extract_data(layer_info)
        if (length(points) > 0L) {
          coordinate <- function(axis) {
            vapply(points, function(point) {
              value <- suppressWarnings(as.numeric(point[[axis]]))
              if (length(value) == 1L) value else NA_real_
            }, numeric(1))
          }
          own <- graphics_plot_grobs_through(
            gt, "points", group_index, coordinate("x"), coordinate("y")
          )
          # Two calls drawing the same points both match; the first is
          # taken, and the two are drawn in the same place.
          if (length(own) > 0L) {
            points_grob_name <- own[[1]]
          }
        }
      }

      if (!is.null(points_grob_name)) {
        # where N is the group_index (panel number)
        svg_id <- paste0(points_grob_name, ".1")
        escaped_id <- gsub("\\.", "\\\\.", svg_id)
        selector <- paste0("g#", escaped_id, " > use")
        return(list(selector))
      }

      # Fallback: pattern-based selector
      fallback_selector <- paste0("g#graphics-plot-", group_index, "-points-1\\.1 > use")
      list(fallback_selector)
    }
  )
)
