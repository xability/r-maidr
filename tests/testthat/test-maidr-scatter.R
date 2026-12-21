test_that("a scatter declaration belongs only to the call that drew it", {
  count <- 0L
  layers <- base_r_layers(function() {
    depth <- c(0, 50, NA, 100)
    group <- factor(c("a", "b", "a", "b"), levels = c("b", "a"))
    maidr_scatter(
      plot({ count <<- count + 1L; c(1, 1, 1, 2) }, c(2, 2, 2, 5), cex = 1:4),
      z = depth, group = group, z_label = "Depth (m)", group_label = "Team"
    )
    depth[] <- -1
    points(2, 2)
  })
  expect_equal(count, 1L)
  expect_length(layers, 4L)
  expect_identical(vapply(layers[1:3], `[[`, "", "name"), c("All", "Team b", "Team a"))
  all <- layers[[1]]
  expect_identical(all$axes$z$label, "Depth (m)")
  expect_identical(unlist(all$scatterGroups$levels), c("b", "a"))
  expect_equal(all$data[[1]][["z"]], 0)
  expect_null(all$data[[3]][["z"]])
  expect_equal(all$data[[3]]$zGroup, "a")
  expect_equal(vapply(layers[[2]]$data, `[[`, 0, "z"), c(50, 100))
  expect_null(layers[[4]]$scatterGroups)
  expect_null(layers[[4]]$data[[1]][["z"]])
})

test_that("a bare frame and a points call read only the observations drawn", {
  layers <- base_r_layers(function() {
    plot(1:8, 1:8, type = "n", xlab = "Station", ylab = "Temperature")
    maidr_scatter(points(c(1, NA, 3, 4), 4:1), z = c("A", "A", "B", "A"))
  })
  expect_length(layers, 3L)
  expect_equal(vapply(layers[[1]]$data, `[[`, 0, "x"), c(1, 3, 4))
  expect_identical(layers[[1]]$axes$x$label, "Station")
  expect_identical(layers[[1]]$axes$y$label, "Temperature")
  expect_equal(vapply(layers[[1]]$data, `[[`, "", "zGroup"), c("A", "B", "A"))
  expect_match(layers[[3]]$selectors[[1]], "\\.3:not([data-maidr-owned])", fixed = TRUE)
})

test_that("native Base R sizes, fill colours and symbols follow the legend", {
  layers <- base_r_layers(function() {
    plot(1:4, 4:1, cex = c(1, 2), bg = c("gold", "red"), pch = 21)
    legend("topright", c("Lake", "Bay"), pch = 21, pt.bg = c("red", "gold"))
  })
  expect_identical(layers[[1]]$axes$z$label, "Point size")
  expect_equal(vapply(layers[[1]]$data, `[[`, 0, "z"), c(1, 2, 1, 2))
  expect_equal(vapply(layers[[2]]$data, `[[`, 0, "x"), c(2, 4))

  shapes <- base_r_layers(function() {
    plot(1:4, 4:1, pch = c(1, 5))
    legend("bottomleft", c("Circle", "Diamond"), pch = c(1, 5))
  })
  expect_equal(shapes[[2]]$name, "Circle")
  expect_equal(shapes[[3]]$name, "Diamond")
  expect_null(shapes[[1]]$axes$z)
})

test_that("colour indices are not distances and constant styles are silent", {
  layer <- base_r_layers(function() {
    plot(1:4, 4:1, col = c(1, 2), cex = 2, pch = c(16, 21), bg = "gold")
  })[[1]]
  expect_null(layer$axes$z)
  expect_null(layer$scatterGroups)

  opacity <- base_r_layers(function() {
    plot(1:4, 4:1, col = c("#CC221180", "#CC2211FF"))
  })[[1]]
  expect_identical(opacity$axes$z$label, "Opacity")
  expect_equal(vapply(opacity$data, `[[`, 0, "z"), rep(c(128 / 255, 1), 2))
})

test_that("numeric legend captions and blank categories have unambiguous readings", {
  layers <- base_r_layers(function() {
    plot(1:4, 4:1, col = c(1, 2))
    legend("topright", legend = c(4, 6), col = 1:2, pch = 1, title = "Cylinders")
  })
  expect_identical(vapply(layers, `[[`, "", "name"), c("All", "Cylinders 4", "Cylinders 6"))

  layers <- base_r_layers(function() {
    maidr_scatter(plot(1:4, 4:1), group = c(" Oak ", " ", "Pine", "Oak"))
  })
  expect_length(layers, 1L)
  expect_identical(unlist(layers[[1]]$scatterGroups$levels), c("Oak", "Pine"))
  expect_null(layers[[1]]$data[[2]]$zGroup)
})

test_that("a named palette supplies names and a missing group stays in All", {
  cols <- c(Pine = "blue", Oak = "red")
  layers <- base_r_layers(function() {
    plot(1:4, 4:1, col = cols[c("Pine", "Oak", "Oak", "Pine")])
  })
  expect_equal(unlist(layers[[1]]$scatterGroups$levels), names(cols))
  expect_equal(layers[[2]]$name, "Pine")

  missing <- base_r_layers(function() {
    maidr_scatter(plot(1:4, 4:1), group = c("Oak", NA, "Pine", "Oak"), z = 5:8)
  })
  expect_length(missing, 1L)
  expect_length(missing[[1]]$data, 4L)
  expect_null(missing[[1]]$data[[2]]$zGroup)
  expect_equal(missing[[1]]$data[[2]][["z"]], 6)
})

test_that("a panel keeps its own cloud and groups", {
  chart <- base_r_figure(function() {
    par(mfrow = c(1, 2))
    maidr_scatter(plot(1:4, 4:1), z = 1:4, group = c("a", "b", "a", "b"))
    plot(1:3, 3:1)
  })
  first <- chart$subplots[[1]][[1]]$layers[[1]]
  expect_equal(vapply(first$data, `[[`, 0, "z"), 1:4)
  expect_equal(unlist(first$scatterGroups$levels), c("a", "b"))
  expect_null(first$scatterGroups$views)
  expect_null(chart$subplots[[1]][[2]]$layers[[1]]$scatterGroups)
})

test_that("bad mappings do not get recycled or attached to the previous chart", {
  layers <- base_r_layers(function() {
    plot(1:3, 3:1)
    expect_error(maidr_scatter(NULL, z = 1:3), "single recorded")
    expect_error(maidr_scatter(NULL), "Supply")
    expect_error(maidr_scatter(NULL, z = "A", group = "B"), "one category")
    expect_error(maidr_scatter(NULL, z = 1:3, group = "A"), "per row")
    expect_error(maidr_scatter(NULL, z = 1:3, z_label = ""), "label")
    expect_error(maidr_scatter(points(2, 2), z = 1:2), "original scatter row")
  })
  expect_null(layers[[1]]$axes$z)
  expect_null(layers[[2]]$axes$z)
})

test_that("lattice declarations require known source rows", {
  skip_if_no_lattice()
  # The default for conditioned plots varies across lattice releases.
  # Check the actual packet data, including a plot missing just one map.
  p <- lattice::xyplot(mpg ~ wt | cyl, mtcars, subscripts = TRUE)
  expect_s3_class(maidr_scatter(p, z = mtcars$hp), "trellis")
  p$panel.args[[1L]]$subscripts <- NULL
  expect_error(maidr_scatter(p, z = mtcars$hp), "subscripts")
  p <- lattice::xyplot(mpg ~ wt, mtcars, subset = cyl == 4, subscripts = FALSE)
  expect_error(maidr_scatter(p, z = mtcars$hp), "subscripts")
  p <- lattice::xyplot(mpg ~ wt, mtcars, groups = factor(cyl))
  expect_error(maidr_scatter(p, group = mtcars$gear), "groups already")
  expect_error(maidr_scatter(p, z = 1:2), "per original")
  p <- lattice::xyplot(mpg ~ wt, mtcars, subscripts = TRUE)
  expect_error(maidr_scatter(p, z = 1:33), "per original")
  expect_error(maidr_scatter(lattice::xyplot(mpg ~ wt, mtcars, type = "l"),
                             z = mtcars$hp), "with points")
})
