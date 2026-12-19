# Helper functions for tests
# These functions are available to all test files

# ============================================================================
# ggplot2 Test Plot Generators
# ============================================================================

#' Create a simple ggplot2 bar plot for testing
#' @return A ggplot object with bar chart
create_test_ggplot_bar <- function() {
  testthat::skip_if_not_installed("ggplot2")

  ggplot2::ggplot(
    data.frame(x = c("A", "B", "C"), y = c(10, 20, 30)),
    ggplot2::aes(x = x, y = y)
  ) +
    ggplot2::geom_bar(stat = "identity") +
    ggplot2::labs(title = "Test Bar Plot")
}

#' Create a simple ggplot2 point plot for testing
#' @return A ggplot object with scatter plot
create_test_ggplot_point <- function() {
  testthat::skip_if_not_installed("ggplot2")

  ggplot2::ggplot(
    mtcars[1:10, ],
    ggplot2::aes(x = wt, y = mpg)
  ) +
    ggplot2::geom_point() +
    ggplot2::labs(title = "Test Point Plot")
}

#' Create a simple ggplot2 line plot for testing
#' @return A ggplot object with line plot
create_test_ggplot_line <- function() {
  testthat::skip_if_not_installed("ggplot2")

  ggplot2::ggplot(
    data.frame(x = 1:10, y = rnorm(10)),
    ggplot2::aes(x = x, y = y)
  ) +
    ggplot2::geom_line() +
    ggplot2::labs(title = "Test Line Plot")
}

#' Create a ggplot2 histogram for testing
#' @return A ggplot object with histogram
create_test_ggplot_histogram <- function() {
  testthat::skip_if_not_installed("ggplot2")

  ggplot2::ggplot(
    data.frame(x = rnorm(100)),
    ggplot2::aes(x = x)
  ) +
    ggplot2::geom_histogram(bins = 10) +
    ggplot2::labs(title = "Test Histogram")
}

#' Create a ggplot2 boxplot for testing
#' @return A ggplot object with boxplot
create_test_ggplot_boxplot <- function() {
  testthat::skip_if_not_installed("ggplot2")

  # Use iris dataset with simple column mapping (no factor() call)
  # This matches the pattern used in examples
  ggplot2::ggplot(
    datasets::iris,
    ggplot2::aes(x = Petal.Length, y = Species)
  ) +
    ggplot2::geom_boxplot() +
    ggplot2::labs(title = "Test Boxplot")
}

#' Create a simple ggplot2 violin plot for testing
#' @return A ggplot2 violin plot object
create_test_ggplot_violin <- function() {
  testthat::skip_if_not_installed("ggplot2")

  ggplot2::ggplot(
    datasets::mtcars,
    ggplot2::aes(x = factor(cyl), y = mpg)
  ) +
    ggplot2::geom_violin() +
    ggplot2::labs(title = "Test Violin", x = "Cylinders", y = "MPG")
}

# ============================================================================
# Base R Test Plot Generators
# ============================================================================

#' Create a simple Base R barplot for testing
#' @return NULL (creates plot on current device)
create_test_base_r_barplot <- function() {
  barplot(
    c(10, 20, 30),
    names.arg = c("A", "B", "C"),
    main = "Test Bar Plot"
  )
}

#' Create a simple Base R histogram for testing
#' @return NULL (creates plot on current device)
create_test_base_r_histogram <- function() {
  hist(
    rnorm(100),
    main = "Test Histogram",
    xlab = "Value"
  )
}

#' Create a simple Base R line plot for testing
#' @return NULL (creates plot on current device)
create_test_base_r_line <- function() {
  plot(
    1:10,
    rnorm(10),
    type = "l",
    main = "Test Line Plot"
  )
}

#' Create a simple Base R scatter plot for testing
#' @return NULL (creates plot on current device)
create_test_base_r_point <- function() {
  plot(
    mtcars$wt[1:10],
    mtcars$mpg[1:10],
    main = "Test Scatter Plot"
  )
}

#' Create a simple Base R boxplot for testing
#' @return NULL (creates plot on current device)
create_test_base_r_boxplot <- function() {
  boxplot(
    mpg ~ cyl,
    data = mtcars,
    main = "Test Boxplot"
  )
}

# ============================================================================
# Cleanup Functions
# ============================================================================

#' Clear Base R plot state for testing
#'
#' This function clears the device storage and state tracking
#' to ensure tests start with a clean slate.
#'
#' @return NULL
clear_base_r_state <- function() {
  if (maidr:::is_patching_active()) {
    device_id <- dev.cur()
    if (maidr:::has_device_calls(device_id)) {
      maidr:::clear_device_storage(device_id)
    }
  }
}

#' Setup function to run before each test
#'
#' Ensures clean state before each test runs
#'
#' @return NULL
test_setup <- function() {
  clear_base_r_state()
}

#' Teardown function to run after each test
#'
#' Cleans up after each test
#'
#' @return NULL
test_teardown <- function() {
  clear_base_r_state()
}

# ============================================================================
# Custom Assertion Helpers
# ============================================================================

#' Expect MAIDR data structure is valid
#'
#' @param maidr_data The MAIDR data object to check
#' @return NULL (throws error if invalid)
expect_maidr_data_structure <- function(maidr_data) {
  testthat::expect_type(maidr_data, "list")
  testthat::expect_true("id" %in% names(maidr_data))
  testthat::expect_true("subplots" %in% names(maidr_data))
  testthat::expect_type(maidr_data$subplots, "list")
}

#' Expect layer has data
#'
#' @param layer The layer object to check
#' @return NULL (throws error if invalid)
expect_layer_has_data <- function(layer) {
  testthat::expect_true("data" %in% names(layer))
  testthat::expect_type(layer$data, "list")
  testthat::expect_true(length(layer$data) > 0)
}

#' Expect layer has selectors
#'
#' @param layer The layer object to check
#' @return NULL (throws error if invalid)
expect_layer_has_selectors <- function(layer) {
  testthat::expect_true("selectors" %in% names(layer))
  testthat::expect_type(layer$selectors, "character")
  testthat::expect_true(length(layer$selectors) > 0)
}

#' Expect HTML contains MAIDR elements
#'
#' @param html The HTML string to check
#' @return NULL (throws error if invalid)
expect_html_has_maidr <- function(html) {
  html_str <- as.character(html)
  testthat::expect_match(html_str, "<svg")
  testthat::expect_match(html_str, "maidr")
}

#' Expect widget is valid htmlwidget
#'
#' @param widget The widget object to check
#' @return NULL (throws error if invalid)
expect_valid_maidr_widget <- function(widget) {
  testthat::expect_s3_class(widget, "htmlwidget")
  testthat::expect_s3_class(widget, "maidr")
  testthat::expect_true("x" %in% names(widget))
}

# Drawing a base R chart on a throwaway device and reading its layers back.
#
# Shared because four test files had grown their own copy of it, and two of
# those copies cleared the device on the way *in* and not on the way out.
# That is a leak rather than an untidiness: the recorded calls outlive the
# device that made them, and R reuses device numbers, so the next file to
# draw **without opening a device of its own** gets a fresh device 2 still
# carrying the previous file's chart and reads it as its own.
#
# It is not hypothetical. `test-base-r-spike-plot-type.R` sorts immediately
# before `test-base-r-step-layer-processor.R`, which reads `dev.cur()`
# directly -- and the step file read the spike file's last control chart,
# failing three assertions in a file whose author had touched nothing
# (#241). Alphabetical order decides which pair collides, so the trap is
# armed by *adding a file*, and it springs somewhere else.
#
# The same reason `helper-render.R` exists: one copy of a thing several
# files depend on agreeing about.

#' Draw a base R chart on a throwaway device and return its layers
#'
#' @param draw A function that draws one base R chart
#' @return The layers of the first cell's schema
base_r_layers <- function(draw) {
  grDevices::pdf(NULL)
  device_id <- grDevices::dev.cur()
  on.exit(
    {
      clear_base_r_device(device_id)
      grDevices::dev.off()
    },
    add = TRUE
  )
  clear_base_r_device(device_id)

  draw()
  schema <- maidr:::BaseRPlotOrchestrator$new(device_id)$generate_maidr_data()
  schema$subplots[[1]][[1]]$layers
}

#' One trace type per layer a base R drawing produces
#'
#' @param draw A function that draws one base R chart
#' @return A character vector, empty when the chart is declined
base_r_layer_types <- function(draw) {
  vapply(base_r_layers(draw), function(layer) layer$type, character(1))
}

#' Drop a device's recorded calls, if it has any
#'
#' @param device_id The device number
#' @return NULL
clear_base_r_device <- function(device_id) {
  if (maidr:::has_device_calls(device_id)) {
    maidr:::clear_device_storage(device_id)
  }
  invisible(NULL)
}

#' Draw a base R chart that is recorded but has no processor
#'
#' Several tests need "a call `detect_layer_type()` falls through to
#' `unknown` for" as a subject: the recorded-but-unread path degrades to a
#' static image with a warning, and that is what they assert. Which call
#' plays the part keeps changing, because the point of this project is to
#' give those calls processors -- `dotchart` stood here until #242, then
#' `mosaicplot` until #242's remainder, then `assocplot` until #266 -- and
#' each move meant editing the same sentence in three files.
#'
#' `coplot()` is the current one: a conditioning plot, in HIGH like the
#' others and with no branch in `detect_layer_type()`. When it gains a
#' processor, change this function and the three call sites follow.
#'
#' @return NULL, invisibly. Called for the drawing.
draw_unread_base_r_chart <- function() {
  # Unqualified deliberately. maidr patches the name on the search path
  # rather than inside the `graphics` namespace, so `graphics::coplot()`
  # reaches the original and records nothing -- the chart then falls back for
  # the wrong reason and these tests would pass without testing anything.
  coplot(mpg ~ wt | factor(cyl), data = mtcars)
  invisible(NULL)
}

# ============================================================================
# CRAN
# ============================================================================

#' Skip the rest of a test file on CRAN
#'
#' CRAN asks that a package's whole check finish in about ten minutes. The
#' 0.5.0 submission's tests took 13 minutes of a 16-minute check on
#' r-devel-windows-x86_64, and the pretest archived it. The files that call
#' this at their top are the slowest in the suite, several seconds each:
#' regression suites that render charts end to end (patchwork compositions,
#' facets with missing levels, bar orientation, selector contracts) and the
#' experimental plot types. They run wherever NOT_CRAN is "true":
#' `devtools::test()`, `testthat::test_local()` and every CI job. On CRAN the
#' unit tests of each layer processor, the orchestrators, the adapters,
#' patchwork and the `save_html()`, `show()` and widget API still run.
#'
#' A file belongs here when it takes more than about 3.5 s with NOT_CRAN
#' unset and is none of those. The timings the list was drawn from are in
#' #340.
skip_slow_file_on_cran <- function() {
  testthat::skip_on_cran()
}

# Keep representative examples in expensive render suites on Windows CRAN;
# broader permutations still run on other CRAN platforms and in full CI.
skip_extended_windows_cran_render <- function() {
  if (.Platform$OS.type == "windows") {
    testthat::skip_on_cran()
  }
}
