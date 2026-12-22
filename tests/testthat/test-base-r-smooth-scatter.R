# smoothScatter() draws a density image with a few points on it. It is read
# as the scatter plot it stands for.

skip_if_not_installed("KernSmooth")

test_that("every point is read, and marked where R drew them all", {
  set.seed(1)
  x <- stats::rnorm(30)
  y <- stats::rnorm(30)
  layers <- base_r_layers(function() smoothScatter(x, y, xlab = "A", main = "Cloud"))
  expect_length(layers, 1L)
  layer <- layers[[1]]
  expect_identical(layer$type, "point")
  expect_identical(layer$title, "Cloud")
  expect_identical(layer$axes$x$label, "A")
  read <- vapply(layer$data, function(point) c(point$x, point$y), numeric(2))
  expect_equal(read[, order(read[1, ])], rbind(x, y)[, order(x)], ignore_attr = TRUE)
  expect_length(layer$selectors, 1L)
})

test_that("points R left out of the drawing are read without a mark", {
  x <- cbind(1:150, (1:150)^2)
  layer <- base_r_layers(function() smoothScatter(x))[[1]]
  expect_length(layer$data, 150L)
  expect_length(layer$selectors, 0L)

  within <- base_r_layers(function() smoothScatter(x, xlim = c(1, 50)))[[1]]
  expect_length(within$data, 50L)
})

test_that("a vertical line over a histogram spans its bars", {
  layers <- base_r_layers(function() {
    hist(c(1, 2, 2, 3, 3, 3), breaks = 0:3)
    abline(v = 2)
  })
  line <- layers[[2]]$data[[1]]
  expect_equal(vapply(line, `[[`, 1, "x"), c(2, 2))
  expect_equal(vapply(line, `[[`, 1, "y"), c(-0.12, 3.12))
})
