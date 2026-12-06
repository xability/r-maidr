# A Base R curve is outlined by its own polyline, not by its plot's first
#
# gridGraphics numbers a plot's `lines` grobs in the order they are drawn,
# whichever call drew them: `plot(x, y, type = "l")`, each `lines()` and each
# smoother drawn with `lines()` share `graphics-plot-<n>-lines-<k>`. The
# smooth layer took the plot's first `lines` grob, so a `lowess()` over a
# drawn line, or a `density()` drawn after a `lines()` over a histogram,
# outlined the user's line instead of itself. A line layer took every `lines`
# grob of the plot, one selector each for its one series, and the frontend,
# which pairs selectors with series, outlined none. Each now takes the grob
# drawn through its own points.

# A page of grobs as gridGraphics names them
curve_page <- function(...) {
  grid::gTree(children = grid::gList(...), name = "page")
}

drawn_curve <- function(k, x, y, element = "lines") {
  grid::linesGrob(
    x, y,
    default.units = "native",
    name = sprintf("graphics-plot-1-%s-%d", element, k)
  )
}

curve_call <- function(function_name, args, index = 1L) {
  list(
    index = index,
    group_index = 1L,
    function_name = function_name,
    plot_call = list(function_name = function_name, args = args)
  )
}

own_x <- c(1, 2, 3, 4, 5, 6, 7, 8)
own_y <- c(2, 1, 4, 3, 6, 5, 8, 7)
fit <- stats::lowess(own_x, own_y)

test_that("a smoother drawn after a line outlines its own polyline", {
  page <- curve_page(drawn_curve(1, own_x, own_y), drawn_curve(2, fit$x, fit$y))
  smooth_info <- curve_call("lines", list(fit), index = 2L)
  smooth <- maidr:::BaseRSmoothLayerProcessor$new(smooth_info)
  testthat::expect_identical(
    smooth$generate_selectors(smooth_info, page),
    list("polyline[id^='graphics-plot-1-lines-2\\.1']")
  )
})

test_that("a line beside a smoother names only its own polyline", {
  page <- curve_page(drawn_curve(1, own_x, own_y), drawn_curve(2, fit$x, fit$y))
  line_info <- curve_call("plot", list(own_x, own_y, type = "l"))
  line <- maidr:::BaseRLineLayerProcessor$new(line_info)
  testthat::expect_identical(
    line$generate_selectors(line_info, page),
    list("#graphics-plot-1-lines-1\\.1 polyline")
  )

  # Drawn after the smoother, it is still found by its points.
  later <- curve_page(drawn_curve(1, fit$x, fit$y), drawn_curve(2, own_x, own_y))
  overlay_info <- curve_call("lines", list(x = own_x, y = own_y), index = 2L)
  overlay <- maidr:::BaseRLineLayerProcessor$new(overlay_info)
  testthat::expect_identical(
    overlay$generate_selectors(overlay_info, later),
    list("#graphics-plot-1-lines-2\\.1 polyline")
  )
})

test_that("two lines on one plot each name their own polyline", {
  other_y <- rev(own_y)
  page <- curve_page(drawn_curve(1, own_x, own_y), drawn_curve(2, own_x, other_y))
  first_info <- curve_call("plot", list(own_x, own_y, type = "l"))
  second_info <- curve_call("lines", list(own_x, other_y), index = 2L)
  first <- maidr:::BaseRLineLayerProcessor$new(first_info)
  second <- maidr:::BaseRLineLayerProcessor$new(second_info)
  testthat::expect_identical(
    first$generate_selectors(first_info, page),
    list("#graphics-plot-1-lines-1\\.1 polyline")
  )
  testthat::expect_identical(
    second$generate_selectors(second_info, page),
    list("#graphics-plot-1-lines-2\\.1 polyline")
  )
})

test_that("on a logarithmic axis a curve is found by the logarithms it is drawn at", {
  page <- curve_page(
    drawn_curve(1, log10(own_x), own_y),
    drawn_curve(2, log10(fit$x), fit$y)
  )
  smooth_info <- curve_call("lines", list(fit), index = 2L)
  smooth <- maidr:::BaseRSmoothLayerProcessor$new(smooth_info)
  testthat::expect_identical(
    smooth$generate_selectors(smooth_info, page),
    list("polyline[id^='graphics-plot-1-lines-2\\.1']")
  )
})

test_that("a curve no grob is drawn through keeps the selectors it had", {
  page <- curve_page(drawn_curve(1, own_x, own_y), drawn_curve(2, own_x, rev(own_y)))

  smooth_info <- curve_call("lines", list(fit), index = 3L)
  smooth <- maidr:::BaseRSmoothLayerProcessor$new(smooth_info)
  testthat::expect_identical(
    smooth$generate_selectors(smooth_info, page),
    list("polyline[id^='graphics-plot-1-lines-1\\.1']")
  )

  # Several series are several grobs, and a matrix is not narrowed.
  matrix_info <- curve_call("matplot", list(cbind(own_y, rev(own_y)), type = "l"))
  matrix_line <- maidr:::BaseRLineLayerProcessor$new(matrix_info)
  testthat::expect_identical(
    matrix_line$generate_selectors(matrix_info, page),
    list(
      "#graphics-plot-1-lines-1\\.1 polyline",
      "#graphics-plot-1-lines-2\\.1 polyline"
    )
  )
})

test_that("grob_drawn_through compares every point, in order", {
  drawn <- drawn_curve(1, own_x, own_y)
  testthat::expect_true(maidr:::grob_drawn_through(drawn, own_x, own_y))
  testthat::expect_false(maidr:::grob_drawn_through(drawn, own_x, rev(own_y)))
  testthat::expect_false(maidr:::grob_drawn_through(drawn, own_x[-1], own_y[-1]))
  testthat::expect_false(maidr:::grob_drawn_through(grid::rectGrob(), own_x, own_y))
})

# What `save_html()` exports for `draw()`: its layers and the page
curve_export <- function(draw) {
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

# The polylines a layer's one selector names in the exported page
named_polylines <- function(doc, selector) {
  path <- if (startsWith(selector, "#")) {
    id <- gsub("\\\\", "", sub(" polyline$", "", sub("^#", "", selector)))
    sprintf("//*[@id='%s']//*[local-name()='polyline']", id)
  } else {
    prefix <- gsub("\\\\", "", sub("'\\]$", "", sub("^polyline\\[id\\^='", "", selector)))
    sprintf("//*[local-name()='polyline'][starts-with(@id, '%s')]", prefix)
  }
  xml2::xml_find_all(doc, path)
}

polyline_point_count <- function(node) {
  length(strsplit(trimws(xml2::xml_attr(node, "points")), "\\s+")[[1]])
}

layer_of_type <- function(layers, type) {
  layers[[which(vapply(layers, function(layer) layer$type, character(1)) == type)]]
}

test_that("drawn, a density over a histogram's line outlines itself", {
  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  set.seed(7)
  values <- stats::rnorm(200)
  d <- stats::density(values)
  chart <- curve_export(function() {
    hist(values, freq = FALSE)
    lines(c(-2, 0, 2), c(0.1, 0.3, 0.1))
    lines(d)
  })

  line <- layer_of_type(chart$layers, "line")
  smooth <- layer_of_type(chart$layers, "smooth")
  testthat::expect_length(line$selectors, 1L)
  testthat::expect_length(smooth$selectors, 1L)

  # The line's polyline has its three points and the density's its 512.
  line_nodes <- named_polylines(chart$doc, line$selectors[[1]])
  smooth_nodes <- named_polylines(chart$doc, smooth$selectors[[1]])
  testthat::expect_length(line_nodes, 1L)
  testthat::expect_length(smooth_nodes, 1L)
  testthat::expect_equal(polyline_point_count(line_nodes[[1]]), 3L)
  testthat::expect_equal(polyline_point_count(smooth_nodes[[1]]), length(d$x))
})

test_that("drawn, a line and the lowess over it each outline their own polyline", {
  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  xs <- c(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
  ys <- c(3, 1, 4, 1, 5, 9, 2, 6, 5, 3)
  chart <- curve_export(function() {
    plot(xs[1:4], ys[1:4], type = "l", xlim = c(1, 10), ylim = c(0, 10))
    lines(stats::lowess(xs, ys))
  })

  line <- layer_of_type(chart$layers, "line")
  smooth <- layer_of_type(chart$layers, "smooth")
  testthat::expect_length(line$selectors, 1L)
  testthat::expect_length(smooth$selectors, 1L)
  line_nodes <- named_polylines(chart$doc, line$selectors[[1]])
  smooth_nodes <- named_polylines(chart$doc, smooth$selectors[[1]])
  testthat::expect_length(line_nodes, 1L)
  testthat::expect_length(smooth_nodes, 1L)
  testthat::expect_equal(polyline_point_count(line_nodes[[1]]), 4L)
  testthat::expect_equal(polyline_point_count(smooth_nodes[[1]]), length(xs))
})
