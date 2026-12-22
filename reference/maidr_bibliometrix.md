# Explore bibliometrix charts with MAIDR

Open all the figures in a bibliometrix result together. Each figure has
a heading. Tab to a chart to explore it with the MAIDR keyboard
commands.

## Usage

``` r
maidr_bibliometrix(x, use_cdn = FALSE)
```

## Arguments

- x:

  An analysis from
  [`bibliometrix::biblioAnalysis()`](https://rdrr.io/pkg/bibliometrix/man/biblioAnalysis.html),
  a list of plots or results, or a single ggplot, igraph,
  bibliodendrogram or supported htmlwidget. A growth table from
  `KeywordGrowth()` or `sourceGrowth()` must have a numeric Year column
  first.

- use_cdn:

  Use the MAIDR script from the CDN as in
  [`maidr_htmlwidget()`](https://r.maidr.ai/reference/maidr_htmlwidget.md).
  Defaults to the bundled script.

## Value

A browsable HTML object. Print it to view the charts or save the page
and its dependencies with
[`htmltools::save_html()`](https://rstudio.github.io/htmltools/reference/save_html.html).

## Details

For an analysis, bibliometrix draws its default plots on a temporary
device. For a custom ranking size, pass the plots returned by
`plot(analysis, k = 20, pause = FALSE)`. Missing plots are skipped.

Pass a whole result from `networkPlot()`, `histPlot()`, `thematicMap()`,
`couplingMap()`, `conceptualStructure()` or `thematicEvolution()` to
include its networks, maps or tree. Thematic evolution uses the
package's default flows. To choose a threshold, pass the resulting plot
instead. Author production, trend topics, dominance, Lotka and Bradford
plots and reference publication year spectroscopy use the values in the
plot data. Growth and life cycle plots are reconstructed from their
result tables. Some plots have no mark selectors, so keyboard
exploration works without a visual outline. For an individual widget,
[`maidr_htmlwidget()`](https://r.maidr.ai/reference/maidr_htmlwidget.md)
keeps its original widget class.

## Examples

``` r
if (FALSE) { # \dontrun{
data(scientometrics, package = "bibliometrixData")
analysis <- bibliometrix::biblioAnalysis(scientometrics)
maidr_bibliometrix(analysis)
authors <- bibliometrix::authorProdOverTime(scientometrics, graph = FALSE)
topics <- bibliometrix::fieldByYear(scientometrics, graph = FALSE)
page <- maidr_bibliometrix(list(authors, topics))
htmltools::save_html(page, "figures.html")
} # }
```
