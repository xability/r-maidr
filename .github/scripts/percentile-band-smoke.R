#!/usr/bin/env Rscript
# Render the percentile band example for the keyboard check, as an offline
# document, beside what ggplot2 built for it.
#
# The example is `inst/examples/ggplot2/percentile_band.R`, run as a user
# runs it: its own `library()` calls, its own seed, its own plot. Its last
# line, `show(p)`, is caught here and the plot is written with
# `save_html(use_cdn = FALSE)` instead, so the page carries the bundled
# maidr.js and nothing from a CDN.
#
# Beside the page goes `percentile-band.json`: the median and the bounds of
# each interval at every x, read from `layer_data()` -- what ggdist computed
# and drew, not what maidr sent. The browser check compares what the page
# says with it.
#
#     Rscript .github/scripts/percentile-band-smoke.R <out-dir>

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1) {
  stop("usage: percentile-band-smoke.R <out-dir>", call. = FALSE)
}
out <- args[1]
dir.create(out, showWarnings = FALSE, recursive = TRUE)

example <- file.path("inst", "examples", "ggplot2", "percentile_band.R")
if (!file.exists(example)) {
  example <- system.file("examples", "ggplot2", "percentile_band.R", package = "maidr")
}
if (!nzchar(example) || !file.exists(example)) {
  stop("the percentile band example was not found", call. = FALSE)
}

options(maidr.auto_show = FALSE)

# The example ends in `show(p)`. A `show` in the environment it runs in is
# found before the attached maidr's, so it hands the plot back here.
shown <- NULL
env <- new.env(parent = globalenv())
env$show <- function(plot, ...) {
  shown <<- plot
  invisible(plot)
}
suppressPackageStartupMessages(sys.source(example, envir = env))
if (is.null(shown)) {
  stop("the example showed no plot", call. = FALSE)
}

maidr::save_html(shown, file.path(out, "percentile-band.html"), use_cdn = FALSE)

drawn <- ggplot2::layer_data(shown, 1)
needed <- c("x", "y", "ymin", "ymax", ".width")
missing <- setdiff(needed, names(drawn))
if (length(missing) > 0) {
  stop(
    "the lineribbon layer has no ", paste(missing, collapse = ", "),
    call. = FALSE
  )
}

points <- lapply(split(drawn, drawn$x), function(at) {
  at <- at[order(at$.width), , drop = FALSE]
  list(
    x = at$x[[1]],
    median = at$y[[1]],
    bands = lapply(seq_len(nrow(at)), function(i) {
      list(width = at$.width[[i]], lower = at$ymin[[i]], upper = at$ymax[[i]])
    })
  )
})
points <- unname(points[order(as.numeric(names(points)))])

# `get_labs()` is ggplot2 4.0's; an older ggplot2 keeps them in `$labels`.
labels <- tryCatch(ggplot2::get_labs(shown), error = function(e) shown$labels)

jsonlite::write_json(
  list(
    title = labels$title,
    x_label = labels$x,
    y_label = labels$y,
    points = points
  ),
  file.path(out, "percentile-band.json"),
  auto_unbox = TRUE,
  digits = NA,
  pretty = TRUE
)

cat("wrote", length(points), "x positions to", out, "\n")
