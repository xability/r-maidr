# Read the actual plot processor output. A point can carry a measure and
# a category together, including when they are drawn by different scales.
read_point_views <- function(plot) {
  figure <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
  figure$subplots[[1]][[1]]$layers
}

point_example <- data.frame(
  x = 1:4, y = c(2, 4, 6, 3), kind = c("b", "a", "b", "a"),
  depth = c(10, 40, 90, 160), weight = c(1, 4, 9, 16)
)

test_that("the whole scatter and the groups share one legend and raw z values", {
  plot <- ggplot2::ggplot(point_example, ggplot2::aes(x, y, colour = kind, size = weight)) +
    ggplot2::geom_point() +
    ggplot2::scale_colour_discrete("Site", breaks = c("b", "a"), labels = c("Bay", "Lake")) +
    ggplot2::scale_size_area("Weight (kg)", max_size = 5)
  layers <- read_point_views(plot)
  expect_identical(vapply(layers, function(layer) layer$name, ""), c("All", "Site Bay", "Site Lake"))
  expect_identical(vapply(layers[[1]]$data, function(p) p$zGroup, ""), rep(c("Bay", "Lake"), 2))
  for (i in seq_along(layers)) {
    layer <- layers[[i]]
    expect_identical(layer$axes$z$label, "Weight (kg)")
    expect_identical(layer$scatterGroups, list(
      label = "Site", levels = list("Bay", "Lake"), views = FALSE
    ))
    rows <- list(1:4, c(1, 3), c(2, 4))[[i]]
    expect_identical(vapply(layer$data, function(p) p[["z"]], 0), point_example$weight[rows])
  }
})

test_that("fill, shape, and explicit groups can supply a category alongside a measure", {
  for (aes in list(
    ggplot2::aes(x, y, fill = kind, colour = depth, size = weight),
    ggplot2::aes(x, y, shape = kind, fill = depth, size = weight),
    ggplot2::aes(x, y, group = kind, alpha = depth)
  )) {
    plot <- ggplot2::ggplot(point_example, aes) + ggplot2::geom_point()
    layers <- read_point_views(plot)
    expect_length(layers, 3)
    expect_identical(layers[[1]]$axes$z$label, "depth")
    expect_identical(vapply(layers[[1]]$data, function(p) p[["z"]], 0), point_example$depth)
    expect_identical(vapply(layers[[1]]$data, function(p) p$zGroup, ""), point_example$kind)
  }
})

test_that("discrete colour and numeric alpha retain both values in each view", {
  plot <- ggplot2::ggplot(point_example, ggplot2::aes(x, y, colour = kind, alpha = depth)) +
    ggplot2::geom_point() + ggplot2::scale_alpha_continuous("Depth (m)", range = c(0.2, 0.8))
  layers <- read_point_views(plot)
  expect_identical(layers[[1]]$axes$z$label, "Depth (m)")
  expect_identical(vapply(layers[[1]]$data, function(p) p[["z"]], 0), point_example$depth)
  expect_identical(vapply(layers[[1]]$data, function(p) p$zGroup, ""), point_example$kind)
  expect_identical(vapply(layers[[2]]$data, function(p) p[["z"]], 0), c(40, 160))
  expect_identical(vapply(layers[[3]]$data, function(p) p[["z"]], 0), c(10, 90))
})

test_that("a category keeps its place in the legend even in a panel showing only that group", {
  data <- transform(point_example, panel = c("A", "A", "B", "A"))
  plot <- ggplot2::ggplot(data, ggplot2::aes(x, y, colour = kind, size = weight * 2)) +
    ggplot2::geom_point() + ggplot2::facet_wrap(~panel)
  cells <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()$subplots[[1]]
  expect_identical(lengths(lapply(cells, function(cell) cell$layers)), c(1L, 1L))
  first <- cells[[1]]$layers[[1]]
  expect_null(first$scatterGroups$views)
  expect_identical(first$scatterGroups$levels, list("a", "b"))
  expect_identical(vapply(first$data, function(p) p[["z"]], 0), c(2, 8, 32))
  second <- cells[[2]]$layers[[1]]
  expect_identical(second$scatterGroups, first$scatterGroups)
  expect_length(second$data, 1L)
  expect_identical(second$data[[1]]$zGroup, "b")
  expect_identical(second$data[[1]][["z"]], 18)
})

test_that("layer data, overrides and inherit.aes determine which mappings are read", {
  base <- ggplot2::ggplot(point_example, ggplot2::aes(x, y, colour = kind, size = weight))
  local <- base + ggplot2::geom_point(
    ggplot2::aes(x, y, alpha = depth), data = function(d) d[4:2, ], inherit.aes = FALSE
  )
  layer <- read_point_views(local)[[1]]
  expect_null(layer$scatterGroups)
  expect_identical(vapply(layer$data, function(p) p[["z"]], 0), point_example$depth[4:2])
  for (plot in list(
    base + ggplot2::geom_point(colour = "red", size = 3),
    ggplot2::ggplot(point_example, ggplot2::aes(x, y, colour = "blue", size = 4)) +
      ggplot2::geom_point(),
    ggplot2::ggplot(point_example, ggplot2::aes(x, y, colour = rep("#ff0000", 4))) +
      ggplot2::geom_point() + ggplot2::scale_colour_identity()
  )) {
    layer <- read_point_views(plot)[[1]]
    expect_null(layer$scatterGroups)
    expect_null(layer$axes$z)
    expect_named(layer$data[[1]], c("x", "y"))
  }
})

test_that("a missing category or value never changes its neighbours' marks", {
  d <- point_example
  d$kind[2] <- NA
  d$depth[3] <- NA
  d$weight[4] <- NA
  plot <- ggplot2::ggplot(d, ggplot2::aes(x, y, fill = kind, colour = depth, size = weight)) +
    ggplot2::geom_point(shape = 21, na.rm = TRUE)
  # The missing size removes the fourth row. A grey point still has a
  # position, even if there is no known colour value to announce for it.
  layers <- read_point_views(plot)
  expect_identical(vapply(layers[[1]]$data, function(p) p$x, 0), as.numeric(1:3))
  expect_null(layers[[1]]$data[[2]]$zGroup)
  expect_null(layers[[1]]$data[[3]][["z"]])
  expect_identical(layers[[1]]$data[[3]]$zGroup, "b")
})

test_that("exported HTML distinguishes missing depth from zero in both views", {
  skip_if_no_render()
  d <- transform(point_example, depth = c(NA_real_, 20, 0, 25))
  plot <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = kind, alpha = depth)) +
    ggplot2::geom_point()
  layers <- layers_from(rendered(plot))

  # The two b points appear in All and again in their own layer.
  for (points in list(layers[[1]]$data[c(1, 3)], layers[[3]]$data)) {
    expect_equal(vapply(points, function(p) p$x, 0), c(1, 3))
    expect_identical(vapply(points, function(p) p$zGroup, ""), c("b", "b"))
    expect_false("z" %in% names(points[[1]]))
    expect_equal(points[[2]][["z"]], 0)
  }
})

test_that("a high-cardinality grouping keeps the data in one reading", {
  data <- data.frame(x = 1:257, y = 257:1)
  layers <- read_point_views(ggplot2::ggplot(data, ggplot2::aes(x, y, group = x)) +
    ggplot2::geom_point())
  expect_length(layers, 1L)
  expect_length(layers[[1]]$data, 257L)
  expect_identical(layers[[1]]$data[[257]]$zGroup, "257")
})

test_that("a missing category is retained with the named groups for the reader", {
  d <- point_example
  d$kind[2] <- NA
  plot <- ggplot2::ggplot(d, ggplot2::aes(x, y, colour = kind, size = weight)) +
    ggplot2::geom_point()
  layers <- read_point_views(plot)
  expect_length(layers, 1L)
  expect_identical(layers[[1]]$scatterGroups, list(label = "kind", levels = list("a", "b")))
  expect_length(layers[[1]]$data, 4L)
  expect_null(layers[[1]]$data[[2]]$zGroup)
  expect_identical(layers[[1]]$data[[2]][["z"]], 4)
})

test_that("a second geom_point uses its own marks, mapping and data", {
  d <- point_example
  plot <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    ggplot2::geom_point() +
    ggplot2::geom_point(ggplot2::aes(colour = kind, size = weight), data = d[4:2, ])
  layers <- read_point_views(plot)
  expect_length(layers, 4L)
  expect_false(identical(layers[[1]]$selectors, layers[[2]]$selectors))
  expect_identical(vapply(layers[[2]]$data, function(p) p[["z"]], 0), d$weight[4:2])
  expect_identical(vapply(layers[[3]]$data, function(p) p[["z"]], 0), d$weight[c(4, 2)])
  container <- sub(" > use$", "", sub("^g", "", layers[[2]]$selectors[[1]]))
  expect_true(startsWith(layers[[3]]$selectors[[1]], container))
})
