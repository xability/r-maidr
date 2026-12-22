# R's formula methods read `subset` and, in some, `cex`, `col` and the rest
# within `data`. A variable of the caller's with a column's name must not
# stand in for the column, in the chart drawn or in what is read of it.

cars_with_columns <- data.frame(
  x = 1:8, y = c(2, 7, 4, 1, 3, 9, 5, 6), size = (1:8) / 2,
  g = rep(c("a", "b"), 4), f = factor(rep(c("u", "v"), each = 4))
)

# Each call is evaluated where `x`, `size` and `g` also name something else.
shadowed_env <- function(functions = list()) {
  env <- list2env(functions, parent = globalenv())
  env$d <- cars_with_columns
  env$x <- c(9, 9, 9, 9, 0, 0, 0, 0)
  env$size <- 1
  env$g <- letters[1:8]
  env
}

drawn_svg <- function(call, functions) {
  file <- withr::local_tempfile(fileext = ".svg")
  grDevices::svg(file)
  device_id <- grDevices::dev.cur()
  tryCatch(
    eval(call, shadowed_env(functions)),
    finally = {
      clear_base_r_device(device_id)
      grDevices::dev.off()
    }
  )
  readLines(file, warn = FALSE)
}

formula_calls <- alist(
  plot = plot(y ~ x, data = d, subset = x > 4, cex = size),
  plot_unnamed_data = plot(y ~ x, d, subset = x > 4),
  plot_column_only = plot(y ~ x, data = d, cex = size),
  plot_column_unnamed_data = plot(y ~ x, d, cex = size, main = g[1]),
  boxplot = boxplot(y ~ g, data = d, subset = x > 4),
  stripchart = stripchart(y ~ g, data = d, subset = x > 4),
  pairs = pairs(~ x + y, data = d, subset = x > 4),
  sunflowerplot = sunflowerplot(y ~ x, data = d, subset = x > 4),
  barplot = barplot(y ~ x, data = d, subset = x > 4),
  mosaicplot = mosaicplot(~ g + f, data = d, subset = x > 3),
  spineplot = spineplot(f ~ y, data = d, subset = x > 2),
  cdplot = cdplot(f ~ y, data = d, subset = x > 2),
  points = {
    plot(1:8, 1:8)
    points(y ~ x, data = d, subset = x > 4, cex = size)
  },
  lines = {
    plot(1:8, 1:8)
    lines(y ~ x, data = d, subset = x > 4)
  },
  text = {
    plot(1:8, 1:8)
    text(y ~ x, data = d, subset = x > 4, labels = g)
  }
)
plotting <- grep("_", names(formula_calls), invert = TRUE, value = TRUE)
r_functions <- lapply(stats::setNames(plotting, plotting), function(name) {
  if (name == "plot") base::plot else getExportedValue("graphics", name)
})
maidr_functions <- lapply(
  stats::setNames(plotting, plotting),
  function(name) getExportedValue("maidr", name)
)

test_that("a formula call draws what R draws beside a variable named as a column", {
  skip_if_not(capabilities("cairo"))
  for (name in names(formula_calls)) {
    call <- formula_calls[[name]]
    expect_identical(
      drawn_svg(call, maidr_functions), drawn_svg(call, r_functions),
      info = name
    )
  }
})

test_that("a formula call draws what R draws with maidr off", {
  skip_if_not(capabilities("cairo"))
  suppressMessages(maidr_off())
  withr::defer(suppressMessages(maidr_on()))
  for (name in names(formula_calls)) {
    call <- formula_calls[[name]]
    expect_identical(
      drawn_svg(call, maidr_functions), drawn_svg(call, r_functions),
      info = name
    )
  }
})

test_that("the rows and sizes read are those of the data, not the variable", {
  for (name in c("plot", "points")) {
    layers <- base_r_layers(function() {
      eval(formula_calls[[name]], shadowed_env(maidr_functions))
    })
    data <- layers[[length(layers)]]$data
    expect_equal(vapply(data, `[[`, 0, "x"), 5:8, info = name)
    expect_equal(vapply(data, `[[`, 0, "z"), (5:8) / 2, info = name)
  }
})

test_that("a column named without a subset is read from the data", {
  for (name in c("plot_column_only", "plot_column_unnamed_data")) {
    data <- base_r_layers(function() {
      eval(formula_calls[[name]], shadowed_env(maidr_functions))
    })[[1]]$data
    expect_equal(vapply(data, `[[`, 0, "z"), (1:8) / 2, info = name)
  }
})

test_that("an argument named like the start of a formal is passed on", {
  expect_false(maidr:::reads_within_data("plot", base::plot, 1:3, fun = max, o = 1))
})
