scatter_style_page <- function(draw) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  ggplotify::as.grob(draw)
}

test_that("formula styles follow the subset, including missing coordinate positions", {
  d <- data.frame(
    x = 1:5, y = c(2, NA, 4, 1, 3), size = c(2, 0.5, 1, 1.5, 3),
    symbol = 21:25, outline = 5:1, shade = c("red", "gold", "cyan", "blue", "black")
  )
  page <- scatter_style_page(function() {
    graphics::par(cex = 1.5)
    graphics::plot(
      y ~ x, data = d, subset = x != 1, col = outline, bg = shade,
      pch = symbol, cex = size
    )
  })
  args <- list(col = quote(outline), bg = quote(shade), pch = d$symbol, cex = d$size)
  info <- list(plot_call = list(args = args, pars = list(cex = 1.5)))
  styles <- base_scatter_styles(info, page, list("g#graphics-plot-1-points-1\\.1 > use"), 4L)

  expect_equal(styles$col, d$outline[-1])
  expect_equal(styles$bg, d$shade[-1])
  expect_equal(styles$pch, d$symbol[-1])
  expect_equal(styles$cex, d$size[-1])
})

test_that("an overlay reads its own point symbols, fill, and recycled sizes", {
  page <- scatter_style_page(function() {
    graphics::plot(1:4, 4:1, col = "red")
    graphics::par(cex = 2)
    graphics::points(
      1:4, 1:4, col = 1:2, pch = c(16, 21), bg = "gold", cex = c(0.5, 1.5)
    )
  })
  info <- list(
    function_name = "points", group_index = 1L, index = 2L,
    plot_call = list(args = list(x = 1:4, y = 1:4), pars = list(cex = 2))
  )
  selectors <- BaseRPointLayerProcessor$new(info)$generate_selectors(info, page)
  styles <- base_scatter_styles(info, page, selectors, 4L)

  expect_equal(styles$col, c(1, 2, 1, 2))
  expect_equal(styles$bg, c(NA, "gold", NA, "gold"))
  expect_equal(styles$pch, c(16, 21, 16, 21))
  expect_equal(styles$cex, c(0.5, 1.5, 0.5, 1.5))
})

test_that("the fallback recycles native arguments and leaves expressions alone", {
  args <- list(col = quote(stop("do not evaluate")), pch = c("a", "b"), bg = "red", cex = 1:2)
  info <- list(plot_call = list(args = args, pars = list(cex = 2)))
  styles <- base_scatter_styles(info, NULL, list(), 3L)

  expect_null(styles$col)
  expect_null(styles$bg)
  expect_equal(styles$pch, c("a", "b", "a"))
  expect_equal(styles$cex, c(1, 2, 1))
})

test_that("recording plot and points formulas keeps sizes aligned with visible rows", {
  d <- data.frame(
    x = 1:5, y = c(2, NA, 4, 1, 3), extra = c(3, 5, 1, NA, 2),
    size = c(2, 0.5, 1, 1.5, 3)
  )
  old <- options(na.action = "na.fail")
  on.exit(options(old), add = TRUE)
  layers <- base_r_layers(function() {
    graphics::par(cex = 1.5)
    plot(y ~ x, d, subset = x != 1, cex = size)
    graphics::par(cex = 2)
    points(extra ~ x, data = d, subset = x != 1, cex = size)
  })

  expect_length(layers, 2L)
  expect_equal(vapply(layers[[1]]$data, function(p) p$x, numeric(1)), c(3, 4, 5))
  expect_equal(vapply(layers[[1]]$data, function(p) p$z, numeric(1)), c(1, 1.5, 3))
  expect_equal(vapply(layers[[2]]$data, function(p) p$x, numeric(1)), c(2, 3, 5))
  expect_equal(vapply(layers[[2]]$data, function(p) p$z, numeric(1)), c(0.5, 1, 3))
})

test_that("a subsetted formula keeps the measurement and SVG number of each mark", {
  d <- data.frame(
    x = 1:5, y = c(2, NA, 4, 1, 3), depth = 10 * (1:5),
    site = c("A", "B", "A", "B", "A")
  )
  layers <- base_r_layers(function() {
    maidr_scatter(plot(y ~ x, data = d, subset = x > 1), z = d$depth, group = d$site)
  })
  expect_equal(vapply(layers[[1]]$data, `[[`, 0, "z"), c(30, 40, 50))
  expect_equal(layers[[3]]$name, "B")
  expect_equal(layers[[3]]$data[[1]]$x, 4)
  # The first row of the subset occupies mark 1, even though it is missing.
  expect_match(layers[[3]]$selectors[[1]], "points-1\\.1\\.3:", fixed = TRUE)
})

test_that("a formula may select a source row twice or out of order", {
  d <- data.frame(x = 1:5, y = 5:1, depth = 10 * (1:5))
  layers <- base_r_layers(function() {
    maidr_scatter(plot(y ~ x, data = d, subset = c(4, 2, 4)), z = d$depth)
  })
  expect_equal(vapply(layers[[1]]$data, `[[`, 0, "z"), c(40, 20, 40))
})

test_that("overlaid calls at identical coordinates keep their own sizes and marks", {
  layers <- base_r_layers(function() {
    plot(1:4, 1:4, cex = 1:4, pch = 21)
    points(1:4, 1:4, cex = 4:1, pch = 19)
  })
  expect_equal(vapply(layers[[1]]$data, `[[`, 0, "z"), 1:4)
  expect_equal(vapply(layers[[2]]$data, `[[`, 0, "z"), 4:1)
  expect_match(layers[[2]]$selectors[[1]], "points-2", fixed = TRUE)
})
