# A heatmap is read in the order it is drawn
#
# maidr.js reads a heat layer's `data.points` and `data.y` top row first and
# `data.x` left to right, and pairs one selector over all the rects with the
# cells a column at a time, each column from the bottom. The rows were
# emitted in the order of the axis's levels, which is the drawn order only on
# an axis drawn the ordinary way round: under `scale_y_discrete(limits = rev)`
# the top row was read as the bottom one, so the up arrow moved down. A tile
# on a continuous scale is drawn at its transformed value, which was matched
# against the untransformed levels: under `scale_y_reverse()` every cell was
# read as missing, and under `scale_y_log10()` most were.
# Each axis is now read in the order its scale draws it, and where the tiles
# are not drawn in the order the frontend pairs them in, each cell is named
# by its own tile.

skip_if_not_installed("ggplot2")

# The cells of the first layer of each panel, as a matrix named by the labels
heat_points_matrix <- function(plot) {
  figure <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
  lapply(unlist(figure$subplots, recursive = FALSE), function(cell) {
    data <- cell$layers[[1]]$data
    matrix(
      unlist(data$points),
      nrow = length(data$y), byrow = TRUE,
      dimnames = list(unlist(data$y), unlist(data$x))
    )
  })
}

# The exported layer and page
drawn_heat <- function(plot) {
  html <- rendered(plot)
  list(layer = layers_from(html)[[1]], doc = xml2::read_html(html))
}

# Where the rect a cell selector names is drawn: its lower-left corner, in
# the exported page's coordinates, which grow upward
cell_rect <- function(doc, selector) {
  group <- gsub("\\\\", "", sub("^g#(.*) > rect.*$", "\\1", selector))
  k <- as.integer(sub("^.*:nth-of-type\\(([0-9]+)\\)$", "\\1", selector))
  rects <- xml2::xml_find_all(
    doc, sprintf("//*[@id='%s']/*[local-name()='rect']", group)
  )
  rect <- rects[[k]]
  c(
    x = as.numeric(xml2::xml_attr(rect, "x")),
    y = as.numeric(xml2::xml_attr(rect, "y"))
  )
}

# Each cell's rect is drawn where the grid says: row 1 the bottom row, and
# each row left to right. A cell with no tile, `null` in the grid, is passed
# over.
expect_grid_drawn_in_place <- function(drawn) {
  grid <- drawn$layer$selectors
  testthat::expect_type(grid, "list")
  testthat::expect_length(grid, length(drawn$layer$data$y))
  corners <- lapply(grid, function(row) {
    named <- Filter(function(selector) is.character(selector) && !is.na(selector), row)
    vapply(named, function(selector) cell_rect(drawn$doc, selector), numeric(2))
  })
  corners <- Filter(function(row) length(row) > 0L, corners)
  bottoms <- vapply(corners, function(row) row["y", 1], numeric(1))
  testthat::expect_false(is.unsorted(bottoms, strictly = TRUE))
  for (row in corners) {
    testthat::expect_false(is.unsorted(row["x", ], strictly = TRUE))
    testthat::expect_length(unique(row["y", ]), 1L)
  }
}

rows_of_y <- data.frame(
  x = rep(c("a", "b"), times = 3),
  y = rep(1:3, each = 2),
  score = 1:6
)

test_that("under scale_y_reverse() the top row is read first, and every cell is read", {
  plot <- ggplot2::ggplot(rows_of_y, ggplot2::aes(x, y, fill = score)) +
    ggplot2::geom_tile() +
    ggplot2::scale_y_reverse()
  # y = 1 is drawn at the top.
  testthat::expect_equal(
    heat_points_matrix(plot),
    list(matrix(
      c(1, 2, 3, 4, 5, 6),
      nrow = 3, byrow = TRUE, dimnames = list(c("1", "2", "3"), c("a", "b"))
    ))
  )
})

test_that("under scale_y_reverse() each cell outlines its own tile", {
  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  plot <- ggplot2::ggplot(rows_of_y, ggplot2::aes(x, y, fill = score)) +
    ggplot2::geom_tile() +
    ggplot2::scale_y_reverse()
  drawn <- drawn_heat(plot)
  expect_grid_drawn_in_place(drawn)
  # The top row's first cell, (a, 1), is the first tile drawn.
  grid <- drawn$layer$selectors
  testthat::expect_match(grid[[3]][[1]], ":nth-of-type\\(1\\)$")
})

test_that("under scale_x_reverse() the columns run as drawn, right to left in value", {
  columns <- data.frame(
    x = rep(1:3, times = 2),
    y = rep(c("p", "q"), each = 3),
    score = 1:6
  )
  plot <- ggplot2::ggplot(columns, ggplot2::aes(x, y, fill = score)) +
    ggplot2::geom_tile() +
    ggplot2::scale_x_reverse()
  testthat::expect_equal(
    heat_points_matrix(plot),
    list(matrix(
      c(6, 5, 4, 3, 2, 1),
      nrow = 2, byrow = TRUE, dimnames = list(c("q", "p"), c("3", "2", "1"))
    ))
  )

  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  expect_grid_drawn_in_place(drawn_heat(plot))
})

test_that("discrete limits reversed, by value or by function, read the top row first", {
  rows <- data.frame(
    x = rep(c("a", "b"), times = 3),
    y = rep(c("p", "q", "r"), each = 2),
    score = 1:6
  )
  # p is drawn at the top.
  expected <- list(matrix(
    c(1, 2, 3, 4, 5, 6),
    nrow = 3, byrow = TRUE, dimnames = list(c("p", "q", "r"), c("a", "b"))
  ))
  base <- ggplot2::ggplot(rows, ggplot2::aes(x, y, fill = score)) + ggplot2::geom_tile()

  by_value <- base + ggplot2::scale_y_discrete(limits = c("r", "q", "p"))
  testthat::expect_equal(heat_points_matrix(by_value), expected)

  by_function <- base + ggplot2::scale_y_discrete(limits = rev)
  testthat::expect_equal(heat_points_matrix(by_function), expected)

  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  expect_grid_drawn_in_place(drawn_heat(by_function))
})

test_that("a heatmap on a log scale reads its cells", {
  logged <- data.frame(
    x = rep(c("a", "b"), times = 3),
    y = rep(c(1, 10, 100), each = 2),
    score = 1:6
  )
  plot <- ggplot2::ggplot(logged, ggplot2::aes(x, y, fill = score)) +
    ggplot2::geom_tile() +
    ggplot2::scale_y_log10()
  testthat::expect_equal(
    heat_points_matrix(plot),
    list(matrix(
      c(5, 6, 3, 4, 1, 2),
      nrow = 3, byrow = TRUE, dimnames = list(c("100", "10", "1"), c("a", "b"))
    ))
  )
})

test_that("each panel of a faceted heatmap on a reversed axis reads its top row first", {
  halves <- rbind(
    transform(rows_of_y, half = "H1"),
    transform(rows_of_y, half = "H2", score = score + 10)
  )
  plot <- ggplot2::ggplot(halves, ggplot2::aes(x, y, fill = score)) +
    ggplot2::geom_tile() +
    ggplot2::scale_y_reverse() +
    ggplot2::facet_wrap(~half)
  one <- matrix(
    c(1, 2, 3, 4, 5, 6),
    nrow = 3, byrow = TRUE, dimnames = list(c("1", "2", "3"), c("a", "b"))
  )
  testthat::expect_equal(heat_points_matrix(plot), list(one, one + 10))
})

test_that("an ordinary heatmap keeps its one selector", {
  skip_if_no_render()
  plot <- ggplot2::ggplot(rows_of_y, ggplot2::aes(x, factor(y), fill = score)) +
    ggplot2::geom_tile()
  layer <- layers_from(rendered(plot))[[1]]
  testthat::expect_type(layer$selectors, "character")
  testthat::expect_length(layer$selectors, 1L)
})

test_that("tiles drawn from data of their own, row by row, outline their own cells", {
  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  # Not reordered before drawing, so drawn a row at a time where the frontend
  # pairs a single selector's rects a column at a time.
  tiles <- data.frame(x = c(1, 2, 1, 2), y = c(1, 1, 2, 2), z = c(5, 6, 7, 8))
  plot <- ggplot2::ggplot() +
    ggplot2::geom_tile(data = tiles, ggplot2::aes(x, y, fill = z))
  drawn <- drawn_heat(plot)
  testthat::expect_equal(drawn$layer$data$points, list(list(7, 8), list(5, 6)))
  expect_grid_drawn_in_place(drawn)
})

# Under coord_flip() x is drawn up the side and y along the bottom. Read as
# the data lies, the grid's rows were the drawn columns, so the right arrow
# moved up a tile and the up arrow right.
flipped_cells <- data.frame(
  group = rep(c("a", "b"), times = 3),
  level = rep(c("p", "q", "r"), each = 2),
  score = 1:6
)

test_that("under coord_flip() the grid is turned round as drawn", {
  plot <- ggplot2::ggplot(flipped_cells, ggplot2::aes(group, level, fill = score)) +
    ggplot2::geom_tile() +
    ggplot2::coord_flip()
  # group is drawn up the side, b at the top; level along the bottom.
  testthat::expect_equal(
    heat_points_matrix(plot),
    list(matrix(
      c(2, 4, 6, 1, 3, 5),
      nrow = 2, byrow = TRUE, dimnames = list(c("b", "a"), c("p", "q", "r"))
    ))
  )
  figure <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
  axes <- figure$subplots[[1]][[1]]$layers[[1]]$axes
  testthat::expect_identical(axes$x$label, "level")
  testthat::expect_identical(axes$y$label, "group")

  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  expect_grid_drawn_in_place(drawn_heat(plot))
})

test_that("a binned heatmap under coord_flip() is turned round too", {
  set.seed(3)
  cloud <- data.frame(u = stats::runif(60, 0, 3), v = stats::runif(60, 0, 2))
  upright <- ggplot2::ggplot(cloud, ggplot2::aes(u, v)) +
    ggplot2::geom_bin_2d(bins = c(3, 2))
  flipped <- upright + ggplot2::coord_flip()
  standing <- heat_points_matrix(upright)[[1]]
  lying <- heat_points_matrix(flipped)[[1]]
  # The top row of the flipped grid is the upright grid's last column, read
  # from the bottom up.
  testthat::expect_equal(dim(lying), rev(dim(standing)))
  turned <- t(standing)[rev(seq_len(ncol(standing))), rev(seq_len(nrow(standing)))]
  testthat::expect_equal(unname(lying), unname(turned))

  skip_if_no_render()
  testthat::skip_if_not_installed("xml2")
  expect_grid_drawn_in_place(drawn_heat(flipped))
})

test_that("heat_flip_grid turns rows into columns and keeps each cell's tile", {
  grid <- list(
    points = list(c(5, 6), c(3, 4), c(1, 2)),
    x = c("a", "b"),
    y = c("r", "q", "p"),
    cells = list(c(1L, 4L), c(2L, 5L), c(3L, NA))
  )
  flipped <- maidr:::heat_flip_grid(grid)
  testthat::expect_identical(flipped$x, c("p", "q", "r"))
  testthat::expect_identical(flipped$y, c("b", "a"))
  testthat::expect_equal(flipped$points, list(c(2, 4, 6), c(1, 3, 5)))
  testthat::expect_identical(flipped$cells, list(c(1L, 2L, 3L), c(4L, 5L, NA)))
})
