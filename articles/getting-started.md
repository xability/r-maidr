# Getting Started with MAIDR

## Introduction to MAIDR

**MAIDR** (Multimodal Access and Interactive Data Representation) is an
R package that makes data visualizations accessible to users with visual
impairments. It converts ggplot2 and Base R plots, and experimentally
lattice charts, into interactive, accessible formats with:

- **Keyboard navigation** - Explore data using arrow keys
- **Screen reader support** - Full ARIA labels and descriptions
- **Sonification** - Hear data patterns through sound
- **HTML/SVG output** - Accessible charts that open in any browser

MAIDR helps data scientists and researchers create inclusive
visualizations that everyone can explore, regardless of visual ability.

## Installation

Install the development version from GitHub:

``` r

# Install the released version from CRAN
install.packages("maidr")

# Or the development version from GitHub:
# install.packages("devtools")
devtools::install_github("xability/r-maidr")
```

## Basic Workflow

MAIDR works with two main functions:

1.  **[`show()`](https://r.maidr.ai/reference/show.md)** - Display an
    interactive plot in RStudio Viewer or browser
2.  **[`save_html()`](https://r.maidr.ai/reference/save_html.md)** -
    Save a plot as an HTML file, with the MAIDR.js library in a `lib/`
    folder beside it

### Quick Example: ggplot2 Bar Chart

``` r

library(maidr)
library(ggplot2)

# Create sample data
sales_data <- data.frame(
  Product = c("A", "B", "C", "D"),
  Sales = c(150, 230, 180, 290)
)

# Create a bar chart
p <- ggplot(sales_data, aes(x = Product, y = Sales)) +
  geom_bar(stat = "identity", fill = "steelblue") +
  labs(
    title = "Product Sales by Category",
    x = "Product",
    y = "Sales Amount"
  ) +
  theme_minimal()

# Display interactively
show(p)

# Or save as HTML file
save_html(p, "sales_chart.html")
```

### Quick Example: Base R Plot

MAIDR also works with Base R plotting functions:

``` r

library(maidr)

# Create a simple barplot
categories <- c("A", "B", "C", "D")
values <- c(150, 230, 180, 290)

barplot(
  values,
  names.arg = categories,
  col = "steelblue",
  main = "Product Sales by Category",
  xlab = "Product",
  ylab = "Sales Amount"
)

# Note: For Base R plots, call show() with NO arguments
# after creating the plot
show()
```

## How maidr hooks into your session

- **Console.** [`library(maidr)`](https://github.com/xability/r-maidr)
  is all it takes. Printing a ggplot2 object, by typing `p` or
  `print(p)`, opens it in the maidr viewer; `show(p)` is the explicit
  form. Base R plotting calls are recorded, and
  [`show()`](https://r.maidr.ai/reference/show.md) with no argument
  opens the recorded chart.
  [`save_html()`](https://r.maidr.ai/reference/save_html.md) writes any
  of them to a file.
- **lattice.** Printing a lattice chart opens the viewer too, through
  lattice’s own `print.function` option, which maidr sets once lattice
  is loaded. A print that shares its page with other charts (`split`,
  `position`, `more = TRUE`, `newpage = FALSE`), a print into a file
  device such as [`pdf()`](https://rdrr.io/r/grDevices/pdf.html) or
  [`png()`](https://rdrr.io/r/grDevices/png.html), and `plot(p)`, which
  lattice does not route through that option, are drawn by lattice as
  before, and so is a chart maidr cannot read.
- **R Markdown and Quarto.**
  [`library(maidr)`](https://github.com/xability/r-maidr) in a setup
  chunk is enough. Every plot the document draws becomes an accessible
  chart in place of its figure: a chart a chunk returns, each chart it
  prints with `print(p)`, as in a loop, and each Base R chart, several
  to a chunk if need be. In HTML output the charts are part of the page,
  which loads maidr.js once, and the figures that stay images are
  recorded with svglite rather than png
  (`options(maidr.knitr_dev = FALSE)` keeps png). In PDF, Word,
  Markdown, EPUB and xaringan output the plots are knitr’s figures, as
  without maidr. Return a chart from a chunk or
  [`print()`](https://rdrr.io/r/base/print.html) it:
  [`show()`](https://r.maidr.ai/reference/show.md) in a document opens a
  browser during the render and puts nothing in the page.
  [`maidr_on()`](https://r.maidr.ai/reference/maidr_on.md) in the setup
  chunk is no longer needed, and still works.
- **Shiny.** Put
  [`maidr_output()`](https://r.maidr.ai/reference/maidr_output.md) in
  the UI and
  [`render_maidr()`](https://r.maidr.ai/reference/render_maidr.md) in
  the server, with its expression returning the ggplot2 or lattice chart
  rather than printing it; see
  [`vignette("shiny-integration", package = "maidr")`](https://r.maidr.ai/articles/shiny-integration.md).
- **Turning it off.**
  [`maidr_off()`](https://r.maidr.ai/reference/maidr_off.md) stops
  interception for the session and
  [`maidr_on()`](https://r.maidr.ai/reference/maidr_on.md) starts it
  again. `options(maidr.ggplot2 = FALSE)` leaves ggplot2 printing alone,
  `options(maidr.lattice = FALSE)` leaves lattice printing alone,
  `options(maidr.base_r = FALSE)` stops recording Base R calls, and
  `options(maidr.auto_show = FALSE)`, in `.Rprofile` to make it
  permanent, turns everything off. See
  [`?"maidr-options"`](https://r.maidr.ai/reference/maidr-options.md).
- **What gets masked.** Attaching maidr puts its own copies of the Base
  R plotting functions, and of
  [`methods::show()`](https://rdrr.io/r/methods/show.html), ahead of the
  originals; R lists them at
  [`library(maidr)`](https://github.com/xability/r-maidr). Each records
  the call and passes through to the original, and
  [`show()`](https://r.maidr.ai/reference/show.md) hands anything that
  is not a plot back to
  [`methods::show()`](https://rdrr.io/r/methods/show.html). In a script
  or a package call
  [`maidr::show()`](https://r.maidr.ai/reference/show.md) by name, and
  attach vioplot, wordcloud, quantmod, stm or ROCR *before* maidr, or
  their own functions mask the wrappers and their charts go unrecorded –
  ROCR’s [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md)
  masks maidr’s for every chart, not only its own. See
  [`?"base-r-wrappers"`](https://r.maidr.ai/reference/base-r-wrappers.html).

## Interactive htmlwidgets: plotly, highcharter and echarts4r

[`maidr_htmlwidget()`](https://r.maidr.ai/reference/maidr_htmlwidget.md)
takes an interactive chart drawn by plotly, highcharter or echarts4r and
returns it with MAIDR attached. MAIDR reads the chart in the browser,
through the adapter for the library that draws it, so the widget keeps
working everywhere an htmlwidget does: the viewer,
[`htmlwidgets::saveWidget()`](https://rdrr.io/pkg/htmlwidgets/man/saveWidget.html),
this document, and Shiny, where a re-rendered chart is read again.

In these examples, heavier cars sound farther to the right. More miles
per gallon raises the pitch, and more horsepower increases the apparent
distance. Each cylinder count has its own instrument. Press Page Up or
Page Down to compare groups. Press Enter to hear the values of
individual points that overlap, then Escape to return.

``` r

library(maidr)

# plotly, including ggplotly()
plotly::plot_ly(mtcars, x = ~wt, y = ~mpg, type = "scatter", mode = "markers") |>
  maidr_htmlwidget(z = ~hp, group = ~cyl,
                   z_label = "Horsepower", group_label = "Cylinders")

# highcharter
highcharter::hchart(
  mtcars, "bubble", highcharter::hcaes(x = wt, y = mpg, z = hp, group = cyl)
) |> maidr_htmlwidget(z_label = "Horsepower", group_label = "Cylinders")

# echarts4r
mtcars |>
  echarts4r::e_charts(wt) |>
  echarts4r::e_scatter(mpg, hp) |>
  maidr_htmlwidget(group = ~cyl, z_label = "Horsepower", group_label = "Cylinders")

# In Shiny, wrap the widget inside its own render function
# output$chart <- plotly::renderPlotly(maidr_htmlwidget(plotly::plot_ly(...)))
```

An echarts4r chart is switched to ECharts’ SVG renderer, which MAIDR
needs to highlight the mark being read. When a library sorts the rows or
divides them into series, a column reference such as `~cyl` keeps the
category with the point. The original measurement remains available in
the table.

A fan chart drawn in echarts4r – a median line, and each band an area of
its width stacked on an invisible line at its lower edge – is read as a
percentile band once `maidr_htmlwidget(percentile_bands = )` names the
median’s series, each band’s filled series and the quantiles of its
edges, as fractions. It needs maidr.js 4.15.0 or later, the version
bundled with this package; see
[`?maidr_htmlwidget`](https://r.maidr.ai/reference/maidr_htmlwidget.md).

## lattice Charts \[experimental\]

A chart drawn by lattice’s own high-level functions –
[`barchart()`](https://rdrr.io/pkg/lattice/man/xyplot.html),
[`histogram()`](https://rdrr.io/pkg/lattice/man/histogram.html),
[`xyplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html),
[`bwplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html),
[`levelplot()`](https://rdrr.io/pkg/lattice/man/levelplot.html),
[`contourplot()`](https://rdrr.io/pkg/lattice/man/levelplot.html),
[`densityplot()`](https://rdrr.io/pkg/lattice/man/histogram.html),
[`dotplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html),
[`stripplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html),
[`qqmath()`](https://rdrr.io/pkg/lattice/man/qqmath.html) and
[`qq()`](https://rdrr.io/pkg/lattice/man/qq.html) – is read as a layer
type maidr already knows, and used the way a ggplot2 object is. Every
lattice reading is experimental: none has been through a user study, and
each may change without a deprecation period.

``` r

library(maidr)
library(lattice)

p <- bwplot(voice.part ~ height,
  data = singer,
  xlab = "Height (inches)",
  main = "Heights of Singers by Voice Part"
)

# Printing the chart opens it in the maidr viewer, as a ggplot2 object does
p

# show() is the explicit form; save_html() writes it to a file
show(p)
save_html(p, "singer_heights.html")
```

A conditioned chart is read one panel at a time. Each panel is a subplot
of its own, named after its strip: the chart opens a level above its
panels, where the arrow keys choose one, **Enter** goes into it and
**Escape** comes back out.

``` r

xyplot(mpg ~ wt | factor(cyl),
  data = mtcars,
  layout = c(3, 1),
  xlab = "Weight (1000 lbs)",
  ylab = "Miles per Gallon"
)
```

In R Markdown and Quarto, a lattice chart a chunk returns, as above, and
one it prints with `print(p)`, as in a loop, are both accessible charts,
each in place of its own figure. A print that shares its page with other
charts (`split`, `position`, `more = TRUE`) stays lattice’s figure. A
chart maidr cannot read, such as
[`cloud()`](https://r.maidr.ai/reference/stm-charts.md),
[`splom()`](https://rdrr.io/pkg/lattice/man/splom.html) or one drawn
with a panel function of your own, is drawn by lattice as before, and
[`save_html()`](https://r.maidr.ai/reference/save_html.md) saves it as a
static image. The [lattice
examples](https://r.maidr.ai/articles/examples-lattice.html) show every
chart maidr reads from lattice.

## Offline vs CDN Usage

By default, [`show()`](https://r.maidr.ai/reference/show.md) and
[`save_html()`](https://r.maidr.ai/reference/save_html.md) use the
bundled MAIDR.js library, so the result works offline.
[`save_html()`](https://r.maidr.ai/reference/save_html.md) writes the
library to a `lib/` folder beside the file, and the two have to be
shared together (zip the folder that holds both): an `.html` sent on its
own loads no MAIDR.js and shows a plain, inaccessible chart. A knitted R
Markdown or Quarto page also uses the bundled library, once for all its
charts, from its `_files` folder or embedded in a `self_contained` page.
Widgets and Shiny apps auto-detect internet availability and use the CDN
when online. You can control this behavior with the `use_cdn` parameter:

``` r

library(maidr)
library(ggplot2)

p <- ggplot(mtcars, aes(x = factor(cyl), y = mpg)) +
  geom_bar(stat = "identity")

# Default - bundled files, works offline
show(p)

# Force CDN (requires internet when viewing; loads the latest MAIDR.js)
show(p, use_cdn = TRUE)

# Force bundled/local files (works offline)
show(p, use_cdn = FALSE)
```

The same parameter works with
[`save_html()`](https://r.maidr.ai/reference/save_html.md):

``` r

# One self-contained file; needs internet whenever it is viewed
save_html(p, "plot_cdn.html", use_cdn = TRUE)

# The file plus a lib/ folder beside it; works offline
save_html(p, "plot_offline.html", use_cdn = FALSE)
```

The CDN paths load the **latest published MAIDR.js**, not the copy
bundled with the package, the same as the Python binding. The first CDN
document in an R session asks jsDelivr (falling back to the npm
registry) which version that is, allowing 3 seconds, and every document
in the session names that exact version. When the lookup cannot be made
– offline, or blocked – nothing fails: the document names the bundled
version, the copy `use_cdn = FALSE` would serve. Documents rendered with
`use_cdn = FALSE` make no network request at all.

To load a fixed version from the CDN instead, pin it with an option or
the `MAIDR_CDN_VERSION` environment variable (the option wins). A pinned
document makes no lookup:

``` r

# The version bundled with this package
options(maidr.cdn_version = "bundled")

# A particular release
options(maidr.cdn_version = "4.9.0")

# Back to the latest
options(maidr.cdn_version = NULL)
```

`maidr.cdn_timeout` (or `MAIDR_CDN_TIMEOUT`) changes the time allowed
for the lookup. See
[`?"maidr-options"`](https://r.maidr.ai/reference/maidr-options.md) for
the details.

**When to use `use_cdn = FALSE`:** - Viewing offline, or sharing with
readers who may not have internet access: send the file together with
its `lib/` folder (zip the two), never the `.html` alone - Ensuring
reproducibility with a specific MAIDR.js version (or pin one on the CDN
with `maidr.cdn_version`)

**When to use `use_cdn = TRUE`:** - Attaching or uploading a single
file, for readers who will be online - Loading the newest MAIDR.js
without updating the R package

### The DotPad SDK

One thing an offline document still fetches: the SDK for the [DotPad
tactile display](https://maidr.ai/docs/TACTILE_DISPLAY.html). maidr.js
does not bundle it: its braille engine and tables come to about 14 MB,
which every document would carry for the few readers with a DotPad. This
package does not include it either. The first time a reader connects a
DotPad, maidr.js imports the SDK from jsDelivr, which serves Dot Inc.’s
files from the MAIDR project’s mirror, `xability/dotpad-sdk-guide`,
pinned to a commit. The document renders, sonifies and brailles without
the network; only that first connect needs it.

To keep the DotPad offline as well, run
[`maidr_download_dotpad_sdk()`](https://r.maidr.ai/reference/maidr_download_dotpad_sdk.md)
once: every `use_cdn = FALSE` document then carries the SDK in its
`lib/` folder. Or serve the SDK yourself and tell maidr where it is
before rendering. If you serve it, keep `LIBLOUIS-COPYING.LESSER`,
`MORPHOBR-NOTICE.txt` and `build-manifest.json` in `lib/` beside the
engine, as Dot Inc.’s SDK guide asks of anyone who redistributes it.
Options and environment variables of the same names both work; an option
wins when both are set:

``` r

options(
  maidr.dotpad_sdk_url = "https://intranet.example/dotpad/DotPadSDK-3.0.5.js",
  # Only if the braille engine and its tables are not in lib/ beside the module
  maidr.dotpad_asset_base_url = "https://intranet.example/dotpad/lib/"
)

save_html(p, "plot_offline.html", use_cdn = FALSE)
```

Every document maidr produces
([`show()`](https://r.maidr.ai/reference/show.md),
[`save_html()`](https://r.maidr.ai/reference/save_html.md), widgets, R
Markdown and Quarto documents, and Shiny) then declares
`window.MAIDR_DOTPAD_SDK_URL` and `window.MAIDR_DOTPAD_ASSET_BASE_URL`
ahead of maidr.js, and the CDN is never asked for the SDK. See
[`?"maidr-options"`](https://r.maidr.ai/reference/maidr-options.md) for
the details.

## Exploring Accessible Plots

When you open a MAIDR plot, you can explore it using:

### Keyboard Navigation

| Key | Action |
|----|----|
| **Tab** | Focus the chart; **Shift + Tab** leaves it |
| **Left / Right** | Move between data points, or along the sections of a horizontal box plot |
| **Up / Down** | Move between series, stacked segments or heat map rows, along the sections of a vertical box plot, or between the categories of a horizontal chart, on a chart that has them |
| **Page Up / Page Down** | Switch between the layers of a chart that has several |
| **B** | Toggle braille mode |
| **T** | Toggle text mode |
| **S** | Toggle sonification |
| **R** | Toggle review mode |
| **C** | Toggle high contrast mode |
| **L**, then **X**, **Y** or **T** | Announce the x axis label, the y axis label or the title |
| **Space** | Repeat the current sound |
| **Ctrl + /** (**Cmd + /** on macOS) | Show or hide the full keyboard shortcut help |

Every other shortcut, including autoplay, jumping to the ends, the
command palette, settings and the AI chat, is on the [MAIDR controls
reference](https://maidr.ai/docs/CONTROLS.html).

### Pointer and Hover Mode

Moving the pointer over a chart moves the reader’s position with it, and
the highlight, sound and announcement follow. A chart can start with
another hover mode: `"click"` moves the reader only where they click,
and `"off"` leaves the pointer out of it, so only the keyboard moves
them. Readers can change it in the settings, and a reader who has keeps
theirs.

``` r

show(p, hover_mode = "click")
save_html(p, "plot.html", hover_mode = "off")

# The default for every chart that sets none, documents included
options(maidr.hover_mode = "click")
```

maidr.js reads the hover mode from 4.15.0, the version bundled with this
package; an older one, which `maidr.cdn_version` can pin, ignores it.

### Screen Reader Announcements

MAIDR plots include:

- Plot titles and descriptions
- Axis labels and ranges
- Data point values
- Navigation instructions

### Data Sonification

Plots can be heard through:

- Pitch mapping (higher values = higher pitch)
- Volume changes
- Different tones for different series

## Quarto reveal.js Slides

A `revealjs` deck needs nothing special from this package:
[`library(maidr)`](https://github.com/xability/r-maidr) in a setup
chunk, as in any other Quarto or R Markdown document, and every plot the
deck draws becomes an accessible MAIDR chart on its slide.

A chart on a `revealjs` slide is keyboard reachable on its own: **Tab**
moves into it, and while it has the focus the arrow keys, **Space** and
the deck’s other shortcuts go to the chart rather than to the deck, so
exploring a chart never changes the slide. **Shift+Tab** leaves the
chart, and the deck’s keys work again: **Space** advances it. None of
that needs configuring. The same holds for the shortcuts of an ioslides
or slidy deck, a bookdown book, a Quarto website’s search and a
flexdashboard storyboard.

What does need attention is a reveal.js behavior that has nothing to do
with MAIDR. reveal.js keeps the slides on either side of the current one
rendered so that transitions stay smooth, and marking them `hidden` does
not take them out of the tab order — reveal’s own inline style overrides
the attribute. On a deck with a chart on every slide, a single **Tab**
can therefore land on an off-screen slide’s chart rather than the one in
front of the reader. This is
[hakimel/reveal.js#1587](https://github.com/hakimel/reveal.js/issues/1587),
open since 2016.

The fix is now on reveal.js `master`, which marks every slide but the
current one `inert`. It has not reached a published release yet, and
Quarto carries its own copy of reveal.js — Quarto 1.10 ships 5.1.0 — so
it will arrive in a Quarto release some time after reveal.js cuts one.
Nothing will need to change in your deck when it does.

Until then,
[quarto-revealjs-a11y](https://github.com/mcanouil/quarto-revealjs-a11y)
does the same thing for a Quarto deck. Add it once per project:

``` bash
quarto add mcanouil/quarto-revealjs-a11y
```

and enable it in the deck’s front matter:

``` yaml
format:
  revealjs:
    revealjs-plugins:
      - a11y
```

Use **0.2.3 or newer**. Earlier versions took off-slide elements out of
the tab order by setting `tabindex="-1"` on them and could not find them
again to put them back, which left the chart on the *current* slide
unreachable as well.

With the extension enabled, each slide gives one **Tab** to its own
chart and **Shift+Tab** back out. The extension also adds a skip link
ahead of the slides. Either way **Space** still moves to the next slide.

## Supported Plot Types

MAIDR supports a comprehensive range of visualizations:

### Basic Plot Types

- Bar charts (simple, grouped/dodged, stacked)
- Pie charts — ggplot2 via
  [`geom_col()`](https://ggplot2.tidyverse.org/reference/geom_bar.html)/[`geom_bar()`](https://ggplot2.tidyverse.org/reference/geom_bar.html) +
  `coord_polar("y")`; Base R via
  [`pie()`](https://r.maidr.ai/reference/base-r-wrappers.md)
- Histograms
- Scatter plots
- Line plots (single and multi-line)
- Step plots —
  [`geom_step()`](https://ggplot2.tidyverse.org/reference/geom_path.html)
  in ggplot2, `plot(type = "s")` / `plot(type = "S")` in Base R — for
  values that are piecewise constant, such as a sleep-stage hypnogram
- Box plots
- Violin plots (ggplot2
  [`geom_violin()`](https://ggplot2.tidyverse.org/reference/geom_violin.html))
- Candlestick (OHLC) charts — ggplot2 via {tidyquant} (with optional
  `geom_ma()` moving-average overlays and a patchwork volume sub-panel);
  Base R via
  [`quantmod::chartSeries()`](https://rdrr.io/pkg/quantmod/man/chartSeries.html),
  with its `addVo()` volume panel read as a bar layer (other TA overlays
  such as `addSMA()` and `addEMA()` are not supported and fall back to
  native graphics)
- Heatmaps
- Contour plots (Base R
  [`contour()`](https://r.maidr.ai/reference/base-r-wrappers.md))
- Density/smooth curves

See the [Heat Map and Candlestick
Examples](https://r.maidr.ai/articles/examples-heatmap-candlestick.html)
article for the full candlestick + MA + volume pipeline and the Base R
support matrix.

### Advanced Plot Types

- **Faceted plots** -
  [`facet_wrap()`](https://ggplot2.tidyverse.org/reference/facet_wrap.html)
  and
  [`facet_grid()`](https://ggplot2.tidyverse.org/reference/facet_grid.html)
  in ggplot2
- **Multi-panel layouts** - patchwork for ggplot2, `par(mfrow/mfcol)`
  for Base R
- **Multi-layered plots** - Combine multiple geoms (e.g., histogram +
  density)

### Experimental Plot Types

Every type above is stable. maidr also reads a longer list of charts as
prototypes: none has been through a user study, and each may change
without a deprecation period. Here and in the rest of the docs an
experimental type is marked **\[experimental\]** after its name; a type
with no mark is stable. Among them:

- ggplot2: area and stacked area charts \[experimental\], contour plots
  via
  [`geom_contour()`](https://ggplot2.tidyverse.org/reference/geom_contour.html)
  \[experimental\], error bars \[experimental\], Gantt charts via
  [`maidr_gantt()`](https://r.maidr.ai/reference/maidr_gantt.md)
  \[experimental\], hexbin plots \[experimental\], ROC curves via
  [`maidr_roc()`](https://r.maidr.ai/reference/maidr_roc.md)
  \[experimental\] and precision-recall curves via
  [`maidr_pr_curve()`](https://r.maidr.ai/reference/maidr_pr_curve.md)
  \[experimental\], volcano and Manhattan plots via
  [`maidr_volcano()`](https://r.maidr.ai/reference/maidr_volcano.md) and
  [`maidr_manhattan()`](https://r.maidr.ai/reference/maidr_manhattan.md)
  \[experimental\], Kaplan-Meier curves via
  [`maidr_survival()`](https://r.maidr.ai/reference/maidr_survival.md)
  \[experimental\] and percentile bands via
  [`ggdist::stat_lineribbon()`](https://mjskay.github.io/ggdist/reference/stat_lineribbon.html)
  or a `median_hilow` ribbon of
  [`stat_summary()`](https://ggplot2.tidyverse.org/reference/stat_summary.html)
  \[experimental\] and directed graphs via
  [`ggraph::ggraph()`](https://ggraph.data-imaginist.com/reference/ggraph.html)
  \[experimental\]
- Base R: correlograms \[experimental\], Q-Q plots \[experimental\],
  radar charts via
  [`stars()`](https://r.maidr.ai/reference/base-r-wrappers.md)
  \[experimental\], mosaic plots \[experimental\], violin plots via
  [`vioplot::vioplot()`](https://rdrr.io/pkg/vioplot/man/vioplot.html)
  \[experimental\], word clouds \[experimental\], the topic model charts
  of the stm package \[experimental\] and precision-recall curves, a
  line titled Recall and Precision or ROCR’s
  `plot(performance(pred, "prec", "rec"))` \[experimental\]
- lattice, where every reading is experimental: bar charts via
  [`barchart()`](https://rdrr.io/pkg/lattice/man/xyplot.html)
  \[experimental\], histograms via
  [`histogram()`](https://rdrr.io/pkg/lattice/man/histogram.html)
  \[experimental\], scatter, line and step plots via
  [`xyplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html)
  \[experimental\], box plots via
  [`bwplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html)
  \[experimental\], heat maps via
  [`levelplot()`](https://rdrr.io/pkg/lattice/man/levelplot.html)
  \[experimental\], contour plots via
  [`contourplot()`](https://rdrr.io/pkg/lattice/man/levelplot.html)
  \[experimental\], density curves via
  [`densityplot()`](https://rdrr.io/pkg/lattice/man/histogram.html)
  \[experimental\], dot plots via
  [`dotplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html)
  \[experimental\] and conditioned multi-panel charts \[experimental\]

The full list is under “Experimental Plot Types” in the
[README](https://r.maidr.ai/#experimental-plot-types).

## Next Steps

- **[Shiny
  Integration](https://r.maidr.ai/articles/shiny-integration.md)** - Use
  MAIDR in Shiny apps
- **Package documentation** - Run
  [`?maidr::show`](https://r.maidr.ai/reference/show.md) for function
  details
- **Run examples** - Try
  [`maidr::run_example()`](https://r.maidr.ai/reference/run_example.md)
  to see all available plot types

## Example Gallery

### Histogram

``` r

library(maidr)
library(ggplot2)

# Normal distribution
hist_data <- data.frame(values = rnorm(1000, mean = 100, sd = 15))

p <- ggplot(hist_data, aes(x = values)) +
  geom_histogram(bins = 30, fill = "skyblue", color = "black") +
  labs(
    title = "Distribution of Test Scores",
    x = "Score",
    y = "Frequency"
  ) +
  theme_minimal()

show(p)
```

### Scatter Plot

``` r

library(maidr)
library(ggplot2)

# Create sample data
scatter_data <- data.frame(
  height = rnorm(50, 170, 10),
  weight = rnorm(50, 70, 8),
  gender = sample(c("Male", "Female"), 50, replace = TRUE)
)

p <- ggplot(scatter_data, aes(x = height, y = weight, color = gender)) +
  geom_point(size = 3, alpha = 0.7) +
  labs(
    title = "Height vs Weight",
    x = "Height (cm)",
    y = "Weight (kg)"
  ) +
  theme_minimal()

show(p)
```

### Line Plot

``` r

library(maidr)
library(ggplot2)

# Time series data
months <- month.abb[1:12]
temperature <- c(5, 7, 12, 18, 22, 26, 28, 27, 23, 17, 11, 6)

temp_data <- data.frame(
  Month = factor(months, levels = months),
  Temperature = temperature
)

p <- ggplot(temp_data, aes(x = Month, y = Temperature, group = 1)) +
  geom_line(color = "red", linewidth = 1.5) +
  geom_point(color = "darkred", size = 3) +
  labs(
    title = "Average Monthly Temperature",
    x = "Month",
    y = "Temperature (°C)"
  ) +
  theme_minimal()

show(p)
```

## Tips for Creating Accessible Plots

1.  **Use clear titles** - Describe what the plot shows
2.  **Label axes properly** - Include units of measurement
3.  **Choose distinct colors** - Ensure good contrast
4.  **Add legends** - Explain what colors/shapes mean
5.  **Keep it simple** - Avoid overcrowded visualizations

## Getting Help

- Run [`?maidr::show`](https://r.maidr.ai/reference/show.md) for
  function documentation
- Report a bug or ask for a feature at
  [xability/r-maidr/issues](https://github.com/xability/r-maidr/issues)
- Read the full documentation:
  [`help(package = "maidr")`](https://r.maidr.ai/reference)

## Learn More

- **Accessibility standards**: [WCAG 2.1
  Guidelines](https://www.w3.org/WAI/WCAG22/quickref/?versions=2.1)
- **MAIDR website**: More examples and tutorials
- **Research papers**: Understanding multimodal data representation
