# A grid a stat computed labels its bins in data units (#470)
#
# `geom_bin_2d()`, `stat_summary_2d()` and a density drawn as a raster bin
# after the scale's transformation, so the bin edges in the built data are
# transformed. The bins were labelled with them: under `scale_x_reverse()` a
# bin from 1 to 2 read "-2 to -1", and under `scale_x_log10()` a bin from 10
# to 100 read "1 to 2". Each edge is now put back through the inverse of the
# axis's transformation, lower edge first; the bins keep the order they are
# drawn in.

skip_if_not_installed("ggplot2")

set.seed(470)
units_cloud <- data.frame(
  u = stats::runif(80, 1, 4),
  v = stats::runif(80, 1, 16),
  w = 10^stats::runif(80, 0, 3),
  z = stats::runif(80)
)

#' The first layer of each panel, read without rendering
units_layers <- function(plot) {
  figure <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
  lapply(unlist(figure$subplots, recursive = FALSE), function(cell) cell$layers[[1]])
}

#' A bin label's two edges, as numbers
units_edges <- function(labels) {
  do.call(rbind, lapply(unlist(labels), function(label) {
    as.numeric(strsplit(label, " to ", fixed = TRUE)[[1]])
  }))
}

#' The labels the bins of the first panel are expected to read: each built
#' edge through `undo`, lower first, left to right on x and top row first on
#' y, written as the processor writes an edge
units_expected <- function(plot, axis, undo = identity) {
  built <- ggplot2::ggplot_build(plot)$data[[1]]
  built <- built[built$PANEL == 1, , drop = FALSE]
  positions <- sort(unique(built[[axis]]))
  rows <- match(positions, built[[axis]])
  lower <- undo(built[[paste0(axis, "min")]][rows])
  upper <- undo(built[[paste0(axis, "max")]][rows])
  edge <- function(value) format(signif(value, 4), trim = TRUE, scientific = FALSE)
  labels <- paste(
    vapply(pmin(lower, upper), edge, character(1)), "to",
    vapply(pmax(lower, upper), edge, character(1))
  )
  if (identical(axis, "y")) rev(labels) else labels
}

test_that("under scale_x_reverse() the bins read their own values, right to left", {
  plot <- ggplot2::ggplot(units_cloud, ggplot2::aes(u, v)) +
    ggplot2::geom_bin_2d(bins = 4) +
    ggplot2::scale_x_reverse()
  layer <- units_layers(plot)[[1]]
  testthat::expect_identical(unlist(layer$data$x), units_expected(plot, "x", function(v) -v))
  edges <- units_edges(layer$data$x)
  # Built, every edge is negative; the data runs from 1 to 4.
  testthat::expect_true(all(edges >= 0))
  testthat::expect_true(all(edges[, 1] <= edges[, 2]))
  # Drawn left to right, the largest values first.
  testthat::expect_false(is.unsorted(rev(edges[, 1]), strictly = TRUE))
  # y is drawn the ordinary way round and reads as it did.
  testthat::expect_identical(unlist(layer$data$y), units_expected(plot, "y"))
})

test_that("under scale_y_reverse() the top row reads the smallest values", {
  plot <- ggplot2::ggplot(units_cloud, ggplot2::aes(u, v, z = z)) +
    ggplot2::stat_summary_2d(bins = 4) +
    ggplot2::scale_y_reverse()
  layer <- units_layers(plot)[[1]]
  testthat::expect_identical(unlist(layer$data$y), units_expected(plot, "y", function(v) -v))
  edges <- units_edges(layer$data$y)
  testthat::expect_true(all(edges >= 0))
  testthat::expect_false(is.unsorted(edges[, 1], strictly = TRUE))
})

test_that("under scale_x_log10() the bins read their values, not their logarithms", {
  plot <- ggplot2::ggplot(units_cloud, ggplot2::aes(w, v)) +
    ggplot2::geom_bin_2d(bins = 3) +
    ggplot2::scale_x_log10()
  layer <- units_layers(plot)[[1]]
  testthat::expect_identical(unlist(layer$data$x), units_expected(plot, "x", function(v) 10^v))
  edges <- units_edges(layer$data$x)
  # Built, they are logarithms: none is over 4.
  testthat::expect_gt(max(edges), max(units_cloud$w))
  testthat::expect_lte(min(edges), min(units_cloud$w))
  testthat::expect_true(all(edges > 0))
})

test_that("under scale_y_sqrt() the bins read their values, not their square roots", {
  plot <- ggplot2::ggplot(units_cloud, ggplot2::aes(u, v)) +
    ggplot2::geom_bin_2d(bins = 3) +
    ggplot2::scale_y_sqrt()
  layer <- units_layers(plot)[[1]]
  testthat::expect_identical(
    unlist(layer$data$y),
    units_expected(plot, "y", function(v) pmax(v, 0)^2)
  )
  edges <- units_edges(layer$data$y)
  # Built, they are square roots: none is over 5.
  testthat::expect_gt(max(edges), max(units_cloud$v))
})

test_that("a density raster on a reversed axis reads its values", {
  testthat::skip_if_not_installed("MASS")
  plot <- ggplot2::ggplot(units_cloud, ggplot2::aes(u, v)) +
    ggplot2::stat_density_2d(
      ggplot2::aes(fill = ggplot2::after_stat(density)),
      geom = "raster", contour = FALSE, n = 4
    ) +
    ggplot2::scale_x_reverse()
  layer <- units_layers(plot)[[1]]
  testthat::expect_identical(unlist(layer$data$x), units_expected(plot, "x", function(v) -v))
  testthat::expect_true(all(units_edges(layer$data$x) >= 0))
})

test_that("each panel of a faceted grid on a reversed axis reads its values", {
  sided <- transform(units_cloud, side = rep(c("left", "right"), 40))
  plot <- ggplot2::ggplot(sided, ggplot2::aes(u, v)) +
    ggplot2::geom_bin_2d(bins = 3) +
    ggplot2::scale_x_reverse() +
    ggplot2::facet_wrap(~side)
  layers <- units_layers(plot)
  testthat::expect_length(layers, 2L)
  for (layer in layers) {
    testthat::expect_true(all(units_edges(layer$data$x) >= 0))
  }
})

test_that("on identity scales the bins read as they did", {
  plot <- ggplot2::ggplot(units_cloud, ggplot2::aes(u, v)) + ggplot2::geom_bin_2d(bins = 4)
  layer <- units_layers(plot)[[1]]
  testthat::expect_identical(unlist(layer$data$x), units_expected(plot, "x"))
  testthat::expect_identical(unlist(layer$data$y), units_expected(plot, "y"))

  built <- ggplot2::ggplot_build(plot)
  testthat::expect_identical(
    maidr:::heat_bin_edges_in_data_units(built$data[[1]], built),
    built$data[[1]]
  )
})

test_that("an edge past the end of the transformation's domain is read at that end", {
  # A bin reaching below zero on a square-root scale: squared, -0.5 would
  # read 0.25, above the bin's other edge.
  plot <- ggplot2::ggplot(data.frame(x = 1:2, y = c(0, 4)), ggplot2::aes(x, y)) +
    ggplot2::geom_point() +
    ggplot2::scale_y_sqrt()
  built <- ggplot2::ggplot_build(plot)
  bins <- data.frame(y = c(0, 1.5), ymin = c(-0.5, 1), ymax = c(0.5, 2))
  read <- maidr:::heat_bin_edges_in_data_units(bins, built)
  testthat::expect_equal(read$ymin, c(0, 1))
  testthat::expect_equal(read$ymax, c(0.25, 4))
  # The centres the grid is ordered by are left as built.
  testthat::expect_identical(read$y, bins$y)
})

test_that("a date axis keeps its edges as built", {
  plot <- ggplot2::ggplot(
    data.frame(x = as.Date("2026-01-01") + 0:3, y = 1:4),
    ggplot2::aes(x, y)
  ) +
    ggplot2::geom_point()
  built <- ggplot2::ggplot_build(plot)
  bins <- data.frame(x = c(20455, 20457), xmin = c(20454, 20456), xmax = c(20456, 20458))
  testthat::expect_identical(maidr:::heat_bin_edges_in_data_units(bins, built), bins)
})
