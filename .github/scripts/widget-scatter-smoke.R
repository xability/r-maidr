#!/usr/bin/env Rscript
# Rscript .github/scripts/widget-scatter-smoke.R <out-dir>
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L) stop("usage: widget-scatter-smoke.R <out-dir>")
out <- args[1]
dir.create(out, recursive = TRUE, showWarnings = FALSE)
suppressPackageStartupMessages(library(maidr))
options(maidr.auto_show = FALSE)

# The widgets split or reorder these rows. Three points coincide, including
# two on the same team, so joining by (x, y) or series order loses a depth.
d <- data.frame(
  x = c(2, 1, 1, 2, 1, 1),
  y = c(8, 4, 4, 9, 4, 7),
  g = c("Blue", "Red", "Blue", "Red", "Blue", "Red"),
  depth = c(19, 0, 83, 24, 42, 55)
)
jsonlite::write_json(d, file.path(out, "points.json"))

render <- function(name, widget) {
  # Supply only the labels. Both channels must come from the widget.
  widget <- maidr_htmlwidget(widget, z_label = "Depth", group_label = "Team")
  htmlwidgets::saveWidget(widget, file.path(out, paste0(name, ".html")), selfcontained = FALSE)
}

render("plotly", plotly::plot_ly(
  d, x = ~x, y = ~y, color = ~g, size = ~depth, type = "scatter", mode = "markers"
))
render("ggplotly", plotly::ggplotly(
  ggplot2::ggplot(d, ggplot2::aes(x, y, colour = g, size = depth)) + ggplot2::geom_point()
))
render("highcharter", highcharter::hchart(
  d, "bubble", highcharter::hcaes(x = x, y = y, z = depth, group = g)
))
render("echarts4r", echarts4r::e_scatter(
  echarts4r::e_charts(dplyr::group_by(d, g), x), y, depth
))
