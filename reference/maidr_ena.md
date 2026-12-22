# Explore epistemic network analysis plots with MAIDR

Makes the plots of the rENA package readable with MAIDR: the network of
codes with the weight of every connection, where each code sits in the
ENA space, the group means with their intervals, the units and the
trajectories. Tab to a plot and explore it with the MAIDR keyboard
commands. Page Up and Page Down move between the layers of a plot.

## Usage

``` r
maidr_ena(x, use_cdn = FALSE)
```

## Arguments

- x:

  A plot from
  [`rENA::ena.plot()`](https://rdrr.io/pkg/rENA/man/ena.plot.html) and
  the functions that add to it
  ([`ena.plot.network()`](https://rdrr.io/pkg/rENA/man/ena.plot.network.html),
  [`ena.plot.points()`](https://rdrr.io/pkg/rENA/man/ena.plot.points.html),
  [`ena.plot.group()`](https://rdrr.io/pkg/rENA/man/ena.plot.group.html),
  [`ena.plot.trajectory()`](https://rdrr.io/pkg/rENA/man/ena.plot.trajectory.html),
  or the piped
  [`add_network()`](https://rdrr.io/pkg/rENA/man/add_network.html),
  [`add_points()`](https://rdrr.io/pkg/rENA/man/add_points.html),
  [`add_group()`](https://rdrr.io/pkg/rENA/man/add_group.html),
  [`add_nodes()`](https://rdrr.io/pkg/rENA/man/add_nodes.html),
  [`add_trajectory()`](https://rdrr.io/pkg/rENA/man/add_trajectory.html),
  [`with_means()`](https://rdrr.io/pkg/rENA/man/with_means.html) and
  [`with_trajectory()`](https://rdrr.io/pkg/rENA/man/with_trajectory.html)),
  its plotly or qeviz widget (`plot$plot`), a movie from
  `ena.plot.movie()`, a model that holds plots, such as the result of
  [`rENA::ena()`](https://rdrr.io/pkg/rENA/man/ena.html) or
  [`ena.plotter()`](https://rdrr.io/pkg/rENA/man/ena.plotter.html), or a
  list of any of these.

- use_cdn:

  Use the MAIDR script from the CDN as in
  [`maidr_htmlwidget()`](https://r.maidr.ai/reference/maidr_htmlwidget.md).
  Defaults to the bundled script.

## Value

For a single plot, its widget with MAIDR attached: print it, save it
with
[`htmlwidgets::saveWidget()`](https://rdrr.io/pkg/htmlwidgets/man/saveWidget.html)
or return it from
[`plotly::renderPlotly()`](https://rdrr.io/pkg/plotly/man/plotly-shiny.html).
For a model or a list, a browsable HTML object with a heading for each
plot, which
[`htmltools::save_html()`](https://rstudio.github.io/htmltools/reference/save_html.html)
saves.

## Details

rENA draws a plot with plotly, one trace for each connection, code set,
unit and mean. `maidr_ena()` reads those traces back into the layers a
reader explores:

- **Network**: the codes and their connections. Each code is read with
  the total weight of its connections, strongest connection first. A
  network drawn in two colours is a subtraction: a weight is positive
  where the first group is stronger and negative where the second is,
  and the layer names the groups when their means or points are drawn in
  the same colours.

- **Codes**: where each code sits on the two dimensions.

- **Means**: each group mean, with its confidence or outlier interval on
  both dimensions when one is drawn.

- **Units**: the points, named when the plot names them and grouped by
  colour.

- **Trajectories**: each trajectory as a line through its points in
  order. A movie is read as its last frame, which holds the complete
  trajectories.

The weights are the ones the plot draws.
[`ena.plotter()`](https://rdrr.io/pkg/rENA/man/ena.plotter.html),
[`ena()`](https://rdrr.io/pkg/rENA/man/ena.html) and
`add_network(edge.multiplier = )` multiply a network before drawing it,
and `ena.plot.network(scale.weights = TRUE)` rescales it, so those plots
are read on the scale they are drawn on. Weights below a `threshold` are
not drawn and are read as 0.

Connection weights are read by maidr.js 5.3.0 and later. With an earlier
version, the weights are listed in a second network layer instead.

The development version of rENA can also draw with qeviz
(`ena.plot(backend = "qeviz")`). Such a plot is read from the model the
widget carries: the same layers, with the weights of the model rather
than of the drawing, the confidence interval of each mean, and no
trajectories. qeviz draws where MAIDR cannot reach, so the code or point
being read is not outlined on the plot.

## Examples

``` r
if (FALSE) { # \dontrun{
library(rENA)
data(RS.data)
codes <- c("Data", "Technical.Constraints", "Performance.Parameters",
           "Client.and.Consultant.Requests", "Design.Reasoning",
           "Collaboration")
accum <- ena.accumulate.data(
  units = RS.data[, c("Condition", "UserName")],
  conversation = RS.data[, c("Condition", "GroupName")],
  codes = RS.data[, codes], window.size.back = 4
)
set <- ena.make.set(accum)
first <- as.matrix(set$points$Condition$FirstGame)
second <- as.matrix(set$points$Condition$SecondGame)
difference <- colMeans(as.matrix(set$line.weights$Condition$FirstGame)) -
  colMeans(as.matrix(set$line.weights$Condition$SecondGame))

plot <- ena.plot(set, title = "First and second game")
plot <- ena.plot.group(plot, first, labels = "FirstGame", colors = "red",
                       confidence.interval = "box")
plot <- ena.plot.group(plot, second, labels = "SecondGame", colors = "blue",
                       confidence.interval = "box")
plot <- ena.plot.network(plot, network = difference,
                         colors = c("red", "blue"))
maidr_ena(plot)

# Every plot of a model on one page
model <- ena(RS.data, units = c("Condition", "UserName"),
             conversation = c("Condition", "GroupName"), codes = codes,
             window.size.back = 4, groupVar = "Condition",
             groups = c("FirstGame", "SecondGame"))
maidr_ena(model)
} # }
```
