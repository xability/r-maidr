# Make an interactive chart htmlwidget accessible

Attaches MAIDR to an interactive chart drawn by another R package, so a
screen reader user can explore it with the keyboard, hear it as
sonification, and read it as text and braille. MAIDR reads the chart in
the browser or, for visNetwork and wordcloud2, uses the data supplied to
the canvas widget in R. For scatter plots, the widget also carries the
original measurements and category names when available.

## Usage

``` r
maidr_htmlwidget(
  widget,
  use_cdn = FALSE,
  percentile_bands = NULL,
  hover_mode = NULL,
  z = NULL,
  group = NULL,
  z_label = NULL,
  group_label = NULL
)
```

## Arguments

- widget:

  An htmlwidget created by plotly, highcharter, echarts4r, visNetwork or
  wordcloud2.

- use_cdn:

  Logical. Where the MAIDR scripts are loaded from:

  - `FALSE` (default): the copy bundled with this package, which works
    offline and makes no network request.

  - `TRUE`: the jsDelivr CDN, which loads the latest published MAIDR
    unless `maidr.cdn_version` pins one; see
    [`?"maidr-options"`](https://r.maidr.ai/reference/maidr-options.md).

  Scatter groups and distance are read by maidr.js 5.2.0 and later. With
  `use_cdn = TRUE` and a `maidr.cdn_version` pinned below 5.2.0 the
  scatter is read as it was before, with no groups to compare and no
  distance; a warning says so only when `z`, `group` or one of their
  labels was supplied.

- percentile_bands:

  echarts4r only. The fan charts the chart draws, each read as one
  percentile band layer; see "Fan charts in echarts4r" below. A list of
  fans, or a single fan, each a list with:

  - `median`: the name of the median's line series.

  - `bands`: a data frame with columns `series`, `lower` and `upper`, or
    a list of lists with those elements, one per band: the name of the
    band's filled series and the quantiles of its lower and upper edges,
    as fractions.

  - `title`, `name` (optional): the layer's title and name, in place of
    the ones read from the chart.

  `NULL` (default) declares none.

- hover_mode:

  highcharter and echarts4r only. How the pointer moves the reader
  through the chart: `"pointermove"`, `"click"` or `"off"`, as in
  [`show()`](https://r.maidr.ai/reference/show.md), written into the
  chart MAIDR reads once it has been drawn. `NULL` (default) takes
  `getOption("maidr.hover_mode")`, and when that is unset writes
  nothing, so maidr.js uses the reader's own setting. A plotly chart is
  read by the MAIDR core itself, which takes no hover mode from R: an
  explicit `hover_mode` is refused for one, and the option is not
  applied to it. The two canvas widgets have no individual marks for
  pointer navigation and also refuse an explicit `hover_mode`.

- z:

  Optional numeric scatter measurement. A character vector or a factor
  supplies categories. Can also name one column with `~column`.

- group:

  Optional category vector or `~column` for scatter points.

- z_label, group_label:

  Optional names to announce for the measurement and category, such as
  `"Horsepower"` and `"Cylinders"`.

## Value

The widget, with MAIDR attached. Print it, return it from a Shiny render
function, or save it as you would the original.

## Details

Supported widgets:

- **plotly**:
  [`plotly::plot_ly()`](https://rdrr.io/pkg/plotly/man/plot_ly.html) and
  [`plotly::ggplotly()`](https://rdrr.io/pkg/plotly/man/ggplotly.html).
  The scatter reader handles numeric marker plots. Other Plotly charts
  use MAIDR's automatic detection.

- **highcharter**:
  [`highcharter::highchart()`](https://jkunst.com/highcharter/reference/highchart.html),
  [`highcharter::hchart()`](https://jkunst.com/highcharter/reference/hchart.html)
  and the stock, map and gantt variants.

- **echarts4r**:
  [`echarts4r::e_charts()`](https://echarts4r.john-coene.com/reference/init.html).
  The chart is switched to ECharts' SVG renderer, since MAIDR highlights
  the mark being read by finding it among the drawn SVG elements, and
  the default canvas renderer draws none.

- **visNetwork**: networks supplied as nodes and edges. Follow links in
  either direction for undirected links, or along the arrows for
  directed links. Edge labels, weights and node attributes are read with
  the nodes. DOT and Gephi imports are unsupported.

- **wordcloud2**: terms with their original positive weights, including
  terms too large to fit on the canvas. Both canvas widgets support
  keyboard exploration without individual mark highlighting.

Which chart types each library supports is decided by its MAIDR adapter;
see <https://maidr.ai/> for the lists. A chart the adapter cannot read
is left as it was drawn, with a warning in the browser console.

The widget keeps working everywhere an htmlwidget does: the RStudio
viewer,
[`htmlwidgets::saveWidget()`](https://rdrr.io/pkg/htmlwidgets/man/saveWidget.html),
R Markdown and Quarto documents, and Shiny
([`plotly::renderPlotly()`](https://rdrr.io/pkg/plotly/man/plotly-shiny.html),
[`highcharter::renderHighchart()`](https://jkunst.com/highcharter/reference/renderHighchart.html),
[`echarts4r::renderEcharts4r()`](https://echarts4r.john-coene.com/reference/echarts4r-shiny.html),
[`visNetwork::renderVisNetwork()`](https://rdrr.io/pkg/visNetwork/man/visNetwork-shiny.html),
[`wordcloud2::renderWordcloud2()`](https://rdrr.io/pkg/wordcloud2/man/wordcloud2-shiny.html)),
where the chart is read again each time the server re-renders it.

Applying it twice returns the widget unchanged.

## Scatter plots

Scatter mappings apply to Plotly, highcharter and echarts4r. visNetwork
and wordcloud2 reject these arguments.

Larger measurements sound farther away. Each category has an instrument.
Start with all points, then use Page Up and Page Down to compare groups.
Press Enter to explore points at the same position one at a time.

A numeric Plotly marker plot can use the original columns mapped to
colour, size or opacity. A Highcharts bubble carries its own
measurement, and an echarts4r scatter can use the size column before
scaling. Named scatter series on the same axes supply groups. If only a
varying marker size or opacity is available, it supplies a relative
distance cue.

Use a column reference such as `z = ~hp` to preserve the units of a
measurement, including when a widget groups or sorts observations.
Column references require the widget to retain those columns. A single
series also accepts vectors in the series' own order. For echarts4r,
[`e_charts()`](https://echarts4r.john-coene.com/reference/init.html)
sorts by x unless `reorder = FALSE`. For a single
[`plot_ly()`](https://rdrr.io/pkg/plotly/man/plot_ly.html) mapping use
the original rows before the split into traces. Leave in rows with
missing coordinates.

The enriched Plotly reading applies to numeric Cartesian marker plots.
Mixed Plotly figures, such as points with a fitted line, keep their
usual reading. Scatter groups and distance require maidr.js 5.2.0 or
later.

## Fan charts in echarts4r

ECharts has no series for a band: a fan chart is drawn as a median
[`e_line()`](https://echarts4r.john-coene.com/reference/e_line.html)
and, for each band, an invisible line holding its lower edge with an
[`e_area()`](https://echarts4r.john-coene.com/reference/e_area.html) of
its width stacked on it. Nothing in the chart says which quantiles those
edges are, so they are stated with `percentile_bands`, and MAIDR then
reads the median and its bands as one percentile band layer
(experimental): each position announced with its median and the edges of
every band, as ECharts computed them for drawing. Name the median's
series and each band's filled series by the `name` (or `id`) ECharts
knows it by – in echarts4r, the `name` given to
[`e_line()`](https://echarts4r.john-coene.com/reference/e_line.html) and
[`e_area()`](https://echarts4r.john-coene.com/reference/e_area.html), or
the column name when none was given. Each band's `lower` and `upper` are
fractions, `0.05` rather than `5`, every `lower` below 0.5 and every
`upper` above it, and the bands must nest. Draw the fan over a category
x axis, a character or factor column given to
[`e_charts()`](https://echarts4r.john-coene.com/reference/init.html):
over a numeric x axis ECharts stacks each series on the x values rather
than the y, so neither the picture nor the reading is a band. A width
series stacks on a negative lower edge only under
`stackStrategy = "all"`.

The option is read by maidr.js 4.15.0 and later, the version bundled
with this package. With `use_cdn = TRUE` and a `maidr.cdn_version`
pinned below 4.15.0, `percentile_bands` is checked and then ignored with
a warning, and the series read as they would be without it.

## Examples

``` r
if (requireNamespace("plotly", quietly = TRUE)) {
  w <- plotly::plot_ly(
    x = c("Mon", "Tue", "Wed"), y = c(20, 14, 23), type = "bar"
  )
  w <- maidr_htmlwidget(w)
}
if (FALSE) { # \dontrun{
# Pipe-friendly
plotly::plot_ly(mtcars, x = ~wt, y = ~mpg, type = "scatter", mode = "markers") |>
  maidr_htmlwidget(z = ~hp, group = ~cyl,
                   z_label = "Horsepower", group_label = "Cylinders")

library(echarts4r)
mtcars |>
  e_charts(wt) |>
  e_scatter(mpg, hp) |>
  maidr_htmlwidget(group = ~cyl, z_label = "Horsepower")

# A fan chart: a median and a 90% band drawn as a stacked area
fan <- data.frame(
  week = paste("Week", 1:8),
  median = c(10, 12, 13, 15, 16, 18, 19, 21),
  lower = c(8, 9, 9, 10, 10, 11, 11, 12)
)
fan$width <- 2 * (fan$median - fan$lower)
fan |>
  e_charts(week) |>
  e_line(median, name = "Median") |>
  e_line(lower, stack = "band", name = "lower", symbol = "none",
         lineStyle = list(opacity = 0)) |>
  e_area(width, stack = "band", name = "90% interval", symbol = "none") |>
  maidr_htmlwidget(
    percentile_bands = list(
      median = "Median",
      bands = data.frame(series = "90% interval", lower = 0.05, upper = 0.95)
    )
  )
} # }
```
