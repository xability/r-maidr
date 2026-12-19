# A layer is read under the plot's axis title unless it is one of several
# layers that plot different things on that axis (#349)
#
# A layer's own `aes(y = ...)` used to replace the axis title outright, so
# `geom_histogram(aes(y = after_stat(density))) + labs(y = "Density")` was
# announced as "after_stat(density) is 0.07" while the axis said "Density".
# The layer's own name is only worth more than the title when another layer
# plots something else on the same axis, as in
# `geom_col(aes(y = sales)) + geom_line(aes(y = target))`.

layer_axis_labels <- function(plot) {
  layers <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()$
    subplots[[1]][[1]]$layers
  lapply(layers, function(layer) {
    c(x = layer$axes$x$label, y = layer$axes$y$label)
  })
}

y_labels <- function(plot) {
  vapply(layer_axis_labels(plot), function(axes) axes[["y"]], character(1))
}

density_labs <- function() {
  ggplot2::labs(
    title = "Highway mileage",
    x = "Highway miles per gallon",
    y = "Density"
  )
}

test_that("a one-layer plot keeps its labs() title for a stat mapping", {
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(hwy)) +
    ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(density)),
      bins = 15
    ) +
    density_labs()

  testthat::expect_identical(y_labels(p), "Density")
})

test_that("the same mapping at the top level reads the same", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(
    ggplot2::mpg,
    ggplot2::aes(hwy, ggplot2::after_stat(density))
  ) +
    ggplot2::geom_histogram(bins = 15) +
    density_labs()

  testthat::expect_identical(y_labels(p), "Density")
})

test_that("a histogram's stat mapping agrees with the density curve over it", {
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(hwy)) +
    ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(density)),
      bins = 15
    ) +
    ggplot2::geom_density() +
    density_labs()

  labels <- layer_axis_labels(p)
  testthat::expect_length(labels, 2)
  for (axes in labels) {
    testthat::expect_identical(
      axes,
      c(x = "Highway miles per gallon", y = "Density")
    )
  }
})

test_that("the two layers with the mapping at the top level read the same", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(
    ggplot2::mpg,
    ggplot2::aes(hwy, ggplot2::after_stat(density))
  ) +
    ggplot2::geom_histogram(bins = 15) +
    ggplot2::geom_density() +
    density_labs()

  testthat::expect_identical(y_labels(p), c("Density", "Density"))
})

test_that("two layers mapping the same stat each keep the labs() title", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(hwy)) +
    ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(count)),
      bins = 15
    ) +
    ggplot2::geom_freqpoly(
      ggplot2::aes(y = ggplot2::after_stat(count)),
      bins = 15
    ) +
    ggplot2::labs(y = "Number of cars")

  testthat::expect_identical(
    y_labels(p),
    c("Number of cars", "Number of cars")
  )
})

test_that("a layer mapping x itself keeps the labs() x title", {
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg) +
    ggplot2::geom_histogram(ggplot2::aes(x = hwy), bins = 15) +
    ggplot2::labs(x = "Highway miles per gallon")

  testthat::expect_identical(
    layer_axis_labels(p)[[1]][["x"]],
    "Highway miles per gallon"
  )
})

sales <- function() {
  data.frame(
    month = factor(month.abb[1:6], levels = month.abb[1:6]),
    sales = c(10, 12, 9, 14, 15, 13),
    target = c(11, 11, 12, 12, 13, 13)
  )
}

test_that("layers that agree on what they plot share the labs() title", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(sales()) +
    ggplot2::geom_line(ggplot2::aes(month, sales, group = 1)) +
    ggplot2::geom_point(ggplot2::aes(month, sales)) +
    ggplot2::labs(x = "Month", y = "Units sold")

  for (axes in layer_axis_labels(p)) {
    testthat::expect_identical(axes, c(x = "Month", y = "Units sold"))
  }
})

test_that("layers plotting different variables are each named for theirs", {
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(sales(), ggplot2::aes(month)) +
    ggplot2::geom_col(ggplot2::aes(y = sales)) +
    ggplot2::geom_line(ggplot2::aes(y = target, group = 1))

  testthat::expect_identical(y_labels(p), c("sales", "target"))

  # The one axis title cannot tell them apart, so it does not replace them.
  testthat::expect_identical(
    y_labels(p + ggplot2::labs(y = "Units")),
    c("sales", "target")
  )
})

test_that("a stat mapping named for itself is named as ggplot2 names it", {
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(hwy)) +
    ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(density)),
      bins = 15
    ) +
    ggplot2::geom_line(ggplot2::aes(y = cty / 100))

  testthat::expect_identical(y_labels(p), c("density", "cty/100"))
})

test_that("mapping_label() drops the stage and the old computed spellings", {
  testthat::skip_if_not_installed("ggplot2")

  label <- function(mapping) maidr:::mapping_label(mapping)

  testthat::expect_identical(label(rlang::quo(after_stat(density))), "density")
  testthat::expect_identical(label(rlang::quo(after_scale(fill))), "fill")
  testthat::expect_identical(label(rlang::quo(stat(density))), "density")
  testthat::expect_identical(label(rlang::quo(..density..)), "density")
  testthat::expect_identical(
    label(rlang::quo(..count.. / sum(..count..))),
    "count/sum(count)"
  )
  testthat::expect_identical(
    label(rlang::quo(stage(hwy, after_stat = density))),
    "density"
  )
  testthat::expect_identical(label(rlang::quo(stage(hwy))), "hwy")
  testthat::expect_identical(label(rlang::quo(.data$hwy)), "hwy")
  testthat::expect_identical(label(rlang::quo(.data[["hwy"]])), "hwy")
  testthat::expect_identical(label(rlang::quo(log(.data$hwy))), "log(hwy)")
  column <- "hwy"
  testthat::expect_identical(label(rlang::quo(log(.data[[column]]))), "log(hwy)")
  testthat::expect_identical(label(rlang::quo(log(hwy))), "log(hwy)")
  testthat::expect_identical(label(rlang::quo(x[, 1])), "x[, 1]")
  testthat::expect_null(label(NULL))
})

test_that("a long mapping is named past where rlang::as_label() would stop", {
  testthat::skip_if_not_installed("ggplot2")

  week <- rlang::quo(rolling_mean(daily_new_cases_per_100k, window = 7, align = "right"))
  month <- rlang::quo(rolling_mean(daily_new_cases_per_100k, window = 28, align = "right"))

  testthat::expect_false(identical(maidr:::mapping_label(week), maidr:::mapping_label(month)))
  testthat::expect_false(identical(maidr:::mapping_key(week), maidr:::mapping_key(month)))
  testthat::expect_identical(
    maidr:::mapping_key(rlang::quo(after_stat(.data$density))),
    maidr:::mapping_key(rlang::quo(..density..))
  )
})

test_that("mapping_label() names what ggplot2 names the axis after", {
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(hwy)) +
    ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(density)),
      bins = 15
    )

  testthat::expect_identical(
    maidr:::mapping_label(p$layers[[1]]$mapping$y),
    ggplot2::ggplot_build(p)$plot$labels$y
  )
})

test_that("a layer with no axis title is named for its own mapping", {
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg) +
    ggplot2::geom_histogram(
      ggplot2::aes(hwy, ggplot2::after_stat(density)),
      bins = 15
    )

  testthat::expect_identical(maidr:::layer_axis_label(p, 1, "y", ""), "density")
  testthat::expect_identical(maidr:::layer_axis_label(p, 1, "y", c("a", "b")), "density")
  testthat::expect_identical(maidr:::layer_axis_label(p, 1, "y", 5), "density")
  testthat::expect_identical(
    maidr:::layer_axis_label(p, 1, "y", "Density"),
    "Density"
  )
})

test_that("decoration does not make a one-layer chart a several-layer one", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  histogram <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(hwy)) +
    ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(density)),
      bins = 15
    ) +
    ggplot2::annotate("segment", x = 30, xend = 35, y = 0.05, yend = 0.07) +
    density_labs()
  testthat::expect_identical(y_labels(histogram), "Density")

  annotated <- ggplot2::ggplot(sales()) +
    ggplot2::geom_col(ggplot2::aes(month, sales)) +
    ggplot2::annotate("text", x = 3, y = 16, label = "peak") +
    ggplot2::labs(x = "Month", y = "Units sold")
  testthat::expect_identical(
    layer_axis_labels(annotated)[[1]],
    c(x = "Month", y = "Units sold")
  )

  labelled <- ggplot2::ggplot(sales()) +
    ggplot2::geom_col(ggplot2::aes(month, sales)) +
    ggplot2::geom_text(ggplot2::aes(month, sales + 0.5, label = sales)) +
    ggplot2::labs(x = "Month", y = "Units sold")
  testthat::expect_identical(
    layer_axis_labels(labelled)[[1]],
    c(x = "Month", y = "Units sold")
  )

  # Layers that do plot different things keep their names beside it
  two <- ggplot2::ggplot(sales(), ggplot2::aes(month)) +
    ggplot2::geom_col(ggplot2::aes(y = sales)) +
    ggplot2::geom_line(ggplot2::aes(y = target, group = 1)) +
    ggplot2::annotate("text", x = 3, y = 16, label = "peak")
  testthat::expect_identical(y_labels(two), c("sales", "target"))
})

test_that("a function curve over a density histogram shares its title", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(hwy)) +
    ggplot2::geom_histogram(
      ggplot2::aes(y = ggplot2::after_stat(density)),
      bins = 15
    ) +
    ggplot2::stat_function(
      fun = stats::dnorm,
      args = list(mean = mean(ggplot2::mpg$hwy), sd = stats::sd(ggplot2::mpg$hwy))
    ) +
    density_labs()

  testthat::expect_identical(y_labels(p), c("Density", "Density"))
})

test_that("a layer mapping y itself beside one inheriting another y is named for it", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(displ, cty)) +
    ggplot2::geom_point() +
    ggplot2::geom_smooth(
      ggplot2::aes(y = hwy),
      method = "lm", formula = y ~ x, se = FALSE
    ) +
    ggplot2::labs(y = "City miles per gallon")

  testthat::expect_identical(y_labels(p), c("City miles per gallon", "hwy"))
})

test_that("line layers read as one are named by the axis title when they differ", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  p <- ggplot2::ggplot(sales(), ggplot2::aes(month, group = 1)) +
    ggplot2::geom_line(ggplot2::aes(y = sales)) +
    ggplot2::geom_line(ggplot2::aes(y = target), linetype = 2)

  # Both series are in the one layer, so neither name describes it
  testthat::expect_identical(y_labels(p + ggplot2::labs(y = "Units")), "Units")
  testthat::expect_identical(y_labels(p), "sales")
})

test_that("a title from a plot mapping no layer plots does not name the layer", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  # ggplot2 before 4.0 titled this axis "sales", after the unused plot mapping
  p <- ggplot2::ggplot(sales(), ggplot2::aes(month, sales)) +
    ggplot2::geom_col(ggplot2::aes(y = target))

  testthat::expect_identical(maidr:::layer_axis_label(p, 1, "y", "sales"), "target")
  testthat::expect_identical(maidr:::layer_axis_label(p, 1, "y", "Target"), "Target")
})

test_that("facet and patchwork panels read as one entry are named by the axis title", {
  testthat::skip_if_not_installed("ggplot2")

  two_lines <- function(data) {
    ggplot2::ggplot(data, ggplot2::aes(month, group = 1)) +
      ggplot2::geom_line(ggplot2::aes(y = sales)) +
      ggplot2::geom_line(ggplot2::aes(y = target), linetype = 2) +
      ggplot2::labs(y = "Units")
  }
  panel_y_labels <- function(plot) {
    data <- maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
    unlist(lapply(data$subplots, function(row) {
      lapply(row, function(cell) {
        vapply(cell$layers, function(layer) layer$axes$y$label, character(1))
      })
    }))
  }

  faceted <- rbind(
    transform(sales(), region = "North"),
    transform(sales(), region = "South")
  )
  testthat::expect_identical(
    panel_y_labels(two_lines(faceted) + ggplot2::facet_wrap(~region)),
    c("Units", "Units")
  )

  testthat::skip_if_not_installed("patchwork")
  bars <- ggplot2::ggplot(sales()) +
    ggplot2::geom_col(ggplot2::aes(month, sales)) +
    ggplot2::labs(y = "Units sold")
  testthat::expect_identical(
    panel_y_labels(two_lines(sales()) + bars),
    c("Units", "Units sold")
  )
})

test_that("a point layer beside one plotting something else is named for its own", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  col_point <- ggplot2::ggplot(sales(), ggplot2::aes(month)) +
    ggplot2::geom_col(ggplot2::aes(y = sales)) +
    ggplot2::geom_point(ggplot2::aes(y = target))
  testthat::expect_identical(y_labels(col_point), c("sales", "target"))
  testthat::expect_identical(
    y_labels(col_point + ggplot2::labs(y = "Units")),
    c("sales", "target")
  )

  two_points <- ggplot2::ggplot(mtcars, ggplot2::aes(disp)) +
    ggplot2::geom_point(ggplot2::aes(y = hp)) +
    ggplot2::geom_point(ggplot2::aes(y = qsec))
  testthat::expect_identical(y_labels(two_points), c("hp", "qsec"))

  ranges <- transform(sales(), lo = sales - 1, hi = sales + 1)
  pointrange <- ggplot2::ggplot(ranges, ggplot2::aes(month)) +
    ggplot2::geom_col(ggplot2::aes(y = target)) +
    ggplot2::geom_pointrange(ggplot2::aes(y = sales, ymin = lo, ymax = hi))
  testthat::expect_identical(y_labels(pointrange), c("target", "sales"))
})

test_that("a point layer that agrees with the others keeps the labs() title", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  alone <- ggplot2::ggplot(mtcars) +
    ggplot2::geom_point(ggplot2::aes(wt, mpg)) +
    ggplot2::annotate("text", x = 4, y = 30, label = "heavy") +
    ggplot2::labs(x = "Weight", y = "Miles per gallon")
  testthat::expect_identical(
    layer_axis_labels(alone)[[1]],
    c(x = "Weight", y = "Miles per gallon")
  )

  with_line <- ggplot2::ggplot(sales()) +
    ggplot2::geom_line(ggplot2::aes(month, sales, group = 1)) +
    ggplot2::geom_point(ggplot2::aes(month, sales)) +
    ggplot2::labs(y = "Units sold")
  testthat::expect_identical(y_labels(with_line), c("Units sold", "Units sold"))
})

test_that("a constant in aes() names nothing, on the layer or beside it", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  strip <- ggplot2::ggplot(mtcars, ggplot2::aes(mpg)) +
    ggplot2::geom_histogram(bins = 10) +
    ggplot2::geom_point(ggplot2::aes(y = 0), shape = 3) +
    ggplot2::labs(y = "Cars")
  testthat::expect_identical(y_labels(strip), c("Cars", "Cars"))

  # The stem's y = 0 is where it starts, not something else plotted on y
  lollipop <- ggplot2::ggplot(sales()) +
    ggplot2::geom_segment(ggplot2::aes(x = month, xend = month, y = 0, yend = sales)) +
    ggplot2::geom_point(ggplot2::aes(x = month, y = sales)) +
    ggplot2::labs(y = "Units sold")
  testthat::expect_identical(utils::tail(y_labels(lollipop), 1), "Units sold")

  # A title the author removed stays removed
  blank <- ggplot2::ggplot(ggplot2::mpg) +
    ggplot2::geom_jitter(ggplot2::aes(x = "", y = hwy), width = 0.1) +
    ggplot2::labs(x = NULL, y = "Highway mpg")
  testthat::expect_false(identical(layer_axis_labels(blank)[[1]][["x"]], '""'))

  for (constant in list(0, "", rlang::quo(-0.005), rlang::quo(factor(1)))) {
    testthat::expect_null(maidr:::mapping_expr(constant))
  }
})

test_that("an arrow drawn from a data frame does not cost a scatter its titles", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  arrow_data <- data.frame(x0 = 4.5, y0 = 30, x1 = 5.2)
  p <- ggplot2::ggplot(mtcars) +
    ggplot2::geom_point(ggplot2::aes(wt, mpg)) +
    ggplot2::geom_segment(
      data = arrow_data,
      ggplot2::aes(x = x0, y = y0, xend = x1, yend = y0),
      arrow = grid::arrow()
    ) +
    ggplot2::labs(x = "Weight", y = "Miles per gallon")

  testthat::expect_identical(
    layer_axis_labels(p)[[1]],
    c(x = "Weight", y = "Miles per gallon")
  )
})

test_that("a facet panel holding points beside a different layer is named by the title", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  faceted <- rbind(
    transform(sales(), region = "North"),
    transform(sales(), region = "South")
  )
  p <- ggplot2::ggplot(faceted, ggplot2::aes(month)) +
    ggplot2::geom_col(ggplot2::aes(y = sales)) +
    ggplot2::geom_point(ggplot2::aes(y = target)) +
    ggplot2::facet_wrap(~region) +
    ggplot2::labs(y = "Units")

  data <- maidr:::Ggplot2PlotOrchestrator$new(p)$generate_maidr_data()
  labels <- unlist(lapply(data$subplots[[1]], function(cell) {
    vapply(cell$layers, function(layer) layer$axes$y$label, character(1))
  }))
  testthat::expect_identical(labels, c("Units", "Units"))
})

test_that("a variable dodged or nudged by hand is still that variable", {
  skip_extended_windows_cran_render()
  testthat::skip_if_not_installed("ggplot2")

  raincloud <- ggplot2::ggplot(ggplot2::mpg, ggplot2::aes(class, hwy)) +
    ggplot2::geom_boxplot(width = 0.2) +
    ggplot2::geom_point(ggplot2::aes(x = as.numeric(factor(class)) - 0.3)) +
    ggplot2::labs(x = "Class", y = "Highway mpg")
  testthat::expect_identical(
    unname(vapply(layer_axis_labels(raincloud), function(a) a[["x"]], "")),
    c("Class", "Class")
  )

  forest <- data.frame(
    term = factor(c("age", "bmi", "smoker")),
    est = c(1.1, 0.9, 2), lo = c(0.9, 0.7, 1.5), hi = c(1.3, 1.1, 2.6),
    est2 = c(1.2, 0.8, 1.8), lo2 = c(1, 0.6, 1.3), hi2 = c(1.4, 1, 2.3)
  )
  two_models <- ggplot2::ggplot(forest) +
    ggplot2::geom_pointrange(ggplot2::aes(
      x = est, y = as.numeric(term) + 0.1, xmin = lo, xmax = hi
    )) +
    ggplot2::geom_pointrange(ggplot2::aes(
      x = est2, y = as.numeric(term) - 0.1, xmin = lo2, xmax = hi2
    )) +
    ggplot2::labs(x = "Odds ratio", y = "Term")
  testthat::expect_identical(y_labels(two_models), c("Term", "Term"))

  # An offset of a measurement is a different value, not a dodge
  testthat::expect_false(identical(
    maidr:::mapping_key(rlang::quo(sales + 1)),
    maidr:::mapping_key(rlang::quo(sales))
  ))

  # Two different computations of one column are still told apart
  week <- rlang::quo(stats::filter(cases, rep(1 / 7, 7)))
  month <- rlang::quo(stats::filter(cases, rep(1 / 28, 28)))
  testthat::expect_false(identical(maidr:::mapping_key(week), maidr:::mapping_key(month)))
})
