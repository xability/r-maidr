# Bar Layer Processor

Processes bar plot layers with complete logic included

## Super class

[`LayerProcessor`](https://r.maidr.ai/reference/LayerProcessor.md) -\>
`Ggplot2BarLayerProcessor`

## Methods

### Public methods

- [`Ggplot2BarLayerProcessor$process()`](#method-Ggplot2BarLayerProcessor-process)

- [`Ggplot2BarLayerProcessor$is_flipped()`](#method-Ggplot2BarLayerProcessor-is_flipped)

- [`Ggplot2BarLayerProcessor$unflip_mapping()`](#method-Ggplot2BarLayerProcessor-unflip_mapping)

- [`Ggplot2BarLayerProcessor$needs_reordering()`](#method-Ggplot2BarLayerProcessor-needs_reordering)

- [`Ggplot2BarLayerProcessor$reorder_layer_data()`](#method-Ggplot2BarLayerProcessor-reorder_layer_data)

- [`Ggplot2BarLayerProcessor$extract_data()`](#method-Ggplot2BarLayerProcessor-extract_data)

- [`Ggplot2BarLayerProcessor$stack_rows()`](#method-Ggplot2BarLayerProcessor-stack_rows)

- [`Ggplot2BarLayerProcessor$drawn_rows()`](#method-Ggplot2BarLayerProcessor-drawn_rows)

- [`Ggplot2BarLayerProcessor$stack_rows_of()`](#method-Ggplot2BarLayerProcessor-stack_rows_of)

- [`Ggplot2BarLayerProcessor$collapse_stacks()`](#method-Ggplot2BarLayerProcessor-collapse_stacks)

- [`Ggplot2BarLayerProcessor$discrete_limits_at()`](#method-Ggplot2BarLayerProcessor-discrete_limits_at)

- [`Ggplot2BarLayerProcessor$format_x_value()`](#method-Ggplot2BarLayerProcessor-format_x_value)

- [`Ggplot2BarLayerProcessor$panel_x_is_discrete()`](#method-Ggplot2BarLayerProcessor-panel_x_is_discrete)

- [`Ggplot2BarLayerProcessor$map_discrete_x()`](#method-Ggplot2BarLayerProcessor-map_discrete_x)

- [`Ggplot2BarLayerProcessor$map_continuous_x()`](#method-Ggplot2BarLayerProcessor-map_continuous_x)

- [`Ggplot2BarLayerProcessor$generate_selectors()`](#method-Ggplot2BarLayerProcessor-generate_selectors)

- [`Ggplot2BarLayerProcessor$rect_grob_names()`](#method-Ggplot2BarLayerProcessor-rect_grob_names)

- [`Ggplot2BarLayerProcessor$own_rect_names()`](#method-Ggplot2BarLayerProcessor-own_rect_names)

- [`Ggplot2BarLayerProcessor$clone()`](#method-Ggplot2BarLayerProcessor-clone)

Inherited methods

- [`LayerProcessor$augment_plot()`](https://r.maidr.ai/reference/LayerProcessor.html#method-augment_plot)
- [`LayerProcessor$extract_layer_axes()`](https://r.maidr.ai/reference/LayerProcessor.html#method-extract_layer_axes)
- [`LayerProcessor$find_layer_grob_tree()`](https://r.maidr.ai/reference/LayerProcessor.html#method-find_layer_grob_tree)
- [`LayerProcessor$find_layer_polyline_grob()`](https://r.maidr.ai/reference/LayerProcessor.html#method-find_layer_polyline_grob)
- [`LayerProcessor$get_last_result()`](https://r.maidr.ai/reference/LayerProcessor.html#method-get_last_result)
- [`LayerProcessor$get_layer_built_data()`](https://r.maidr.ai/reference/LayerProcessor.html#method-get_layer_built_data)
- [`LayerProcessor$get_layer_index()`](https://r.maidr.ai/reference/LayerProcessor.html#method-get_layer_index)
- [`LayerProcessor$get_own_layer()`](https://r.maidr.ai/reference/LayerProcessor.html#method-get_own_layer)
- [`LayerProcessor$initialize()`](https://r.maidr.ai/reference/LayerProcessor.html#method-initialize)
- [`LayerProcessor$is_flipped_layer()`](https://r.maidr.ai/reference/LayerProcessor.html#method-is_flipped_layer)
- [`LayerProcessor$is_horizontal_call()`](https://r.maidr.ai/reference/LayerProcessor.html#method-is_horizontal_call)
- [`LayerProcessor$layer_polyline_grobs()`](https://r.maidr.ai/reference/LayerProcessor.html#method-layer_polyline_grobs)
- [`LayerProcessor$needs_augmentation()`](https://r.maidr.ai/reference/LayerProcessor.html#method-needs_augmentation)
- [`LayerProcessor$other_geom_grob_prefixes()`](https://r.maidr.ai/reference/LayerProcessor.html#method-other_geom_grob_prefixes)
- [`LayerProcessor$resolve_panel_index()`](https://r.maidr.ai/reference/LayerProcessor.html#method-resolve_panel_index)
- [`LayerProcessor$set_last_result()`](https://r.maidr.ai/reference/LayerProcessor.html#method-set_last_result)
- [`LayerProcessor$swap_point_axes()`](https://r.maidr.ai/reference/LayerProcessor.html#method-swap_point_axes)
- [`LayerProcessor$unflip_columns()`](https://r.maidr.ai/reference/LayerProcessor.html#method-unflip_columns)
- [`LayerProcessor$unflip_panel_params()`](https://r.maidr.ai/reference/LayerProcessor.html#method-unflip_panel_params)

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$process()`

Process the layer: read its bars, selectors and orientation from the
built plot

#### Usage

    Ggplot2BarLayerProcessor$process(
      plot,
      layout,
      built = NULL,
      gt = NULL,
      grob_id = NULL,
      panel_id = NULL,
      panel_ctx = NULL
    )

#### Arguments

- `plot`:

  The ggplot2 object

- `layout`:

  Layout information

- `built`:

  Built plot data (optional)

- `gt`:

  Gtable object (optional)

- `grob_id`:

  Grob ID for faceted plots (optional)

- `panel_id`:

  Panel ID for faceted plots (optional)

- `panel_ctx`:

  Panel context for panel-scoped selector generation (optional)

#### Returns

List describing the layer for the MAIDR payload

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$is_flipped()`

Is this layer's category axis `y` rather than `x`?

`ggplot(df, aes(y = g, x = n)) + geom_col()` is the ordinary spelling of
a horizontal bar chart, and
[`ggplot_build()`](https://ggplot2.tidyverse.org/reference/ggplot_build.html)
marks it `flipped_aes` and swaps which computed column holds what.
Everything below reads `x` as the category and `y` as the measure, so on
a flipped layer it picked up exactly the wrong pair:
`apple/banana/cherry` at `30/70/50` came out as category `"30"` with
value `1`, category `"50"` with value `3` and category `"70"` with value
`2` – the labels gone, the values replaced by factor codes, and the rows
resorted by the measure (#162).

[`coord_flip()`](https://ggplot2.tidyverse.org/reference/coord_flip.html)
is not this. It rotates the coordinate system and leaves `flipped_aes`
alone, so its data layout is genuinely unflipped, and it is reported
`vert` today. That question spans every processor.

Should it ever be answered here, the key and the point layout have to
move together: `"horz"` and the vertical `x = category, y = measure`
pairing is precisely the combination \#184 was about, and a
[`coord_flip()`](https://ggplot2.tidyverse.org/reference/coord_flip.html)
chart currently reads correctly only because both halves are left in
their vertical form. That is what `swap_point_axes()` being driven from
this same answer is for.

#### Usage

    Ggplot2BarLayerProcessor$is_flipped(plot, built = NULL)

#### Arguments

- `plot`:

  The ggplot2 object.

- `built`:

  Its
  [`ggplot_build()`](https://ggplot2.tidyverse.org/reference/ggplot_build.html)
  result, when the caller has one.

#### Returns

`TRUE` when the category runs up the y axis.

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$unflip_mapping()`

Exchange a plot's x and y aesthetics

Returns a copy: the mapping is only read to recover the category's
column name, and the caller's plot is still wanted unswapped for
selectors and axis labels.

The layer is copied too. A ggplot2 layer is a ggproto object, which is
an environment, so assigning into `plot$layers[[i]]$mapping` wrote
through to the caller's plot: after one read a horizontal
`geom_col(aes(y = g, x = n))` was a vertical chart, for the render and
for the user. The swapped mapping goes on a child object that inherits
everything else from the layer, so the layer itself is never written.

#### Usage

    Ggplot2BarLayerProcessor$unflip_mapping(plot)

#### Arguments

- `plot`:

  The ggplot2 object.

#### Returns

A copy whose plot-level and layer-level x/y mappings are swapped.

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$needs_reordering()`

Whether the plot data must be reordered before drawing, so the emitted
order matches the drawn rects

#### Usage

    Ggplot2BarLayerProcessor$needs_reordering()

#### Returns

TRUE

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$reorder_layer_data()`

Reorder the plot data by category so the emitted rows match the drawn
rects

#### Usage

    Ggplot2BarLayerProcessor$reorder_layer_data(data, plot)

#### Arguments

- `data`:

  The data frame ggplot2 will draw from

- `plot`:

  The ggplot2 object

#### Returns

The reordered data frame

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$extract_data()`

One point per bar, read from the built plot

#### Usage

    Ggplot2BarLayerProcessor$extract_data(plot, built = NULL, panel_id = NULL)

#### Arguments

- `plot`:

  The ggplot2 object

- `built`:

  Built plot data (optional)

- `panel_id`:

  Panel ID for faceted plots (optional)

#### Returns

List of points

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$stack_rows()`

The rows each bar is drawn from, when bars are stacks

`ggplot(mtcars, aes(factor(cyl), mpg)) + geom_bar(stat = "identity")`
draws three bars, each a stack of one rect per car:
[`geom_bar()`](https://ggplot2.tidyverse.org/reference/geom_bar.html)
and
[`geom_col()`](https://ggplot2.tidyverse.org/reference/geom_bar.html)
stack the rows that share a category by default, and with nothing mapped
to `fill` the segments are drawn alike, so the page shows one bar per
category, as tall as its segments together. ggplot2 keeps one built row
per segment, which the reading took for one bar each: 32 bars, the first
three labelled with categories that belonged to other rows, the rest
with none, every value the running total of its stack.

A layer mapping `fill` is a stacked bar chart and never reaches this
processor; a layer drawn with `position = "identity"` overlaps its rows
rather than stacking them, and is left as it was.

#### Usage

    Ggplot2BarLayerProcessor$stack_rows(plot, built, panel_id = NULL)

#### Arguments

- `plot`:

  The ggplot2 object.

- `built`:

  Its
  [`ggplot_build()`](https://ggplot2.tidyverse.org/reference/ggplot_build.html)
  result.

- `panel_id`:

  Panel ID for faceted plots (optional).

#### Returns

`NULL` when every bar is one row; otherwise a list with one integer
vector per bar, in the order the bars are read (along the category
axis), holding the positions of its rows among the panel's drawn rows
(`drawn_rows()`) – which are also the positions of its rects in the
panel's rect grob, drawn in row order.

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$drawn_rows()`

The rows of a panel that ggplot2 draws a rect for

A row missing its position or extent is drawn as no rect. ggplot2 3.4.4
drops such a row while stacking ("Removed 1 rows containing missing
values
([`position_stack()`](https://ggplot2.tidyverse.org/reference/position_stack.html))");
left among the rows by a release that drops it only as it draws, it
would put every later rect of the panel one place out from the row it
was read from.

#### Usage

    Ggplot2BarLayerProcessor$drawn_rows(rows)

#### Arguments

- `rows`:

  The layer's built rows for one panel, the category in `x`.

#### Returns

The rows with a finite `x`, `ymin` and `ymax`.

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$stack_rows_of()`

`stack_rows()` on rows already read

#### Usage

    Ggplot2BarLayerProcessor$stack_rows_of(plot, rows)

#### Arguments

- `plot`:

  The ggplot2 object.

- `rows`:

  The layer's built rows for one panel, the category in `x`.

#### Returns

As `stack_rows()`.

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$collapse_stacks()`

One row per bar, from rows that stack

A bar's value is the sum of its segments, which is where the top of an
all-positive stack is drawn. ggplot2 stacks negative values down from
zero, keeping each segment's `ymin` below its `ymax`, so a segment below
zero counts negatively.

#### Usage

    Ggplot2BarLayerProcessor$collapse_stacks(rows, stacks)

#### Arguments

- `rows`:

  The layer's built rows for one panel, the category in `x`.

- `stacks`:

  The rows of each bar, from `stack_rows()`.

#### Returns

A data frame with one row per bar, in the order of `stacks`.

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$discrete_limits_at()`

The limits of a discrete category scale at bar positions

Read from the scale the layout trained (`panel_scales_x`), as the plot's
own copy of a position scale is never trained and answers `c(0, 1)` for
its limits.

#### Usage

    Ggplot2BarLayerProcessor$discrete_limits_at(built, positions, flipped = FALSE)

#### Arguments

- `built`:

  The plot's
  [`ggplot_build()`](https://ggplot2.tidyverse.org/reference/ggplot_build.html)
  result.

- `positions`:

  The bars' built positions along the category axis.

- `flipped`:

  Whether the bars are horizontal, their categories on y.

#### Returns

The limit at each position, or `NULL` when the category scale is not
discrete or a position names no limit.

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$format_x_value()`

Format an x-axis value as character.

Date / POSIXct / POSIXlt values are written by `time_text()` so that a
`Date` column emits ISO date strings ("2024-01-02") rather than the
default scale-tick labels ("Jan 02"), and a date-time keeps its time at
midnight. All other types use
[`as.character()`](https://rdrr.io/r/base/character.html). Mirrors
`Ggplot2CandlestickProcessor$format_x_value()` so candle and bar layers
from the same Date column align string-wise.

#### Usage

    Ggplot2BarLayerProcessor$format_x_value(x)

#### Arguments

- `x`:

  The value to format

#### Returns

Character vector

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$panel_x_is_discrete()`

Does this panel draw x on a discrete scale?

Only a discrete scale numbers its built positions 1..n, which is what
makes indexing the break labels with them legitimate.

#### Usage

    Ggplot2BarLayerProcessor$panel_x_is_discrete(panel_params, x_pos, panel_labels)

#### Arguments

- `panel_params`:

  This panel's entry from `built$layout$panel_params`

- `x_pos`:

  Built x positions for this panel

- `panel_labels`:

  This panel's x break labels, or NULL

#### Returns

TRUE for a discrete x scale

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$map_discrete_x()`

Label discrete built positions with this panel's breaks.

#### Usage

    Ggplot2BarLayerProcessor$map_discrete_x(x_pos, panel_labels)

#### Arguments

- `x_pos`:

  Built x positions for this panel

- `panel_labels`:

  This panel's x break labels, or NULL

#### Returns

Character vector of x labels

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$map_continuous_x()`

Recover user-facing x values for a non-discrete scale.

Built positions on a continuous, Date or datetime scale already are the
values, but a Date arrives as a day count. Matching them back to the
mapped column restores the original typing so `format_x_value()` can
emit "2024-01-02" rather than "19724". Mirrors the same recovery in
`Ggplot2LineLayerProcessor`.

#### Usage

    Ggplot2BarLayerProcessor$map_continuous_x(
      x_pos,
      plot,
      layer_index,
      built = NULL,
      axis = "x",
      panel_id = NULL
    )

#### Arguments

- `x_pos`:

  Built x positions for this panel

- `plot`:

  The ggplot object

- `layer_index`:

  Index of this layer within the plot

- `built`:

  Built plot data, whose scale names the zone a date-time is written in
  (`in_axis_zone()`); NULL writes it in the data's zone

- `axis`:

  The ggplot2 axis the bars' categories are on, `"x"` or, for horizontal
  bars, `"y"`

- `panel_id`:

  Panel ID for faceted plots (optional)

#### Returns

Character vector of x labels

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$generate_selectors()`

Selectors for the layer's rects

#### Usage

    Ggplot2BarLayerProcessor$generate_selectors(
      plot,
      gt = NULL,
      grob_id = NULL,
      panel_ctx = NULL
    )

#### Arguments

- `plot`:

  The ggplot2 object

- `gt`:

  Gtable object (optional)

- `grob_id`:

  Grob ID for faceted plots (optional)

- `panel_ctx`:

  Panel context for panel-scoped selector generation (optional)

#### Returns

List of selectors

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$rect_grob_names()`

The names of the rect grobs this layer drew

Searched in the panel the context names when there is one, and in the
plot's only panel otherwise.

#### Usage

    Ggplot2BarLayerProcessor$rect_grob_names(plot, gt = NULL, panel_ctx = NULL)

#### Arguments

- `plot`:

  The ggplot2 object

- `gt`:

  Gtable object (optional; built from `plot` when absent)

- `panel_ctx`:

  Panel context for panel-scoped selector generation (optional)

#### Returns

Character vector of rect grob names, empty when none is found

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$own_rect_names()`

The rect grob names under this layer's own slot, or under the whole
panel

A panel holds one `geom_rect.rect` grob per bar layer, so a plot that
overlays two
[`geom_col()`](https://ggplot2.tidyverse.org/reference/geom_bar.html)s –
a total behind a highlighted part is the usual reason – has two, and a
search over the panel returns both to each layer. Its selectors then
address every bar in the panel: the frontend finds twice the marks it
has points for and highlights nothing, on both layers. So the search is
scoped to the layer's own slot (see
[`find_layer_slot_grob()`](https://r.maidr.ai/reference/find_layer_slot_grob.md)):
whatever the geom drew there, a bare rect grob or a tree wrapping one,
and nothing when it drew no rects here at all. The panel-wide search
remains only for a panel whose layout the slot cannot be read from.

#### Usage

    Ggplot2BarLayerProcessor$own_rect_names(panel_grob, find_rect_names)

#### Arguments

- `panel_grob`:

  The panel grob

- `find_rect_names`:

  Function collecting every rect grob name under a grob

#### Returns

Character vector of rect grob names

------------------------------------------------------------------------

### `Ggplot2BarLayerProcessor$clone()`

The objects of this class are cloneable with this method.

#### Usage

    Ggplot2BarLayerProcessor$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.
