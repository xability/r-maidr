# A heatmap under coord_flip() formats each axis by the aesthetic drawn along it (#471)
#
# Under `coord_flip()` a heatmap's grid is turned round and its axes titled
# as drawn (#462): its x axis holds the y values. The number formats read
# from the scales' label functions are keyed by aesthetic, and the x scale's
# was attached to the x axis all the same, so under
# `scale_x_continuous(labels = scales::label_dollar())` the y values were
# read as dollars and the x values unformatted. The two formats are now
# swapped for a flipped heatmap. Other layers are read by aesthetic under
# `coord_flip()`, and keep their formats as they were.

skip_if_not_installed("ggplot2")
skip_if_not_installed("scales")

flip_format_tiles <- data.frame(
  price = rep(c(10, 20, 30), times = 2),
  share = rep(c(0.25, 0.5), each = 3),
  score = 1:6
)

flip_format_upright <- ggplot2::ggplot(
  flip_format_tiles,
  ggplot2::aes(price, share, fill = score)
) +
  ggplot2::geom_tile() +
  ggplot2::scale_x_continuous(labels = scales::label_dollar()) +
  ggplot2::scale_y_continuous(labels = scales::label_percent())

#' The axes of the first layer of each panel, read without rendering
flip_format_axes <- function(plot) {
  figure <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
  lapply(unlist(figure$subplots, recursive = FALSE), function(cell) cell$layers[[1]]$axes)
}

test_that("an upright heatmap formats x by the x scale and y by the y scale", {
  axes <- flip_format_axes(flip_format_upright)[[1]]
  testthat::expect_identical(axes$x$label, "price")
  testthat::expect_identical(axes$x$format$type, "currency")
  testthat::expect_identical(axes$y$label, "share")
  testthat::expect_identical(axes$y$format$type, "percent")
})

test_that("under coord_flip() each axis takes the format of the aesthetic drawn along it", {
  axes <- flip_format_axes(flip_format_upright + ggplot2::coord_flip())[[1]]
  # share is drawn along the bottom, price up the side.
  testthat::expect_identical(axes$x$label, "share")
  testthat::expect_identical(axes$x$format$type, "percent")
  testthat::expect_identical(axes$y$label, "price")
  testthat::expect_identical(axes$y$format$type, "currency")
})

test_that("under coord_flip() one formatted scale formats only its own axis", {
  plot <- ggplot2::ggplot(flip_format_tiles, ggplot2::aes(price, share, fill = score)) +
    ggplot2::geom_tile() +
    ggplot2::scale_x_continuous(labels = scales::label_dollar()) +
    ggplot2::coord_flip()
  axes <- flip_format_axes(plot)[[1]]
  testthat::expect_null(axes$x$format)
  testthat::expect_identical(axes$y$label, "price")
  testthat::expect_identical(axes$y$format$type, "currency")
})

test_that("each panel of a faceted heatmap under coord_flip() is formatted as drawn", {
  halves <- rbind(
    transform(flip_format_tiles, half = "H1"),
    transform(flip_format_tiles, half = "H2", score = score + 10)
  )
  plot <- ggplot2::ggplot(halves, ggplot2::aes(price, share, fill = score)) +
    ggplot2::geom_tile() +
    ggplot2::scale_x_continuous(labels = scales::label_dollar()) +
    ggplot2::scale_y_continuous(labels = scales::label_percent()) +
    ggplot2::facet_wrap(~half) +
    ggplot2::coord_flip()
  panels <- flip_format_axes(plot)
  testthat::expect_length(panels, 2L)
  for (axes in panels) {
    testthat::expect_identical(axes$x$format$type, "percent")
    testthat::expect_identical(axes$y$format$type, "currency")
  }
})

test_that("a heatmap leaf of a composition under coord_flip() is formatted as drawn", {
  testthat::skip_if_not_installed("patchwork")
  flipped <- flip_format_upright + ggplot2::coord_flip()
  gt <- patchwork::patchworkGrob(flipped | flip_format_upright)
  panel <- maidr:::process_patchwork_panel(
    flipped, "panel-1", 1, 1, 1, list(title = "", axes = list()), gt
  )
  testthat::expect_identical(panel$layers[[1]]$axes$x$format$type, "percent")
  testthat::expect_identical(panel$layers[[1]]$axes$y$format$type, "currency")
})

test_that("a bar under coord_flip() keeps its format on the axis of its aesthetic", {
  bars <- data.frame(g = c("a", "b", "c"), v = c(10, 20, 30))
  plot <- ggplot2::ggplot(bars, ggplot2::aes(g, v)) +
    ggplot2::geom_col() +
    ggplot2::scale_y_continuous(labels = scales::label_dollar()) +
    ggplot2::coord_flip()
  axes <- flip_format_axes(plot)[[1]]
  testthat::expect_identical(axes$y$format$type, "currency")
  testthat::expect_null(axes$x$format)
})

test_that("layer_format_config swaps x and y only for a heatmap under coord_flip()", {
  money <- list(type = "currency")
  share <- list(type = "percent")
  both <- list(x = money, y = share)
  upright <- flip_format_upright
  flipped <- flip_format_upright + ggplot2::coord_flip()

  testthat::expect_true(maidr:::coord_flipped(flipped))
  testthat::expect_false(maidr:::coord_flipped(upright))

  testthat::expect_identical(
    maidr:::layer_format_config(both, flipped, "heat"),
    list(x = share, y = money)
  )
  # One format moves to the other axis, and leaves none behind.
  testthat::expect_identical(
    maidr:::layer_format_config(list(x = money), flipped, "heat"),
    list(y = money)
  )
  testthat::expect_identical(maidr:::layer_format_config(both, upright, "heat"), both)
  testthat::expect_identical(maidr:::layer_format_config(both, flipped, "bar"), both)
  testthat::expect_null(maidr:::layer_format_config(NULL, flipped, "heat"))
})
