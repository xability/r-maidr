library(testthat)
library(maidr)

# CRAN's Windows R-devel runner archived 0.6.0: the tests took 511 s
# of a 15 minute check. Run a deterministic, measured selection there.
# Other platforms retain their existing CRAN set and NOT_CRAN=true
# keeps every test in Windows CI and in developer checks.
if (.Platform$OS.type == "windows" && !identical(Sys.getenv("NOT_CRAN"), "true")) {
  # Also retain inexpensive tests, all core plot processors and representative
  # exports across plot systems, drawing, selectors, Braille configuration,
  # Shiny/widgets and inline R Markdown. Leave the broader permutations to CI.
  windows_cran_test_files <- c(
    "adapters", "base-r-abline-beside-abline", "base-r-annotation-text",
    "base-r-assocplot", "base-r-audit-leftovers", "base-r-bar-orientation",
    "base-r-barplot-order", "base-r-boxplot-outliers", "base-r-bxp",
    "base-r-cdplot", "base-r-clip-to-plot-region", "base-r-contour-fallback",
    "base-r-curve-beside-curve", "base-r-device-helper", "base-r-dotchart",
    "base-r-empty-plot-type", "base-r-filled-contour",
    "base-r-formula-declines", "base-r-formula-plot",
    "base-r-formula-snapshot", "base-r-heatmap-layer-processor",
    "base-r-heatmap-processor", "base-r-image-axis-labels",
    "base-r-image-reversed-limits", "base-r-interaction-plot",
    "base-r-interception-exports", "base-r-last-page",
    "base-r-line-layer-processor", "base-r-main-title",
    "base-r-normalized-bar", "base-r-orchestrator",
    "base-r-pie-layer-processor", "base-r-point-layer-processor",
    "base-r-points-beside-points", "base-r-polygon-over-curve",
    "base-r-random-replay", "base-r-recorded-arg-matching",
    "base-r-recorded-flags", "base-r-selector-utils",
    "base-r-smooth-layer-processor", "base-r-spike-plot-type",
    "base-r-spineplot", "base-r-stars", "base-r-step-layer-processor",
    "base-r-stripchart", "base-r-wordcloud", "chart-size", "complexheatmap",
    "complexheatmap-annotations", "complexheatmap-trees",
    "date-time-values-keep-time", "device-storage", "docs-key-table",
    "dotpad-config", "export-failure-fallback", "factories",
    "fallback-rendering", "fetch-maidr-bundle", "format-utils",
    "function-patching", "ggplot2-adapter-geom-ma", "ggplot2-annotations",
    "ggplot2-area-fill-levels-layer", "ggplot2-area-layer-processor",
    "ggplot2-bar-layer-processor", "ggplot2-boxplot-labels",
    "ggplot2-candlestick-layer-processor", "ggplot2-colour-expression",
    "ggplot2-flipped-discrete-points", "ggplot2-heatmap-layer-processor",
    "ggplot2-layer-axis-labels", "ggplot2-line-layer-processor",
    "ggplot2-orchestrator", "ggplot2-pie-layer-processor",
    "ggplot2-point-colour-values", "ggplot2-point-layer-processor",
    "ggplot2-smooth-layer-processor", "ggplot2-step-layer-processor",
    "ggplot2-violin-layer-processor", "grob-utils", "hover-mode",
    "html-dependencies", "htmlwidget-bridge", "iframe-escaping",
    "knitr-figures", "knitr-inline", "knitr-support",
    "lattice-heat-reversed-limits", "layer-processor", "layer-title-text",
    "line-tick-names", "locale-config", "measuring-device",
    "nse-call-env-snapshot", "original-function-lookup", "payload-kernels",
    "pheatmap", "pie-selectors", "plot-grouping", "plot-system-registry",
    "plot-type-stability", "pr48-regressions", "quantmod-attach-order",
    "registry", "roxygen-orphans", "save-html", "shiny-render", "show",
    "show-masks-methods-show", "startup-message", "state-tracking",
    "suggests-attach-order", "svg-export", "svg-kernels", "svg-markup",
    "svg-negative-rects", "svg-system-fonts", "svg-utils", "system-init",
    "system-initialization", "unknown-processors", "vioplot-stats",
    "webr-support", "widget"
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
