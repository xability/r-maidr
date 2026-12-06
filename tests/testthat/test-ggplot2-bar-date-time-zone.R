# A bar over date-times was read in the data's time zone, not the axis's.
#
# ggplot2 draws a date-time axis in the scale's zone: its `timezone`, else
# the data's. Under `scale_x_datetime(timezone = "Asia/Tokyo")` a
# `geom_col()` over UTC date-times read the bar drawn at the tick "09:00"
# as "2026-01-15 00:00:00", while a line, point or area over the same
# column read "2026-01-15 09:00:00". The browser check of #448 found it,
# reading the page in Chicago and in Seoul; the bar now writes its x in the
# scale's zone (`in_axis_zone()`).

utc_hours <- as.POSIXct("2026-01-15 00:00:00", tz = "UTC") + 3600 * (0:2)
tokyo_text <- c("2026-01-15 09:00:00", "2026-01-15 10:00:00", "2026-01-15 11:00:00")

bar_maidr <- function(plot) {
  maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
}

point_xs <- function(layer) {
  vapply(layer$data, function(point) as.character(point$x), character(1))
}

test_that("a bar over UTC date-times on a Tokyo axis is read in Tokyo time", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(
    data.frame(t = utc_hours, y = c(3, 7, 4)),
    ggplot2::aes(t, y)
  ) +
    ggplot2::geom_col(width = 3000) +
    ggplot2::scale_x_datetime(timezone = "Asia/Tokyo")
  layer <- bar_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  testthat::expect_identical(point_xs(layer), tokyo_text)
})

test_that("a bar and a line over the same date-times on a Tokyo axis write the same x", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(
    data.frame(t = utc_hours, y = c(3, 7, 4)),
    ggplot2::aes(t, y)
  ) +
    ggplot2::geom_col(width = 3000) +
    ggplot2::geom_line() +
    ggplot2::scale_x_datetime(timezone = "Asia/Tokyo")
  layers <- bar_maidr(plot)$subplots[[1]][[1]]$layers

  # A line layer nests its points one list per series; this one has one.
  line <- layers[[2]]$data
  if (length(line) && is.null(names(line[[1]]))) {
    line <- unlist(line, recursive = FALSE)
  }
  testthat::expect_identical(point_xs(layers[[1]]), tokyo_text)
  testthat::expect_identical(
    vapply(line, function(point) as.character(point$x), character(1)),
    tokyo_text
  )
})

test_that("each panel of a faceted bar on a Tokyo axis is read in Tokyo time", {
  testthat::skip_if_not_installed("ggplot2")

  frame <- data.frame(
    t = rep(utc_hours, 2),
    y = c(3, 7, 4, 5, 8, 6),
    g = rep(c("a", "b"), each = 3)
  )
  plot <- ggplot2::ggplot(frame, ggplot2::aes(t, y)) +
    ggplot2::geom_col(width = 3000) +
    ggplot2::scale_x_datetime(timezone = "Asia/Tokyo") +
    ggplot2::facet_wrap(~g)
  subplots <- unlist(bar_maidr(plot)$subplots, recursive = FALSE)

  testthat::expect_length(subplots, 2)
  for (subplot in subplots) {
    testthat::expect_identical(point_xs(subplot$layers[[1]]), tokyo_text)
  }
})

test_that("a bar over date-times with no scale zone is read in the data's zone", {
  testthat::skip_if_not_installed("ggplot2")

  hours <- as.POSIXct("2026-03-08 00:00:00", tz = "America/New_York") + 3600 * (0:2)
  plot <- ggplot2::ggplot(
    data.frame(t = hours, y = c(3, 7, 4)),
    ggplot2::aes(t, y)
  ) +
    ggplot2::geom_col(width = 3000)
  layer <- bar_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  # 02:00 does not exist that night in New York: the clocks went from 01:59
  # to 03:00, as the ticks do.
  testthat::expect_identical(
    point_xs(layer),
    c("2026-03-08 00:00:00", "2026-03-08 01:00:00", "2026-03-08 03:00:00")
  )
})

test_that("a bar over dates is still read as dates", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(
    data.frame(d = as.Date("2026-01-01") + 0:2, y = c(3, 7, 4)),
    ggplot2::aes(d, y)
  ) +
    ggplot2::geom_col()
  layer <- bar_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  testthat::expect_identical(
    point_xs(layer),
    c("2026-01-01", "2026-01-02", "2026-01-03")
  )
})

test_that("a horizontal bar over UTC date-times on a Tokyo axis is read in Tokyo time", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(
    data.frame(t = utc_hours, v = c(3, 7, 4)),
    ggplot2::aes(x = v, y = t)
  ) +
    ggplot2::geom_col(width = 3000, orientation = "y") +
    ggplot2::scale_y_datetime(timezone = "Asia/Tokyo")
  layer <- bar_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  # A horizontal bar carries its category, the date-time, in `y`.
  testthat::expect_identical(layer$orientation, "horz")
  testthat::expect_identical(
    vapply(layer$data, function(point) as.character(point$y), character(1)),
    tokyo_text
  )
})

test_that("the zone of a date-time axis is read from its scale", {
  testthat::skip_if_not_installed("ggplot2")

  built <- ggplot2::ggplot_build(
    ggplot2::ggplot(data.frame(t = utc_hours, y = 1:3), ggplot2::aes(t, y)) +
      ggplot2::geom_col() +
      ggplot2::scale_x_datetime(timezone = "Asia/Tokyo")
  )
  zoned <- maidr:::in_axis_zone(utc_hours, built, "x")

  # The same instants, written in Tokyo.
  testthat::expect_identical(attr(zoned, "tzone"), "Asia/Tokyo")
  testthat::expect_identical(as.numeric(zoned), as.numeric(utc_hours))
  # A date, and a y axis with no date-times, are left alone.
  testthat::expect_identical(maidr:::in_axis_zone(as.Date("2026-01-01"), built), as.Date("2026-01-01"))
  testthat::expect_identical(attr(maidr:::in_axis_zone(utc_hours, built, "y"), "tzone"), "UTC")
})
