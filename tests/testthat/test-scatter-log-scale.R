# A scatter says which of its axes is logarithmic, so that MAIDR.js cuts its
# grid evenly along the axis as it is drawn. Cells even in value put most of
# the points of such a chart in the first.

log_points <- data.frame(x = c(1, 10, 100, 1000), y = c(3, 5, 4, 9))

# What each axis says of its scale, and whether it claims a step in value.
scales_of <- function(axes) {
  c(x = axes$x$scale %||% "none", y = axes$y$scale %||% "none")
}
steps_of <- function(axes) {
  c(x = !is.null(axes$x$tickStep), y = !is.null(axes$y$tickStep))
}

test_that("a ggplot2 scatter names its logarithmic axis, of any base", {
  testthat::skip_if_not_installed("ggplot2")
  axes_with <- function(scale) {
    p <- ggplot2::ggplot(log_points, ggplot2::aes(x, y)) +
      ggplot2::geom_point() +
      scale
    processor <- maidr:::Ggplot2PointLayerProcessor$new(list(index = 1))
    processor$extract_axes_labels(p, ggplot2::ggplot_build(p))
  }

  testthat::expect_identical(
    scales_of(axes_with(ggplot2::scale_x_log10())), c(x = "log", y = "none")
  )
  testthat::expect_identical(
    scales_of(axes_with(ggplot2::scale_y_log10())), c(x = "none", y = "log")
  )
  testthat::expect_identical(
    scales_of(axes_with(ggplot2::scale_x_continuous(trans = "log2"))), c(x = "log", y = "none")
  )
  for (other in c("identity", "sqrt", "log1p", "pseudo_log", "reverse")) {
    testthat::expect_identical(
      scales_of(axes_with(ggplot2::scale_x_continuous(trans = other))), c(x = "none", y = "none")
    )
  }
})

test_that("a base R scatter names its logarithmic axis and gives it no step in value", {
  axes_of <- function(plot_call) {
    layer_info <- list(index = 1, plot_call = plot_call)
    maidr:::BaseRPointLayerProcessor$new(layer_info)$extract_axis_titles(layer_info)
  }
  call_with <- function(...) {
    list(function_name = "plot", args = list(x = log_points$x, y = log_points$y, ...))
  }

  linear <- axes_of(call_with())
  testthat::expect_identical(scales_of(linear), c(x = "none", y = "none"))
  testthat::expect_identical(steps_of(linear), c(x = TRUE, y = TRUE))

  logged <- axes_of(call_with(log = "x"))
  testthat::expect_identical(scales_of(logged), c(x = "log", y = "none"))
  testthat::expect_identical(steps_of(logged), c(x = FALSE, y = TRUE))

  testthat::expect_identical(scales_of(axes_of(call_with(log = "xy"))), c(x = "log", y = "log"))

  # `points()` says nothing of the plot it is added to; the plot does.
  added <- call_with()
  added$window <- list(usr = c(0, 3, 0, 10), xlog = TRUE, ylog = FALSE)
  testthat::expect_identical(scales_of(axes_of(added)), c(x = "log", y = "none"))
})

test_that("a lattice scatter names its logarithmic axis", {
  skip_if_no_lattice()
  axes_with <- function(scales) {
    r <- render_lattice(lattice::xyplot(y ~ x, log_points, scales = scales))
    lattice_rendered_layers(r)[[1]]$axes
  }

  testthat::expect_identical(
    scales_of(axes_with(list(x = list(log = 10)))), c(x = "log", y = "none")
  )
  testthat::expect_identical(scales_of(axes_with(list(log = "e"))), c(x = "log", y = "log"))
  testthat::expect_identical(scales_of(axes_with(list())), c(x = "none", y = "none"))
})

test_that("validate_axes() takes only a scale MAIDR.js knows", {
  testthat::expect_silent(maidr:::validate_axes(list(x = list(scale = "log"))))
  testthat::expect_error(maidr:::validate_axes(list(x = list(scale = "sqrt"))), "scale must be")
})
