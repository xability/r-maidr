# A Base R `points()` layer is outlined by its own points, not the plot's
#
# gridGraphics numbers a plot's `points` grobs in the order they are drawn,
# whichever call drew them: `plot(x, y)`, each `points()` and the keys of a
# `legend()` share `graphics-plot-<n>-points-<k>`. A point layer took the
# plot's first `points` grob, so in `plot(x, y); points(x2, y2)` the second
# layer outlined the first layer's points. Each layer drawn by `plot()` or
# `points()` now takes the grob drawn through its own coordinates.

# A page of grobs as gridGraphics names them
points_page <- function(...) {
  grid::gTree(children = grid::gList(...), name = "page")
}

drawn_points <- function(k, x, y) {
  grid::pointsGrob(
    x, y,
    default.units = "native",
    name = sprintf("graphics-plot-1-points-%d", k)
  )
}

points_call <- function(function_name, args, index = 1L) {
  list(
    index = index,
    group_index = 1L,
    function_name = function_name,
    plot_call = list(function_name = function_name, args = args)
  )
}

point_selectors <- function(info, page) {
  maidr:::BaseRPointLayerProcessor$new(info)$generate_selectors(info, page)
}

cloud_x <- c(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
cloud_y <- c(3, 1, 4, 1, 5, 9, 2, 6, 5, 3)
extra_x <- c(2.5, 4.5, 6.5, 8.5)
extra_y <- c(7, 8, 7, 8)

test_that("points() over plot() names its own points", {
  page <- points_page(drawn_points(1, cloud_x, cloud_y), drawn_points(2, extra_x, extra_y))
  testthat::expect_identical(
    point_selectors(points_call("plot", list(cloud_x, cloud_y)), page),
    list("g#graphics-plot-1-points-1\\.1 > use")
  )
  testthat::expect_identical(
    point_selectors(points_call("points", list(extra_x, extra_y), index = 2L), page),
    list("g#graphics-plot-1-points-2\\.1 > use")
  )
})

test_that("each of two points() calls names its own points", {
  page <- points_page(
    drawn_points(1, cloud_x, cloud_y),
    drawn_points(2, extra_x, extra_y),
    drawn_points(3, extra_x, rev(extra_y))
  )
  testthat::expect_identical(
    point_selectors(points_call("points", list(x = extra_x, y = rev(extra_y)), 3L), page),
    list("g#graphics-plot-1-points-3\\.1 > use")
  )
  testthat::expect_identical(
    point_selectors(points_call("points", list(extra_x, extra_y), 2L), page),
    list("g#graphics-plot-1-points-2\\.1 > use")
  )
})

test_that("a plot whose legend draws points keeps its own points", {
  # A legend's keys are a `points` grob of the same plot, drawn after it.
  page <- points_page(drawn_points(1, cloud_x, cloud_y), drawn_points(2, c(8.5, 8.5), c(9, 8.5)))
  testthat::expect_identical(
    point_selectors(points_call("plot", list(cloud_x, cloud_y)), page),
    list("g#graphics-plot-1-points-1\\.1 > use")
  )
})

test_that("on a logarithmic axis points are found by the logarithms they are drawn at", {
  page <- points_page(
    drawn_points(1, log10(cloud_x), cloud_y),
    drawn_points(2, log10(extra_x), extra_y)
  )
  testthat::expect_identical(
    point_selectors(points_call("points", list(extra_x, extra_y), 2L), page),
    list("g#graphics-plot-1-points-2\\.1 > use")
  )
})

test_that("points no grob is drawn through keep the plot's first points grob", {
  page <- points_page(drawn_points(1, cloud_x, cloud_y), drawn_points(2, extra_x, extra_y))
  testthat::expect_identical(
    point_selectors(points_call("points", list(extra_x, rev(extra_y)), 2L), page),
    list("g#graphics-plot-1-points-1\\.1 > use")
  )

  # Only `plot()` and `points()` are read by their coordinates: another
  # chart drawn through this processor keeps the first grob.
  testthat::expect_identical(
    point_selectors(points_call("stripchart", list(extra_x, extra_y), 2L), page),
    list("g#graphics-plot-1-points-1\\.1 > use")
  )

  # One points grob on the plot is named as it was.
  alone <- points_page(drawn_points(1, cloud_x, cloud_y))
  testthat::expect_identical(
    point_selectors(points_call("points", list(extra_x, extra_y), 2L), alone),
    list("g#graphics-plot-1-points-1\\.1 > use")
  )
})

# What `save_html()` exports for `draw()`: its layers and the page
points_export <- function(draw) {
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

# The `<use>` elements a layer's one `g#<id> > use` selector names
named_uses <- function(doc, selector) {
  id <- gsub("\\\\", "", sub(" > use$", "", sub("^g#", "", selector)))
  xml2::xml_find_all(doc, sprintf("//*[@id='%s']/*[local-name()='use']", id))
}

test_that("drawn, points() over plot() outlines its own points", {
  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  chart <- points_export(function() {
    plot(cloud_x, cloud_y, ylim = c(0, 10))
    points(extra_x, extra_y, pch = 19)
  })

  testthat::expect_identical(
    vapply(chart$layers, function(layer) layer$type, character(1)),
    c("point", "point")
  )
  # Read back from the page's JSON, one selector is a character vector.
  testthat::expect_identical(
    lapply(chart$layers, function(layer) layer$selectors),
    list(
      "g#graphics-plot-1-points-1\\.1 > use",
      "g#graphics-plot-1-points-2\\.1 > use"
    )
  )
  # Each selector names one mark per point of its own layer.
  for (layer in chart$layers) {
    testthat::expect_length(named_uses(chart$doc, layer$selectors[[1]]), length(layer$data))
  }
  testthat::expect_length(chart$layers[[2]]$data, length(extra_x))
})
