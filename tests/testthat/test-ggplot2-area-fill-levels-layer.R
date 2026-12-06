# An area layer names each series after its fill level (#449).
#
# ggplot2 numbers a layer's groups from the fill the layer draws, evaluated on
# the data the layer draws: its own `data =`, or else the plot's, under its
# own `aes()` and, unless `inherit.aes = FALSE`, the plot's. Read from the
# plot's data and mapping instead, a layer with data or a fill of its own
# names its series after levels it does not draw, or names none.

skip_if_not_installed("ggplot2")

library(ggplot2)

fill_layer_data <- function() {
  data.frame(
    year = rep(2000:2003, 3),
    grp = rep(c("a", "b", "c"), each = 4),
    kind = rep(c("x", "y", "z"), times = 4),
    val = c(3, 5, 4, 7, 2, 3, 6, 5, 1, 2, 2, 3)
  )
}

fill_layer_process <- function(plot, layer_index = 1) {
  processor <- maidr:::Ggplot2AreaLayerProcessor$new(
    list(layer_index = layer_index, index = layer_index, plot = plot)
  )
  processor$process(plot, NULL, ggplot2::ggplot_build(plot))
}

# The label each series carries, read from its first point.
fill_layer_labels <- function(result) {
  vapply(result$data, function(series) {
    label <- series[[1]]$z
    if (is.null(label)) NA_character_ else label
  }, character(1))
}

test_that("a layer with its own data and fill names its series from them", {
  df <- fill_layer_data()
  plot <- ggplot() + geom_area(data = df, aes(year, val, fill = grp))

  result <- fill_layer_process(plot)

  testthat::expect_equal(fill_layer_labels(result), c("a", "b", "c"))
})

test_that("a layer's own fill mapping wins over the plot's", {
  df <- fill_layer_data()
  # The plot maps fill to `kind`; the layer draws `grp`, and so does its
  # legend.
  plot <- ggplot(df, aes(year, val, fill = kind)) + geom_area(aes(fill = grp))

  result <- fill_layer_process(plot)

  testthat::expect_equal(fill_layer_labels(result), c("a", "b", "c"))
})

test_that("an inherited fill is read on the layer's own data", {
  plot_df <- fill_layer_data()
  layer_df <- fill_layer_data()
  layer_df$grp <- rep(c("p", "q", "r"), each = 4)
  plot <- ggplot(plot_df, aes(year, val, fill = grp)) +
    geom_area(data = layer_df)

  result <- fill_layer_process(plot)

  testthat::expect_equal(fill_layer_labels(result), c("p", "q", "r"))
})

test_that("a layer whose data is a function reads the rows it keeps", {
  df <- fill_layer_data()
  plot <- ggplot(df, aes(year, val, fill = grp)) +
    geom_area(data = function(d) d[d$grp != "a", , drop = FALSE])

  result <- fill_layer_process(plot)

  testthat::expect_equal(fill_layer_labels(result), c("b", "c"))
})

test_that("a layer that does not inherit the plot's fill names no series by it", {
  df <- fill_layer_data()
  plot <- ggplot(df, aes(year, val, fill = grp)) +
    geom_area(aes(year, val, group = kind), inherit.aes = FALSE)

  result <- fill_layer_process(plot)

  # Three bands, grouped by `kind`, none of them filled by `grp`.
  testthat::expect_length(result$data, 3)
  testthat::expect_false(any(fill_layer_labels(result) %in% c("a", "b", "c")))
})

test_that("a second area layer reads its own fill, not the first layer's", {
  df <- fill_layer_data()
  other <- data.frame(
    year = rep(2000:2003, 2),
    team = rep(c("left", "right"), each = 4),
    val = c(1, 1, 2, 2, 3, 3, 4, 4)
  )
  plot <- ggplot(df, aes(year, val, fill = grp)) +
    geom_area() +
    geom_area(data = other, aes(fill = team))

  first <- fill_layer_process(plot, 1)
  second <- fill_layer_process(plot, 2)

  testthat::expect_equal(fill_layer_labels(first), c("a", "b", "c"))
  testthat::expect_equal(fill_layer_labels(second), c("left", "right"))
})
