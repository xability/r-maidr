library(testthat)
library(maidr)

# CRAN's Windows R-devel runner archived 0.6.0: the tests took 511 s
# of a 15 minute check. Run a deterministic, measured selection there.
# Other platforms retain their existing CRAN set and NOT_CRAN=true
# keeps every test in Windows CI and in developer checks.
if (.Platform$OS.type == "windows" && !identical(Sys.getenv("NOT_CRAN"), "true")) {
  # Quick unit tests plus representative installed-package smoke tests for
  # Base R and ggplot2, HTML/widget and Shiny output, and Braille settings.
  # The integration permutations still run in full CI.
  windows_cran_test_files <- c(
    "adapters", "base-r-abline-beside-abline", "base-r-assocplot",
    "base-r-audit-leftovers", "base-r-bar-orientation", "base-r-barplot-order",
    "base-r-boxplot-outliers", "base-r-bxp", "base-r-cdplot",
    "base-r-clip-to-plot-region", "base-r-contour-fallback", "base-r-curve-beside-curve",
    "base-r-device-helper", "base-r-dotchart", "base-r-empty-plot-type",
    "base-r-filled-contour", "base-r-formula-plot", "base-r-formula-snapshot",
    "base-r-heatmap-layer-processor", "base-r-heatmap-processor", "base-r-image-axis-labels",
    "base-r-image-reversed-limits", "base-r-interception-exports", "base-r-line-layer-processor",
    "base-r-main-title", "base-r-normalized-bar", "base-r-pie-layer-processor",
    "base-r-point-layer-processor", "base-r-points-beside-points", "base-r-polygon-over-curve",
    "base-r-random-replay", "base-r-recorded-arg-matching", "base-r-selector-utils",
    "base-r-smooth-layer-processor", "base-r-spike-plot-type", "base-r-spineplot",
    "base-r-stripchart", "date-time-values-keep-time", "device-storage",
    "docs-key-table", "dotpad-config", "fallback-rendering",
    "fetch-maidr-bundle", "format-utils", "function-patching",
    "ggplot2-adapter-geom-ma", "ggplot2-area-fill-levels-layer", "ggplot2-area-layer-processor",
    "ggplot2-bar-layer-processor", "ggplot2-boxplot-labels", "ggplot2-candlestick-layer-processor",
    "ggplot2-colour-expression", "ggplot2-flipped-discrete-points", "ggplot2-heatmap-layer-processor",
    "ggplot2-point-colour-values", "ggplot2-point-layer-processor", "ggplot2-step-layer-processor",
    "grob-utils", "html-dependencies", "htmlwidget-bridge",
    "iframe-escaping", "knitr-figures", "knitr-support",
    "lattice-heat-reversed-limits", "layer-processor", "line-tick-names",
    "locale-config", "measuring-device", "minimal",
    "nse-call-env-snapshot", "original-function-lookup", "payload-kernels",
    "plot-grouping", "plot-system-registry", "plot-type-stability",
    "quantmod-attach-order", "registry", "roxygen-orphans",
    "shiny-render", "show-masks-methods-show", "startup-message",
    "state-tracking", "suggests-attach-order", "svg-export",
    "svg-kernels", "svg-markup", "svg-negative-rects",
    "svg-system-fonts", "system-init", "system-initialization",
    "unknown-processors", "vioplot-stats"
  )
  available <- list.files("testthat", pattern = "^test-.*\\.[rR]$")
  available <- sub("\\.[rR]$", "", sub("^test-", "", available))
  missing <- setdiff(windows_cran_test_files, available)
  if (length(missing)) {
    stop("Missing Windows CRAN test files: ", paste(missing, collapse = ", "))
  }
  filter <- paste0("^(", paste(windows_cran_test_files, collapse = "|"), ")$")
  test_check("maidr", filter = filter)
} else {
  test_check("maidr")
}
