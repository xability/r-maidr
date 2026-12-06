# An image() on a reversed axis is read in the order it is drawn
#
# `image(z)` draws row i of `z` at x = i and column j at y = j, so the grid
# read top row first is `t(z)` turned upside down. Given `ylim` high to low,
# R draws the y axis down the plot: column 1 is then the top row, and it was
# read as the bottom one, so the up arrow moved down. `xlim` high to low
# mirrored the columns the same way. The rects are still drawn from the
# matrix's first row and column, so the selectors turn with the reading.

image_values <- matrix(1:6, nrow = 3)

image_call <- function(...) {
  args <- c(list(image_values), list(...))
  names(args)[1] <- ""
  list(
    index = 1,
    type = "heat",
    function_name = "image",
    group_index = 1,
    # As the orchestrator records it: without `group`, `layer_info$group`
    # would partially match `group_index`.
    group = list(low_calls = list()),
    plot_call = list(function_name = "image", args = args)
  )
}

image_children <- function(grid) {
  t(vapply(grid, function(row) {
    vapply(row, function(selector) {
      as.integer(sub("^.*:nth-child\\(([0-9]+)\\)$", "\\1", selector))
    }, integer(1))
  }, integer(length(grid[[1]]))))
}

read_image <- function(layer_info) {
  processor <- maidr:::BaseRHeatmapLayerProcessor$new(layer_info)
  data <- processor$extract_data(layer_info)
  grid <- processor$generate_selectors(layer_info, list(name = "page"), data)
  list(data = data, children = image_children(grid))
}

test_that("an ordinary image() is read with column 1 of z at the bottom", {
  read <- read_image(image_call())
  testthat::expect_equal(unlist(read$data$y), c("2", "1"))
  testthat::expect_equal(lapply(read$data$points, unlist), list(4:6, 1:3))
  # The grid's rows run bottom first; the rects, row by row from the bottom.
  testthat::expect_equal(read$children, rbind(1:3, 4:6))
})

test_that("image() with ylim high to low is read with column 1 of z at the top", {
  read <- read_image(image_call(ylim = c(1.5, -0.5)))
  testthat::expect_equal(unlist(read$data$y), c("1", "2"))
  testthat::expect_equal(unlist(read$data$x), c("1", "2", "3"))
  testthat::expect_equal(lapply(read$data$points, unlist), list(1:3, 4:6))
  # The bottom row drawn is column 2 of z, the second row of rects.
  testthat::expect_equal(read$children, rbind(4:6, 1:3))
})

test_that("image() with xlim high to low is read right to left in value", {
  read <- read_image(image_call(xlim = c(1.5, -0.5)))
  testthat::expect_equal(unlist(read$data$x), c("3", "2", "1"))
  testthat::expect_equal(unlist(read$data$y), c("2", "1"))
  testthat::expect_equal(lapply(read$data$points, unlist), list(6:4, 3:1))
  testthat::expect_equal(read$children, rbind(3:1, 6:4))
})

test_that("drawn with ylim high to low, each cell's selector names its own rect", {
  testthat::skip_if_not_installed("xml2")
  testthat::skip_if_not_installed("jsonlite")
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
  image(image_values, ylim = c(1.5, -0.5))
  suppressWarnings(suppressMessages(save_html(file = file)))
  html <- paste(readLines(file, warn = FALSE), collapse = "\n")
  layer <- layers_from(html)[[1]]
  doc <- xml2::read_html(html)

  testthat::expect_equal(unlist(layer$data$y), c("1", "2"))
  corner <- function(selector) {
    group <- gsub("\\\\", "", sub("^g#(.*) > rect.*$", "\\1", selector))
    k <- as.integer(sub("^.*:nth-child\\(([0-9]+)\\)$", "\\1", selector))
    rect <- xml2::xml_find_all(doc, sprintf("//*[@id='%s']/*", group))[[k]]
    c(
      x = as.numeric(xml2::xml_attr(rect, "x")),
      y = as.numeric(xml2::xml_attr(rect, "y"))
    )
  }
  corners <- lapply(layer$selectors, function(row) vapply(row, corner, numeric(2)))
  # The exported page's y grows upward: row 1 of the grid is the lowest.
  bottoms <- vapply(corners, function(row) row["y", 1], numeric(1))
  testthat::expect_false(is.unsorted(bottoms, strictly = TRUE))
  for (row in corners) {
    testthat::expect_false(is.unsorted(row["x", ], strictly = TRUE))
  }
})
