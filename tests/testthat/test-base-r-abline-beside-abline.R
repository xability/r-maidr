# A Base R `abline()` is outlined by its own grob, not by every abline's
#
# gridGraphics names what `abline()` draws after the kind of line --
# `graphics-plot-<n>-abline-ab-<k>` for `a` and `b`, `-abline-h-<k>` and
# `-abline-v-<k>` for `h` and `v` -- and an abline layer took every one of
# them on its plot. Beside a second `abline()`, a `qqline()`, or the `v` of
# its own `abline(h = , v = )`, a layer of one series named two grobs or
# more, and the frontend, which pairs selectors with series, outlined none.
# Each now takes the grob that draws the line it reads.

# A page of grobs as gridGraphics names them
abline_page <- function(...) {
  grid::gTree(children = grid::gList(...), name = "page")
}

# What `abline(a, b)` draws: a lines grob across the plot's x range
drawn_ab <- function(k, a, b, x = c(0.64, 10.36)) {
  grid::linesGrob(
    x, a + b * x,
    default.units = "native",
    name = sprintf("graphics-plot-1-abline-ab-%d", k)
  )
}

# What `abline(h = )` and `abline(v = )` draw: one segments grob each
drawn_h <- function(k, h) {
  grid::segmentsGrob(
    0, grid::unit(h, "native"), 1, grid::unit(h, "native"),
    name = sprintf("graphics-plot-1-abline-h-%d", k)
  )
}

drawn_v <- function(k, v) {
  grid::segmentsGrob(
    grid::unit(v, "native"), 0, grid::unit(v, "native"), 1,
    name = sprintf("graphics-plot-1-abline-v-%d", k)
  )
}

plot_x <- c(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
plot_y <- c(3, 1, 4, 1, 5, 9, 2, 6, 5, 3)

abline_call <- function(args, function_name = "abline", high = NULL, index = 2L) {
  if (is.null(high)) {
    high <- list(function_name = "plot", args = list(plot_x, plot_y))
  }
  list(
    index = index,
    group_index = 1L,
    function_name = function_name,
    plot_call = list(function_name = function_name, args = args),
    group = list(high_call = high)
  )
}

abline_selectors <- function(info, page) {
  processor <- if (identical(info$function_name, "qqline")) {
    maidr:::BaseRQqlineLayerProcessor$new(info)
  } else {
    maidr:::BaseRLineLayerProcessor$new(info)
  }
  processor$generate_selectors(info, page)
}

test_that("two horizontal lines each name their own grob", {
  page <- abline_page(drawn_h(1, 2), drawn_h(2, 5), drawn_ab(1, 1, 0.5))
  testthat::expect_identical(
    abline_selectors(abline_call(list(h = 2)), page),
    list("#graphics-plot-1-abline-h-1\\.1 polyline")
  )
  testthat::expect_identical(
    abline_selectors(abline_call(list(h = 5), index = 3L), page),
    list("#graphics-plot-1-abline-h-2\\.1 polyline")
  )
})

test_that("a line given by a and b, or by a fit, names its own grob", {
  page <- abline_page(drawn_h(1, 2), drawn_ab(1, 1, 0.5), drawn_v(1, 4))
  testthat::expect_identical(
    abline_selectors(abline_call(list(1, 0.5), index = 3L), page),
    list("#graphics-plot-1-abline-ab-1\\.1 polyline")
  )

  fit <- stats::lm(plot_y ~ plot_x)
  coefficients <- unname(stats::coef(fit))
  fitted_page <- abline_page(drawn_h(1, 2), drawn_ab(1, coefficients[1], coefficients[2]))
  testthat::expect_identical(
    abline_selectors(abline_call(list(fit), index = 3L), fitted_page),
    list("#graphics-plot-1-abline-ab-1\\.1 polyline")
  )
})

test_that("two a, b lines are told apart by what they draw", {
  page <- abline_page(drawn_ab(1, 0, 1), drawn_ab(2, 1, 0.5))
  testthat::expect_identical(
    abline_selectors(abline_call(list(1, 0.5), index = 3L), page),
    list("#graphics-plot-1-abline-ab-2\\.1 polyline")
  )
  testthat::expect_identical(
    abline_selectors(abline_call(list(a = 0, b = 1)), page),
    list("#graphics-plot-1-abline-ab-1\\.1 polyline")
  )
})

test_that("abline(h = , v = ) names the horizontal line it is read as", {
  page <- abline_page(drawn_h(1, 3), drawn_v(1, 4), drawn_h(2, 7))
  testthat::expect_identical(
    abline_selectors(abline_call(list(h = 3, v = 4)), page),
    list("#graphics-plot-1-abline-h-1\\.1 polyline")
  )
  testthat::expect_identical(
    abline_selectors(abline_call(list(v = 4), index = 3L), page),
    list("#graphics-plot-1-abline-v-1\\.1 polyline")
  )
})

test_that("several h values drawn by one call are that call's grob", {
  page <- abline_page(drawn_h(1, c(2, 4, 6)), drawn_h(2, 4))
  testthat::expect_identical(
    abline_selectors(abline_call(list(h = c(2, 4, 6))), page),
    list("#graphics-plot-1-abline-h-1\\.1 polyline")
  )
  testthat::expect_identical(
    abline_selectors(abline_call(list(h = 4), index = 3L), page),
    list("#graphics-plot-1-abline-h-2\\.1 polyline")
  )
})

test_that("on a logarithmic axis a line is found where gridGraphics draws it", {
  # `h` on a logarithmic y axis is drawn at its log10().
  page <- abline_page(drawn_h(1, log10(2)), drawn_h(2, log10(50)))
  testthat::expect_identical(
    abline_selectors(abline_call(list(h = 50), index = 3L), page),
    list("#graphics-plot-1-abline-h-2\\.1 polyline")
  )

  # `a` and `b` are drawn in the axes' own units: a + b * log10(x).
  logged <- abline_page(drawn_h(1, 2), drawn_ab(1, 1, 0.5, x = log10(c(0.9, 11))))
  testthat::expect_identical(
    abline_selectors(abline_call(list(1, 0.5)), logged),
    list("#graphics-plot-1-abline-ab-1\\.1 polyline")
  )

  # `untf = TRUE` draws the data's line as a curve through 101 points.
  curve_x <- seq(log10(0.9), log10(11), length.out = 101)
  untf <- abline_page(
    drawn_h(1, 2),
    grid::linesGrob(
      curve_x, 1 + 0.5 * 10^curve_x,
      default.units = "native", name = "graphics-plot-1-abline-ab-1"
    )
  )
  testthat::expect_identical(
    abline_selectors(abline_call(list(1, 0.5, untf = TRUE)), untf),
    list("#graphics-plot-1-abline-ab-1\\.1 polyline")
  )
})

test_that("a qqline() beside an abline() names its own grob", {
  sample <- c(-1.2, 0.4, 2.1, -0.3, 0.8, 1.5, -2.2, 0.1, 0.9, -0.6)
  quantiles <- as.vector(stats::quantile(sample, c(0.25, 0.75), names = FALSE))
  theoretical <- stats::qnorm(c(0.25, 0.75))
  slope <- diff(quantiles) / diff(theoretical)
  intercept <- quantiles[[1]] - slope * theoretical[[1]]
  page <- abline_page(drawn_ab(1, intercept, slope, x = c(-1.7, 1.7)), drawn_h(1, 0))

  high <- list(function_name = "qqnorm", args = list(sample))
  testthat::expect_identical(
    abline_selectors(abline_call(list(sample), "qqline", high), page),
    list("#graphics-plot-1-abline-ab-1\\.1 polyline")
  )
  testthat::expect_identical(
    abline_selectors(abline_call(list(h = 0), high = high, index = 3L), page),
    list("#graphics-plot-1-abline-h-1\\.1 polyline")
  )
})

test_that("a line no grob draws keeps the selectors it had", {
  page <- abline_page(drawn_h(1, 2), drawn_ab(1, 1, 0.5))
  testthat::expect_identical(
    abline_selectors(abline_call(list(3, 0.25)), page),
    list(
      "#graphics-plot-1-abline-h-1\\.1 polyline",
      "#graphics-plot-1-abline-ab-1\\.1 polyline"
    )
  )

  # One abline on the plot is named as it was.
  alone <- abline_page(drawn_h(1, 2))
  testthat::expect_identical(
    abline_selectors(abline_call(list(h = 9)), alone),
    list("#graphics-plot-1-abline-h-1\\.1 polyline")
  )
})

# What `save_html()` exports for `draw()`: its layers and the page
abline_export <- function(draw) {
  grDevices::pdf(NULL)
  device_id <- grDevices::dev.cur()
  clear_base_r_device(device_id)
  file <- tempfile(fileext = ".html")
  on.exit(
    {
      clear_base_r_device(device_id)
      if (device_id %in% grDevices::dev.list()) grDevices::dev.off(device_id)
      unlink(file)
    },
    add = TRUE
  )
  draw()
  suppressWarnings(suppressMessages(save_html(file = file)))
  html <- paste(readLines(file, warn = FALSE), collapse = "\n")
  list(
    layers = layers_from(html),
    doc = xml2::read_html(html)
  )
}

# The polylines a layer's one `#<id> polyline` selector names in the page
abline_polylines <- function(doc, selector) {
  id <- gsub("\\\\", "", sub(" polyline$", "", sub("^#", "", selector)))
  xml2::xml_find_all(
    doc,
    sprintf("//*[@id='%s']//*[local-name()='polyline']", id)
  )
}

# The SVG y of each end of a polyline
polyline_end_y <- function(node) {
  ends <- strsplit(trimws(xml2::xml_attr(node, "points")), "\\s+")[[1]]
  as.numeric(vapply(strsplit(ends, ","), function(end) end[[2]], character(1)))
}

line_layers <- function(layers) {
  Filter(function(layer) identical(layer$type, "line"), layers)
}

test_that("drawn, each abline outlines its own line", {
  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  chart <- abline_export(function() {
    plot(plot_x, plot_y)
    abline(h = 2)
    abline(h = 5)
    abline(1, 0.5)
  })

  lines <- line_layers(chart$layers)
  testthat::expect_length(lines, 3L)
  selectors <- vapply(lines, function(layer) {
    testthat::expect_length(layer$selectors, 1L)
    layer$selectors[[1]]
  }, character(1))
  testthat::expect_identical(
    selectors,
    c(
      "#graphics-plot-1-abline-h-1\\.1 polyline",
      "#graphics-plot-1-abline-h-2\\.1 polyline",
      "#graphics-plot-1-abline-ab-1\\.1 polyline"
    )
  )

  nodes <- lapply(selectors, function(selector) abline_polylines(chart$doc, selector))
  for (found in nodes) testthat::expect_length(found, 1L)
  low <- polyline_end_y(nodes[[1]][[1]])
  high <- polyline_end_y(nodes[[2]][[1]])
  sloped <- polyline_end_y(nodes[[3]][[1]])
  # Both horizontal lines are flat, at two heights, and the third is not.
  testthat::expect_equal(low[[1]], low[[2]])
  testthat::expect_equal(high[[1]], high[[2]])
  testthat::expect_false(isTRUE(all.equal(low[[1]], high[[1]])))
  testthat::expect_false(isTRUE(all.equal(sloped[[1]], sloped[[2]])))
})

test_that("drawn, a qqline and an abline(h = 0) each outline their own line", {
  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  sample <- c(-1.2, 0.4, 2.1, -0.3, 0.8, 1.5, -2.2, 0.1, 0.9, -0.6)
  chart <- abline_export(function() {
    qqnorm(sample)
    qqline(sample)
    abline(h = 0)
  })

  lines <- line_layers(chart$layers)
  testthat::expect_length(lines, 2L)
  testthat::expect_identical(
    lapply(lines, function(layer) layer$selectors),
    list(
      list("#graphics-plot-1-abline-ab-1\\.1 polyline"),
      list("#graphics-plot-1-abline-h-1\\.1 polyline")
    )
  )
  for (layer in lines) {
    testthat::expect_length(abline_polylines(chart$doc, layer$selectors[[1]]), 1L)
  }
})
