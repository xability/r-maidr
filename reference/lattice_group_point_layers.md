# All of a panel's grouped points, ahead of the layers of its groups

A grouped [`xyplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html)
draws a cloud of points per group, each read as a `point` layer named
after its group. Where those are all a panel holds, the panel is read as
a grouped
[`geom_point()`](https://ggplot2.tidyverse.org/reference/geom_point.html)
is (`point_group_layers()`): a layer named "All" first, holding every
group's points, each carrying its group's key entry as `zGroup`, and
then the groups' layers. Every layer carries the same `scatterGroups`:
the key's title, when it draws one, the groups in the key's order, and
`views = FALSE`, which tells maidr.js the views are these layers and not
to make its own. The levels are the chart's, not the panel's, so a group
sounds the same in every panel.

## Usage

``` r
lattice_group_point_layers(layers, sources, plot, panel_ctx)
```

## Arguments

- layers:

  A panel's layers, as `process_layer()` returned them

- sources:

  The adapter's layer description each was read from

- plot:

  The trellis object

- panel_ctx:

  The panel

## Value

The All layer, without an id, and then `layers`, or NULL when the panel
is not groups of points alone.

## Details

lattice draws each group's points in a grob of its own, one after the
other, and the exporter writes each as a `<g>` of `<use>` elements in
that order. The All layer's selector names every group's `<use>`
elements, which a browser matches in document order – group after group,
each in its rows' order – and that is the order its points are put in.

Left as it was: a panel that draws anything beside the groups' points
(lines, fits, spikes), a panel in which only one group has points, an
axis of categories, and every panel function but
[`xyplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html)'s.
