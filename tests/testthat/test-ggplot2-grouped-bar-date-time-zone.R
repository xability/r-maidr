# Dodged and stacked bars and candlesticks over date-times, read in the
# axis's time zone (#456).
#
# ggplot2 draws a date-time axis in the scale's zone: its `timezone`, else
# the data's. #448 found a plain bar written in the data's zone, so under
# `scale_x_datetime(timezone = "Asia/Tokyo")` a bar over UTC date-times at
# the tick "09:00" read "2026-01-15 00:00:00"; #454 fixed it with
# `in_axis_zone()`. Dodged and stacked bars and candlesticks also read their
# x from the data column, so each is checked here against the line over the
# same column, which reads Tokyo time.

utc_hours <- as.POSIXct("2026-01-15 00:00:00", tz = "UTC") + 3600 * (0:2)
tokyo_text <- c("2026-01-15 09:00:00", "2026-01-15 10:00:00", "2026-01-15 11:00:00")

grouped_maidr <- function(plot) {
  maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
}

# Every series of a dodged or stacked layer, as the x text of its points.
series_xs <- function(layer) {
  lapply(layer$data, function(series) {
    vapply(series, function(point) as.character(point$x), character(1))
  })
}

grouped_frame <- function(times = utc_hours) {
  data.frame(
    t = rep(times, 2),
    y = c(3, 7, 4, 5, 8, 6),
    g = rep(c("a", "b"), each = 3)
  )
}

test_that("a dodged bar over UTC date-times on a Tokyo axis is read in Tokyo time", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(grouped_frame(), ggplot2::aes(t, y, fill = g)) +
    ggplot2::geom_col(position = "dodge", width = 3000) +
    ggplot2::scale_x_datetime(timezone = "Asia/Tokyo")
  layer <- grouped_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  testthat::expect_identical(layer$type, "dodged_bar")
  testthat::expect_identical(series_xs(layer), list(tokyo_text, tokyo_text))
})

test_that("a dodged count bar over UTC date-times on a Tokyo axis is read in Tokyo time", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(grouped_frame(), ggplot2::aes(t, fill = g)) +
    ggplot2::geom_bar(position = "dodge", width = 3000) +
    ggplot2::scale_x_datetime(timezone = "Asia/Tokyo")
  layer <- grouped_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  testthat::expect_identical(layer$type, "dodged_bar")
  testthat::expect_identical(series_xs(layer), list(tokyo_text, tokyo_text))
})

test_that("a stacked bar over UTC date-times on a Tokyo axis is read in Tokyo time", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(grouped_frame(), ggplot2::aes(t, y, fill = g)) +
    ggplot2::geom_col(position = "stack", width = 3000) +
    ggplot2::scale_x_datetime(timezone = "Asia/Tokyo")
  layer <- grouped_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  testthat::expect_identical(layer$type, "stacked_bar")
  testthat::expect_identical(series_xs(layer), list(tokyo_text, tokyo_text))
})

test_that("a horizontal dodged bar over UTC date-times on a Tokyo axis is read in Tokyo time", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(grouped_frame(), ggplot2::aes(x = y, y = t, fill = g)) +
    ggplot2::geom_col(position = "dodge", width = 3000, orientation = "y") +
    ggplot2::scale_y_datetime(timezone = "Asia/Tokyo")
  layer <- grouped_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  # A horizontal bar carries its category, the date-time, in `y`.
  testthat::expect_identical(layer$orientation, "horz")
  testthat::expect_identical(
    lapply(layer$data, function(series) {
      vapply(series, function(point) as.character(point$y), character(1))
    }),
    list(tokyo_text, tokyo_text)
  )
})

test_that("a dodged bar and a line over the same date-times write the same x", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(grouped_frame(), ggplot2::aes(t, y)) +
    ggplot2::geom_col(ggplot2::aes(fill = g), position = "dodge", width = 3000) +
    ggplot2::geom_line(ggplot2::aes(group = g)) +
    ggplot2::scale_x_datetime(timezone = "Asia/Tokyo")
  layers <- grouped_maidr(plot)$subplots[[1]][[1]]$layers

  line_xs <- lapply(layers[[2]]$data, function(series) {
    vapply(series, function(point) as.character(point$x), character(1))
  })
  testthat::expect_identical(series_xs(layers[[1]]), line_xs)
})

test_that("a dodged bar over date-times with no scale zone is read in the data's zone", {
  testthat::skip_if_not_installed("ggplot2")

  # Midnight is written with its time, as a plain bar and a line write it.
  hours <- as.POSIXct("2026-03-08 00:00:00", tz = "America/New_York") + 3600 * (0:2)
  plot <- ggplot2::ggplot(grouped_frame(hours), ggplot2::aes(t, y, fill = g)) +
    ggplot2::geom_col(position = "dodge", width = 3000)
  layer <- grouped_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  # 02:00 does not exist that night in New York.
  expected <- c("2026-03-08 00:00:00", "2026-03-08 01:00:00", "2026-03-08 03:00:00")
  testthat::expect_identical(series_xs(layer), list(expected, expected))
})

test_that("a dodged bar over dates is still read as dates", {
  testthat::skip_if_not_installed("ggplot2")

  plot <- ggplot2::ggplot(
    grouped_frame(as.Date("2026-01-01") + 0:2),
    ggplot2::aes(t, y, fill = g)
  ) +
    ggplot2::geom_col(position = "dodge")
  layer <- grouped_maidr(plot)$subplots[[1]][[1]]$layers[[1]]

  dates <- c("2026-01-01", "2026-01-02", "2026-01-03")
  testthat::expect_identical(series_xs(layer), list(dates, dates))
})

test_that("a candlestick over UTC date-times on a Tokyo axis is read in Tokyo time", {
  testthat::skip_if_not_installed("ggplot2")
  testthat::skip_if_not_installed("tidyquant")

  frame <- data.frame(
    t = utc_hours,
    open = c(100, 105, 110),
    high = c(115, 108, 112),
    low = c(95, 102, 105),
    close = c(110, 103, 111)
  )
  plot <- ggplot2::ggplot(
    frame,
    ggplot2::aes(x = t, open = open, high = high, low = low, close = close)
  ) +
    tidyquant::geom_candlestick() +
    ggplot2::scale_x_datetime(timezone = "Asia/Tokyo")
  layers <- grouped_maidr(plot)$subplots[[1]][[1]]$layers
  candle <- Filter(function(layer) identical(layer$type, "candlestick"), layers)

  testthat::expect_length(candle, 1)
  testthat::expect_identical(
    vapply(candle[[1]]$data, function(point) as.character(point$value), character(1)),
    tokyo_text
  )
})
