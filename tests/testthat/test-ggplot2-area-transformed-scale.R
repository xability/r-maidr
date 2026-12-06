# An area under a transformed x scale read the vertices `StatAlign` adds,
# and read every x in the scale's units.
#
# ggplot2 transforms x before the stat runs, so the built x of an area under
# `scale_x_log10()` is log10 of the data. The area keeps only the rows whose
# x the layer's data holds, and it compared those transformed positions with
# the data's own values. Nothing matched, so it kept every row: the
# baseline-closing vertices and the ones `StatAlign` adds a short way either
# side of each x (#450). Where a value happened to match, as 1 and 4 under
# `scale_x_sqrt()`, it kept those rows alone and dropped the rest. And it
# wrote the built x, so a log axis read in logarithms and a reversed one in
# negatives. The data's values are now matched in the scale's space, and the
# x is written in data units, as the area reads it without the scale.

area_layer <- function(plot, row = 1L, col = 1L) {
  schema <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
  schema$subplots[[row]][[col]]$layers[[1]]
}

# The x of each point, one numeric vector per series.
series_xs <- function(layer) {
  rows <- layer$data
  if (length(rows) && is.list(rows[[1]]) && is.null(names(rows[[1]]))) {
    return(lapply(rows, function(series) {
      vapply(series, function(point) as.numeric(point$x), numeric(1))
    }))
  }
  list(vapply(rows, function(point) as.numeric(point$x), numeric(1)))
}

# Two bands on different x, so `StatAlign` interpolates each band at the
# other's x and pads every x with a vertex either side.
stacked <- data.frame(
  x = c(1, 4, 16, 64, 2, 8, 32),
  y = c(3, 5, 2, 4, 1, 2, 3),
  g = rep(c("a", "b"), c(4, 3))
)

test_that("a stacked area over a column under log10 reads the data's x", {
  testthat::skip_if_not_installed("ggplot2")

  plain <- series_xs(area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area()
  ))
  logged <- series_xs(area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area() +
      ggplot2::scale_x_log10()
  ))

  testthat::expect_length(logged, 2L)
  testthat::expect_equal(logged, plain, tolerance = 1e-9)
  for (xs in logged) {
    testthat::expect_true(all(vapply(
      xs, function(x) any(abs(x - stacked$x) < 1e-9 * x), logical(1)
    )))
    testthat::expect_false(anyDuplicated(signif(xs, 9)) > 0)
  }
})

test_that("a stacked area over an expression under log10 reads the data's x", {
  testthat::skip_if_not_installed("ggplot2")

  doubled <- transform(stacked, x2 = 2 * x)
  plain <- series_xs(area_layer(
    ggplot2::ggplot(doubled, ggplot2::aes(x2 / 2, y, fill = g)) +
      ggplot2::geom_area()
  ))
  logged <- series_xs(area_layer(
    ggplot2::ggplot(doubled, ggplot2::aes(x2 / 2, y, fill = g)) +
      ggplot2::geom_area() +
      ggplot2::scale_x_log10()
  ))

  testthat::expect_length(logged, 2L)
  testthat::expect_equal(logged, plain, tolerance = 1e-9)
})

test_that("a stacked area under scale_x_reverse() reads the data's x", {
  testthat::skip_if_not_installed("ggplot2")

  plain <- series_xs(area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area()
  ))
  reversed <- series_xs(area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area() +
      ggplot2::scale_x_reverse()
  ))

  # A reversed axis is read in the order it is drawn, left to right on the
  # page, which is largest first in data units.
  testthat::expect_length(reversed, 2L)
  testthat::expect_equal(reversed, lapply(plain, rev), tolerance = 1e-9)
})

test_that("a single area under scale_x_sqrt() reads one point per row", {
  testthat::skip_if_not_installed("ggplot2")

  frame <- data.frame(x = c(1, 4, 9, 16), y = c(2, 5, 3, 4))
  xs <- series_xs(area_layer(
    ggplot2::ggplot(frame, ggplot2::aes(x, y)) +
      ggplot2::geom_area() +
      ggplot2::scale_x_sqrt()
  ))

  # The baseline-closing vertices at either end are not points.
  testthat::expect_equal(xs, list(frame$x), tolerance = 1e-9)
})

test_that("each panel of a faceted area under log10 reads its data's x", {
  testthat::skip_if_not_installed("ggplot2")

  frame <- data.frame(
    x = c(1, 10, 100, 5, 50, 500),
    y = c(3, 1, 4, 2, 2, 2),
    p = rep(c("left", "right"), each = 3)
  )
  plot <- ggplot2::ggplot(frame, ggplot2::aes(x, y)) +
    ggplot2::geom_area() +
    ggplot2::scale_x_log10() +
    ggplot2::facet_wrap(~p, scales = "free_x")

  testthat::expect_equal(
    series_xs(area_layer(plot, 1L, 1L)), list(c(1, 10, 100)),
    tolerance = 1e-9
  )
  testthat::expect_equal(
    series_xs(area_layer(plot, 1L, 2L)), list(c(5, 50, 500)),
    tolerance = 1e-9
  )
})

test_that("an area under no transformation reads as before", {
  testthat::skip_if_not_installed("ggplot2")

  # The control: with no transformation to apply, the data's values are
  # matched as they were, and the x is written as built.
  xs <- series_xs(area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area()
  ))
  testthat::expect_identical(
    xs,
    list(c(1, 2, 4, 8, 16, 32, 64), c(2, 4, 8, 16, 32))
  )
})

test_that("a value the transformation drops is not looked for", {
  testthat::skip_if_not_installed("ggplot2")

  # log10(0) is -Inf, a row ggplot2 removes before the stat, so the area
  # reads the other three and nothing at the axis's end.
  frame <- data.frame(x = c(0, 1, 10, 100), y = c(1, 2, 3, 4))
  xs <- suppressWarnings(series_xs(area_layer(
    ggplot2::ggplot(frame, ggplot2::aes(x, y)) +
      ggplot2::geom_area() +
      ggplot2::scale_x_log10()
  )))

  testthat::expect_equal(xs, list(c(1, 10, 100)), tolerance = 1e-9)
})

test_that("an area under a transformation of the author's own reads the data's x", {
  testthat::skip_if_not_installed("ggplot2")
  testthat::skip_if_not_installed("scales")

  # Nothing here is specific to the named scales: the panel's own
  # transformation is the one applied.
  cube <- scales::new_transform(
    "cube",
    transform = function(x) x^3,
    inverse = function(x) sign(x) * abs(x)^(1 / 3)
  )
  plain <- series_xs(area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area()
  ))
  cubed <- series_xs(area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area() +
      ggplot2::scale_x_continuous(transform = cube)
  ))

  testthat::expect_equal(cubed, plain, tolerance = 1e-9)
})
