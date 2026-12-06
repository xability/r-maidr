# A stacked area under a y scale that does not add is drawn with its top
# away from its total.
#
# ggplot2 stacks bands after the y scale transforms them. Under
# `scale_y_log10()`, bands of 10 and 100 stack as 1 + 2 = 3, so the top of
# the stack is drawn at the tick for 1000. MAIDR's area trace announces the
# sum of the bands, 110, as the total, which is the data's total but not
# where the top is drawn. The processor keeps the sum and warns the author.
# A scale that adds, such as `scale_y_reverse()`, does not warn.

stacked <- data.frame(
  x = rep(1:3, 2),
  y = c(10, 100, 1000, 2, 5, 20),
  g = rep(c("a", "b"), each = 3)
)

maidr_data <- function(plot) {
  maidr:::Ggplot2PlotOrchestrator$new(plot)$generate_maidr_data()
}

# The `maidr_nonadditive_stack` warnings a plot raises; any other, such as
# ggplot2's own about a zero baseline under log10, is set aside.
stack_warnings <- function(plot) {
  found <- character(0)
  withCallingHandlers(
    maidr_data(plot),
    warning = function(w) {
      if (inherits(w, "maidr_nonadditive_stack")) {
        found <<- c(found, conditionMessage(w))
      }
      invokeRestart("muffleWarning")
    }
  )
  found
}

stack_plot <- function(...) {
  ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
    ggplot2::geom_area() +
    list(...)
}

test_that("a stacked area under log10 warns that its top is not its total", {
  testthat::skip_if_not_installed("ggplot2")

  found <- stack_warnings(stack_plot(ggplot2::scale_y_log10()))
  testthat::expect_length(found, 1L)
  testthat::expect_match(found, "does not add (log-10)", fixed = TRUE)
})

test_that("a stacked area under sqrt warns", {
  testthat::skip_if_not_installed("ggplot2")

  found <- stack_warnings(stack_plot(ggplot2::scale_y_sqrt()))
  testthat::expect_length(found, 1L)
  testthat::expect_match(found, "does not add (sqrt)", fixed = TRUE)
})

test_that("the warning is classed and names coord_transform()", {
  testthat::skip_if_not_installed("ggplot2")

  testthat::expect_warning(
    maidr_data(stack_plot(ggplot2::scale_y_log10())),
    class = "maidr_nonadditive_stack"
  )
})

test_that("the warning names coord_transform()", {
  testthat::skip_if_not_installed("ggplot2")

  found <- stack_warnings(stack_plot(ggplot2::scale_y_log10()))
  testthat::expect_match(found, "coord_transform(y = ...)", fixed = TRUE)
})

test_that("the announced total stays the sum of the bands", {
  testthat::skip_if_not_installed("ggplot2")

  schema <- suppressWarnings(maidr_data(stack_plot(ggplot2::scale_y_log10())))
  layer <- schema$subplots[[1]][[1]]$layers[[1]]
  testthat::expect_identical(layer$type, "stacked_area")
  # MAIDR sums each x's bands; at x = 1 the bands are 10 and 2.
  first <- vapply(layer$data, function(series) as.numeric(series[[1]]$y), numeric(1))
  testthat::expect_equal(sum(first), 12, tolerance = 1e-9)
})

test_that("a stacked area under scales that add does not warn", {
  testthat::skip_if_not_installed("ggplot2")

  testthat::expect_length(stack_warnings(stack_plot()), 0L)
  testthat::expect_length(stack_warnings(stack_plot(ggplot2::scale_y_reverse())), 0L)
  testthat::expect_length(
    stack_warnings(stack_plot(ggplot2::scale_y_continuous(transform = "identity"))),
    0L
  )
})

test_that("a stack drawn with coord_transform() does not warn", {
  testthat::skip_if_not_installed("ggplot2")

  testthat::expect_length(
    stack_warnings(stack_plot(ggplot2::coord_transform(y = "log10"))),
    0L
  )
})

test_that("a single area and a filled area under log10 do not warn", {
  testthat::skip_if_not_installed("ggplot2")

  single <- data.frame(x = 1:4, y = c(1, 10, 100, 1000))
  testthat::expect_length(stack_warnings(
    ggplot2::ggplot(single, ggplot2::aes(x, y)) +
      ggplot2::geom_area() +
      ggplot2::scale_y_log10()
  ), 0L)

  # A filled stack is read as shares, not as a total.
  testthat::expect_length(stack_warnings(
    ggplot2::ggplot(stacked, ggplot2::aes(x, y, fill = g)) +
      ggplot2::geom_area(position = "fill") +
      ggplot2::scale_y_log10()
  ), 0L)
})

test_that("transformation_adds() judges a transformation by what it does", {
  testthat::skip_if_not_installed("scales")

  adds <- maidr:::transformation_adds
  testthat::expect_true(adds(NULL))
  testthat::expect_true(adds(scales::transform_identity()))
  testthat::expect_true(adds(scales::transform_reverse()))
  testthat::expect_false(adds(scales::transform_log10()))
  testthat::expect_false(adds(scales::transform_sqrt()))
  testthat::expect_false(adds(
    scales::new_transform("cube", function(x) x^3, function(x) sign(x) * abs(x)^(1 / 3))
  ))
  testthat::expect_true(adds(scales::new_transform("double", function(x) 2 * x, function(x) x / 2)))
})
