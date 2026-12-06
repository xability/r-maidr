# An area under a transformed y scale read its bands in the scale's units
# (#457).
#
# ggplot2 transforms y before the stat and stacks after it, so a band's
# height in the built data, `ymax - ymin`, is the transformed value: under
# `scale_y_log10()` a band of 100 read 2 and a band of 0.1 read -1, under
# `scale_y_sqrt()` a band of 16 read 4, and under `scale_y_reverse()` a band
# of 10 read -10. Each band now reads its own value in data units, as it
# reads without the scale. The height keeps its sign, which the inverse
# needs; the tests over negative values guard that.

area_layer <- function(plot, row = 1L, col = 1L) {
  # A stack under log10 or sqrt warns that its top is not drawn at its
  # total; test-ggplot2-area-nonadditive-stack.R tests that warning. Only
  # that one is muffled here, so any other warning still fails loudly.
  schema <- withCallingHandlers(
    maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data(),
    warning = function(w) {
      if (grepl("does not add", conditionMessage(w), fixed = TRUE)) {
        invokeRestart("muffleWarning")
      }
    }
  )
  schema$subplots[[row]][[col]]$layers[[1]]
}

# The series of a layer, one list of points each.
layer_series <- function(layer) {
  rows <- layer$data
  if (length(rows) && is.list(rows[[1]]) && is.null(names(rows[[1]]))) {
    return(rows)
  }
  list(rows)
}

# Each band's y in x order, named by the band's label ("" when unnamed).
band_ys <- function(layer) {
  series <- layer_series(layer)
  out <- lapply(series, function(points) {
    xs <- vapply(points, function(p) as.numeric(p$x), numeric(1))
    ys <- vapply(points, function(p) as.numeric(p$y), numeric(1))
    ys[order(xs)]
  })
  names(out) <- vapply(series, function(points) {
    z <- points[[1]]$z
    if (is.null(z)) "" else as.character(z)
  }, character(1))
  out
}

# The data's own y per band, in x order, named as `band_ys()` names them.
data_ys <- function(data, group = NULL) {
  if (is.null(group)) {
    return(list(data$y[order(data$x)]))
  }
  parts <- split(data, data[[group]])
  lapply(parts, function(part) part$y[order(part$x)])
}

expect_bands <- function(actual, expected) {
  testthat::expect_setequal(names(actual), names(expected))
  for (name in names(expected)) {
    testthat::expect_equal(actual[[name]], expected[[name]], tolerance = 1e-9)
  }
}

single <- data.frame(x = 1:4, y = c(1, 10, 100, 1000))

# Two bands at the same x, so no vertex is interpolated between them.
stacked <- data.frame(
  x = rep(1:3, 2),
  y = c(10, 100, 1000, 2, 5, 20),
  g = rep(c("a", "b"), each = 3)
)

test_that("a single area under log10 reads its own y", {
  testthat::skip_if_not_installed("ggplot2")

  layer <- area_layer(
    ggplot2::ggplot(single, ggplot2::aes(x, y)) +
      ggplot2::geom_area() +
      ggplot2::scale_y_log10()
  )

  testthat::expect_equal(unname(band_ys(layer)), data_ys(single), tolerance = 1e-9)
})

test_that("a stacked area under log10 reads each band's own y", {
  testthat::skip_if_not_installed("ggplot2")

  layer <- area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area() +
      ggplot2::scale_y_log10()
  )

  expect_bands(band_ys(layer), data_ys(stacked, "g"))
})

test_that("a band below 1 under log10 reads its own y", {
  testthat::skip_if_not_installed("ggplot2")

  # log10 sends these below zero, so ggplot2 stacks them as negatives.
  small <- data.frame(
    x = rep(1:3, 2),
    y = c(0.1, 0.5, 2, 0.01, 3, 0.2),
    g = rep(c("a", "b"), each = 3)
  )
  layer <- area_layer(
    ggplot2::ggplot(small, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area() +
      ggplot2::scale_y_log10()
  )

  expect_bands(band_ys(layer), data_ys(small, "g"))
})

test_that("a single and a stacked area under sqrt read their own y", {
  testthat::skip_if_not_installed("ggplot2")

  squares <- data.frame(x = 1:4, y = c(1, 4, 9, 16))
  layer <- area_layer(
    ggplot2::ggplot(squares, ggplot2::aes(x, y)) +
      ggplot2::geom_area() +
      ggplot2::scale_y_sqrt()
  )
  testthat::expect_equal(unname(band_ys(layer)), data_ys(squares), tolerance = 1e-9)

  layer <- area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area() +
      ggplot2::scale_y_sqrt()
  )
  expect_bands(band_ys(layer), data_ys(stacked, "g"))
})

test_that("a stacked area under scale_y_reverse() reads each band's own y", {
  testthat::skip_if_not_installed("ggplot2")

  layer <- area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area() +
      ggplot2::scale_y_reverse()
  )

  expect_bands(band_ys(layer), data_ys(stacked, "g"))
})

test_that("a stacked area over negative values still keeps their sign", {
  testthat::skip_if_not_installed("ggplot2")

  signed <- data.frame(
    x = rep(1:3, 2),
    y = c(3, 5, 2, -1, -2, -3),
    g = rep(c("a", "b"), each = 3)
  )
  layer <- area_layer(
    ggplot2::ggplot(signed, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area()
  )

  expect_bands(band_ys(layer), data_ys(signed, "g"))
})

test_that("an unstacked area over negative values still keeps their sign", {
  testthat::skip_if_not_installed("ggplot2")

  dips <- data.frame(x = 1:4, y = c(2, -1, -3, 4))
  layer <- area_layer(
    ggplot2::ggplot(dips, ggplot2::aes(x, y)) +
      ggplot2::geom_area(position = "identity")
  )

  testthat::expect_equal(unname(band_ys(layer)), data_ys(dips), tolerance = 1e-9)
})

test_that("each panel of a free-y facet under log10 reads its own y", {
  testthat::skip_if_not_installed("ggplot2")

  faceted <- rbind(
    transform(stacked, p = "low"),
    transform(stacked, y = y * 1000, p = "high")
  )
  plot <- ggplot2::ggplot(faceted, ggplot2::aes(x, y, fill = g)) +
    ggplot2::geom_area() +
    ggplot2::scale_y_log10() +
    ggplot2::facet_wrap(~p, scales = "free_y")

  # facet_wrap orders panels by level: "high", then "low".
  high <- area_layer(plot, 1L, 1L)
  low <- area_layer(plot, 1L, 2L)
  expect_bands(band_ys(high), data_ys(faceted[faceted$p == "high", ], "g"))
  expect_bands(band_ys(low), data_ys(faceted[faceted$p == "low", ], "g"))
})

test_that("a stacked area without a scale still reads its own y", {
  testthat::skip_if_not_installed("ggplot2")

  layer <- area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area()
  )

  expect_bands(band_ys(layer), data_ys(stacked, "g"))
})

test_that("a filled area still reads proportions", {
  testthat::skip_if_not_installed("ggplot2")

  layer <- area_layer(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area(position = "fill")
  )
  ys <- band_ys(layer)

  testthat::expect_identical(layer$type, "stacked_normalized_area")
  testthat::expect_equal(ys$a + ys$b, rep(1, 3), tolerance = 1e-9)
  testthat::expect_equal(ys$a, c(10 / 12, 100 / 105, 1000 / 1020), tolerance = 1e-9)
})
