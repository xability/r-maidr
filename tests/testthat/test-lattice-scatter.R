# Inspect the actual interactive SVG. The colour, shape and draw order of
# lattice marks can differ from the order of observations in the formula.
skip_slow_file_on_cran()

scatter_render <- function(plot) {
  rendered <- render_lattice(plot)
  expect_false(rendered$fallback)
  rendered
}

test_that("point size and opacity follow the marks, including skipped rows", {
  skip_if_no_lattice()
  d <- data.frame(x = 1:5, y = c(3, NA, 2, 1, 4))
  read <- function(...) {
    plot <- lattice::xyplot(y ~ x, d, ...)
    lattice_rendered_layers(scatter_render(plot))[[1]]
  }
  sized <- read(cex = c(1, 3), alpha = c(0.2, 0.9))
  expect_equal(sized$axes$z$label, "Point size")
  expect_equal(vapply(sized$data, `[[`, 0, "z"), c(1, 1, 3, 1))
  faded <- read(cex = 2, alpha = c(0.2, 0.9))
  expect_equal(faded$axes$z$label, "Opacity")
  expect_equal(vapply(faded$data, `[[`, 0, "z"), c(0.2, 0.2, 0.9, 0.2))
  plain <- read(cex = 2, alpha = 0.8)
  expect_null(plain$axes$z)
  expect_null(plain$scatterGroups)
  expect_identical(names(plain$data[[1]]), c("x", "y"))
})

test_that("missing symbols skip the same rows in the SVG, positions and measurements", {
  skip_if_no_lattice()
  d <- data.frame(x = 1:6, y = 6:1)
  p <- lattice::xyplot(y ~ x, d, pch = c(1, NA, NA, 16), cex = 1:6)
  for (explicit in c(FALSE, TRUE)) {
    plot <- if (explicit) maidr_scatter(p, z = 11:16) else p
    rendered <- scatter_render(plot)
    layer <- lattice_rendered_layers(rendered)[[1]]
    marks <- lattice_selector_nodes(rendered$doc, layer$selectors)
    at <- c(1, 4, 5)
    expect_identical(xml2::xml_attr(marks, "id"), paste0("maidr.xyplot.points.panel.1.1.1.", at))
    expect_equal(vapply(layer$data, `[[`, 0, "x"), d$x[at])
    expect_equal(vapply(layer$data, `[[`, 0, "z"), if (explicit) at + 10 else at)
  }
})

test_that("an explicit group label names both the key and the isolated layers", {
  skip_if_no_lattice()
  d <- data.frame(x = 1:6, y = 6:1, g = c("A", "B"))
  p <- lattice::xyplot(y ~ x, d, groups = g, auto.key = list(title = "Original"))
  plot <- maidr_scatter(p, z = 1:6, group_label = "Station")
  layers <- lattice_rendered_layers(scatter_render(plot))
  expect_identical(vapply(layers, `[[`, "", "name"), c("All", "Station A", "Station B"))
  for (layer in layers) {
    expect_identical(layer$scatterGroups$label, "Station")
  }
})

test_that("grouped scatter uses the key and the actual size per group", {
  skip_if_no_lattice()
  d <- data.frame(x = 1:6, y = 6:1, site = factor(c("b", "a")))
  plot <- lattice::xyplot(
    y ~ x, d, groups = site, cex = 1:6,
    auto.key = list(title = "Location", text = c("North", "South"))
  )
  rendered <- scatter_render(plot)
  layers <- lattice_rendered_layers(rendered)
  expect_equal(vapply(layers, `[[`, "", "name"), c("All", "Location North", "Location South"))
  expect_identical(layers[[1]]$scatterGroups$label, "Location")
  expect_identical(unlist(layers[[1]]$scatterGroups$levels), c("North", "South"))
  expect_equal(vapply(layers[[1]]$data, `[[`, 0, "z"), rep(1:2, each = 3))
  expect_equal(vapply(layers[[1]]$data, `[[`, "", "zGroup"), rep(c("North", "South"), each = 3))

  # Simulate the highlights created by the All layer before opening a
  # subset. Its selector must find one mark for each observation.
  for (layer in layers[-1]) {
    original <- lattice_selector_nodes(rendered$doc, layer$selectors)
    clone <- xml2::xml_add_sibling(original[[1]], original[[1]])
    xml2::xml_set_attr(clone, "data-maidr-owned", "true")
    expect_identical(lattice_selector_counts(rendered$doc, layer$selectors), 3L)
  }
})

test_that("two groups with the same key text still have separate instruments", {
  skip_if_no_lattice()
  plot <- lattice::xyplot(
    mpg ~ wt, mtcars, groups = am, auto.key = list(text = c("Drive", "Drive"))
  )
  layers <- lattice_rendered_layers(scatter_render(plot))
  expect_identical(unlist(layers[[1]]$scatterGroups$levels), c("Drive (0)", "Drive (1)"))
  expect_identical(vapply(layers, `[[`, "", "name"), c("All", "Drive (0)", "Drive (1)"))
})

test_that("a large key keeps every point without creating a page per row", {
  skip_if_no_lattice()
  d <- data.frame(x = 1:257, y = 257:1, id = 1:257)
  plot <- lattice::xyplot(y ~ x, d, groups = id)
  layers <- lattice_rendered_layers(scatter_render(plot))
  expect_length(layers, 1L)
  expect_false(layers[[1]]$scatterGroups$views)
  expect_identical(vapply(layers[[1]]$data, `[[`, "", "zGroup"), as.character(d$id))
})

test_that("depth stays with the original rows across groups, packets and missing values", {
  skip_if_no_lattice()
  d <- data.frame(
    x = 1:12, y = 12:1, site = factor(rep(c("A", "B", "C"), 4)),
    panel = factor(rep(1:2, 6)), depth = 100 + 1:12
  )
  d$y[5] <- NA
  d$depth[c(6, 7)] <- c(NA, 0)
  plot <- lattice::xyplot(
    y ~ x | panel, d, groups = site, subset = x > 2, jitter.x = TRUE,
    cex = c(0.5, 1, 1.5)
  )
  rendered <- scatter_render(maidr_scatter(plot, z = d$depth, z_label = "Depth (m)"))
  layers <- lattice_rendered_layers(rendered)
  all_rows <- integer()
  for (layer in layers) {
    x <- vapply(layer$data, `[[`, 0, "x")
    if (layer$name == "All") all_rows <- c(all_rows, x)
    expect_equal(layer$axes$z$label, "Depth (m)")
    expect_identical(unlist(layer$scatterGroups$levels), levels(d$site))
    expect_identical(vapply(layer$data, `[[`, "", "zGroup"), as.character(d$site[x]))
    z <- vapply(layer$data, function(p) {
      if (is.null(p[["z"]])) NA_real_ else p[["z"]]
    }, 0)
    expect_equal(z, d$depth[x])
    expect_equal(lattice_selector_counts(rendered$doc, layer$selectors), length(x))
  }
  expect_equal(sort(all_rows), setdiff(3:12, 5))
})

test_that("explicit measurements and categories work without visual groups", {
  skip_if_no_lattice()
  d <- data.frame(x = c(1, 1, 1, 2, 2, 3), y = c(2, 2, 2, 1, 4, 3))
  p <- lattice::xyplot(y ~ x, d, cex = 1:6)
  group <- factor(c("b", "a", NA, "a", "b", "c"), levels = c("c", "a", "b"))
  rendered <- scatter_render(maidr_scatter(p, z = 11:16, group = group, group_label = "Team"))
  layers <- lattice_rendered_layers(rendered)
  expect_length(layers, 1L)
  layer <- layers[[1]]
  expect_equal(vapply(layer$data, `[[`, 0, "z"), 11:16)
  expect_identical(unlist(layer$scatterGroups$levels), levels(group))
  expect_equal(layer$scatterGroups$label, "Team")
  expect_null(layer$scatterGroups$views)
  labels <- vapply(layer$data, function(p) {
    if (is.null(p$zGroup)) NA_character_ else p$zGroup
  }, "")
  expect_identical(labels, as.character(group))
})

test_that("ungrouped panels use source subscripts for explicit measurements", {
  skip_if_no_lattice()
  d <- data.frame(x = 1:8, y = 8:1, panel = factor(rep(1:2, 4)))
  p <- lattice::xyplot(y ~ x | panel, d, subset = x > 2, subscripts = TRUE)
  layers <- lattice_rendered_layers(scatter_render(maidr_scatter(p, z = d$x * 10)))
  expect_length(layers, 2L)
  for (layer in layers) {
    expect_equal(vapply(layer$data, `[[`, 0, "z"), vapply(layer$data, `[[`, 0, "x") * 10)
  }
})

test_that("sorting spikes carries the scatter measurement with the row", {
  skip_if_no_lattice()
  d <- data.frame(x = c(5, 3, 4, 1, 2), y = c(20, 43, 32, 65, 93))
  p <- lattice::xyplot(y ~ x, d, type = c("h", "p"))
  layers <- lattice_rendered_layers(scatter_render(maidr_scatter(p, z = d$x * 10)))
  layer <- layers[[which(vapply(layers, `[[`, "", "type") == "point")]]
  expect_equal(vapply(layer$data, `[[`, 0, "z"), sort(d$x) * 10)
})
