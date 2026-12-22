#' Reads `smoothScatter()`
#'
#' A scatter plot of many points, drawn as a smoothed density with the points
#' in its sparsest parts on top. Read as the `point` layer it stands for. The
#' points are highlighted where R drew every one of them (`nrpoints`, 100
#' unless given); past that a reader hears points that have no mark.
#'
#' @keywords internal
#' @noRd
BaseRSmoothScatterLayerProcessor <- R6::R6Class(
  "BaseRSmoothScatterLayerProcessor",
  inherit = BaseRPointLayerProcessor,
  public = list(
    process = function(plot, layout, built = NULL, gt = NULL, grob_id = NULL,
                       panel_id = NULL, panel_ctx = NULL, layer_info = NULL) {
      args <- layer_info$plot_call$args
      drawn <- resolve_xy_args(args)
      points <- grDevices::xy.coords(drawn$x, drawn$y)
      # R draws none of the points outside the axes it was given.
      within <- function(value, limits) {
        if (is.null(limits)) limits <- c(-Inf, Inf)
        is.finite(value) & value >= min(limits) & value <= max(limits)
      }
      keep <- within(points$x, args[["xlim"]]) & within(points$y, args[["ylim"]])
      x <- points$x[keep]
      y <- points$y[keep]
      selectors <- list()

      marks <- if (!is.null(gt)) {
        find_graphics_plot_grobs(gt, "points", layer_info$group_index %||% layer_info$index)
      }
      if (length(marks) > 0L) {
        # Drawn from the sparsest part to the densest: that order is taken.
        grob <- grid::getGrob(gt, marks[[1L]], global = FALSE)
        marked <- list(x = as.numeric(grob$x), y = as.numeric(grob$y))
        same <- function(a, b) isTRUE(all.equal(sort(a), sort(b)))
        if (same(marked$x, as.numeric(x)) && same(marked$y, as.numeric(y))) {
          x <- marked$x
          y <- marked$y
          selectors <- list(paste0("g#", marks[[1L]], "\\.1 > use"))
        }
      }

      list(
        type = "point",
        data = lapply(seq_along(x), function(i) list(x = x[[i]], y = y[[i]])),
        selectors = selectors,
        title = self$extract_main_title(layer_info),
        axes = build_axes(
          x = recorded_axis_label(args, "xlab", points$xlab),
          y = recorded_axis_label(args, "ylab", points$ylab)
        )
      )
    }
  )
)
