# A levelplot on a reversed axis is read in the order it is drawn
#
# lattice draws an axis from its first limit to its second, so
# `ylim = c(3.5, 0.5)` puts y = 1 at the top. maidr.js reads a heat layer's
# `data.points` and `data.y` top row first; the grid was read in the order of
# the values, so the top row was read as the bottom one and the up arrow
# moved down. `xlim` given high to low mirrored the columns the same way.

skip_if_no_lattice()

reversed_field <- function() {
  field <- expand.grid(x = 1:4, y = 1:3)
  field$z <- c(3, 8, 1, 6, 2, 9, 12, 4, 7, 5, 11, 10)
  field
}

reversed_layer <- function(rendered) {
  testthat::expect_false(rendered$fallback)
  lattice_rendered_layers(rendered)[[1]]
}

reversed_grid <- function(layer) {
  do.call(rbind, lapply(layer$data$points, function(row) {
    vapply(row, function(v) if (is.null(v)) NA_real_ else as.numeric(v), numeric(1))
  }))
}

# The centre of the one rect each cell's selector names, as a matrix per
# coordinate laid out like the selector grid: row 1 the bottom row
reversed_centres <- function(rendered, layer) {
  grid <- layer$selectors
  centre <- function(selector, name) {
    nodes <- lattice_selector_nodes(rendered$doc, selector)
    testthat::expect_length(nodes, 1L)
    at <- function(attr) as.numeric(xml2::xml_attr(nodes[[1]], attr))
    if (name == "x") at("x") + at("width") / 2 else at("y") + at("height") / 2
  }
  lapply(c(x = "x", y = "y"), function(name) {
    do.call(rbind, lapply(grid, function(row) {
      vapply(row, function(selector) centre(selector, name), numeric(1))
    }))
  })
}

# The exported SVG's y grows upward, so the bottom row has the smallest y.
expect_drawn_bottom_up_left_right <- function(rendered, layer) {
  centres <- reversed_centres(rendered, layer)
  testthat::expect_false(is.unsorted(centres$y[, 1], strictly = TRUE))
  testthat::expect_false(is.unsorted(centres$x[1, ], strictly = TRUE))
}

test_that("ylim given high to low is read top row first, y = 1 at the top", {
  field <- reversed_field()
  rendered <- render_lattice(lattice::levelplot(z ~ x * y, data = field, ylim = c(3.5, 0.5)))
  layer <- reversed_layer(rendered)

  testthat::expect_equal(unlist(layer$data$y), c("1", "2", "3"))
  testthat::expect_equal(unlist(layer$data$x), c("1", "2", "3", "4"))
  cells <- unname(tapply(field$z, list(field$y, field$x), identity))
  # Row y = 1 is drawn at the top, so it is read first.
  testthat::expect_equal(reversed_grid(layer), cells)
  expect_drawn_bottom_up_left_right(rendered, layer)
})

test_that("xlim given high to low is read right to left in value", {
  field <- reversed_field()
  rendered <- render_lattice(lattice::levelplot(z ~ x * y, data = field, xlim = c(4.5, 0.5)))
  layer <- reversed_layer(rendered)

  testthat::expect_equal(unlist(layer$data$x), c("4", "3", "2", "1"))
  testthat::expect_equal(unlist(layer$data$y), c("3", "2", "1"))
  cells <- unname(tapply(field$z, list(field$y, field$x), identity))
  testthat::expect_equal(reversed_grid(layer), cells[3:1, 4:1])
  expect_drawn_bottom_up_left_right(rendered, layer)
})

test_that("lattice_limits_reversed reads only numeric limits given high to low", {
  testthat::expect_true(maidr:::lattice_limits_reversed(c(10, 0)))
  testthat::expect_false(maidr:::lattice_limits_reversed(c(0, 10)))
  testthat::expect_false(maidr:::lattice_limits_reversed(c("b", "a")))
  testthat::expect_false(maidr:::lattice_limits_reversed(NULL))
  testthat::expect_false(maidr:::lattice_limits_reversed(c(NA, 1)))
})
