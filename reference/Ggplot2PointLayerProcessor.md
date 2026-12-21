# Point Layer Processor

Processes scatter plot layers (geom_point) to extract point data and
generate selectors for individual points in the SVG structure.

## Super class

[`LayerProcessor`](https://r.maidr.ai/reference/LayerProcessor.md) -\>
`Ggplot2PointLayerProcessor`

## Methods

### Public methods

- [`Ggplot2PointLayerProcessor$process()`](#method-Ggplot2PointLayerProcessor-process)

- [`Ggplot2PointLayerProcessor$extract_axes_labels()`](#method-Ggplot2PointLayerProcessor-extract_axes_labels)

- [`Ggplot2PointLayerProcessor$extract_axis_grid_info()`](#method-Ggplot2PointLayerProcessor-extract_axis_grid_info)

- [`Ggplot2PointLayerProcessor$extract_data()`](#method-Ggplot2PointLayerProcessor-extract_data)

- [`Ggplot2PointLayerProcessor$announced_positions()`](#method-Ggplot2PointLayerProcessor-announced_positions)

- [`Ggplot2PointLayerProcessor$axis_time_format()`](#method-Ggplot2PointLayerProcessor-axis_time_format)

- [`Ggplot2PointLayerProcessor$generate_selectors()`](#method-Ggplot2PointLayerProcessor-generate_selectors)

- [`Ggplot2PointLayerProcessor$find_panel_grob()`](#method-Ggplot2PointLayerProcessor-find_panel_grob)

- [`Ggplot2PointLayerProcessor$find_children_by_type()`](#method-Ggplot2PointLayerProcessor-find_children_by_type)

- [`Ggplot2PointLayerProcessor$clone()`](#method-Ggplot2PointLayerProcessor-clone)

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
- [`LayerProcessor$needs_reordering()`](https://r.maidr.ai/reference/LayerProcessor.html#method-needs_reordering)
- [`LayerProcessor$other_geom_grob_prefixes()`](https://r.maidr.ai/reference/LayerProcessor.html#method-other_geom_grob_prefixes)
- [`LayerProcessor$reorder_layer_data()`](https://r.maidr.ai/reference/LayerProcessor.html#method-reorder_layer_data)
- [`LayerProcessor$resolve_panel_index()`](https://r.maidr.ai/reference/LayerProcessor.html#method-resolve_panel_index)
- [`LayerProcessor$set_last_result()`](https://r.maidr.ai/reference/LayerProcessor.html#method-set_last_result)
- [`LayerProcessor$swap_point_axes()`](https://r.maidr.ai/reference/LayerProcessor.html#method-swap_point_axes)
- [`LayerProcessor$unflip_columns()`](https://r.maidr.ai/reference/LayerProcessor.html#method-unflip_columns)
- [`LayerProcessor$unflip_panel_params()`](https://r.maidr.ai/reference/LayerProcessor.html#method-unflip_panel_params)

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$process()`

Process the point layer

#### Usage

    Ggplot2PointLayerProcessor$process(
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

List with data and selectors

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$extract_axes_labels()`

Extract axis information from the plot

Returns per-axis objects with label and optional grid navigation fields
(min, max, tickStep). Grid fields are only included when they can be
successfully extracted from the built plot scales.

Each label is the axis title unless the layer maps that axis itself and
another layer plots something else there (see
[`layer_axis_label()`](https://r.maidr.ai/reference/layer_axis_label.md)),
the rule every other layer follows.

#### Usage

    Ggplot2PointLayerProcessor$extract_axes_labels(
      plot,
      built = NULL,
      panel_id = NULL
    )

#### Arguments

- `plot`:

  The ggplot2 object

- `built`:

  Built plot data (optional)

- `panel_id`:

  Panel ID for faceted plots (optional)

#### Returns

List with x and y per-axis objects

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$extract_axis_grid_info()`

Extract grid navigation info (min, max, tickStep) for a single axis

Delegates to
[`axis_grid_info()`](https://r.maidr.ai/reference/axis_grid_info.md),
which is where the reading now lives: the rug processor needs the same
answer for the axis its ticks stand on, and one grid rule read two ways
is how the two would drift. Kept as a method so this class's own callers
are unchanged.

#### Usage

    Ggplot2PointLayerProcessor$extract_axis_grid_info(
      built,
      axis = "x",
      panel_id = NULL
    )

#### Arguments

- `built`:

  Built plot data

- `axis`:

  Character, either "x" or "y"

- `panel_id`:

  Panel index for faceted plots (optional, defaults to 1)

#### Returns

List with min, max, tickStep or NULL if extraction fails

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$extract_data()`

Extract data from point layer

#### Usage

    Ggplot2PointLayerProcessor$extract_data(
      plot,
      built = NULL,
      panel_id = NULL,
      mappings = NULL
    )

#### Arguments

- `plot`:

  The ggplot2 object

- `built`:

  Built plot data (optional)

- `panel_id`:

  Panel ID for faceted plots (optional)

- `mappings`:

  Source values and legend labels from `point_mappings()`

#### Returns

List of drawn points with their mapped values and categories

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$announced_positions()`

The positions one axis's points are sent at

maidr.js orders a scatter's points, finds its extremes, measures its
correlation and pitches its tones from numbers: the grammar's
`ScatterPoint` holds a number on each axis. A date, date-time or
clock-time axis sends the scale's own numbers – days since 1970, seconds
since 1970, seconds since midnight – and its format draws them
(`axis_time_format()`). Sent as strings, as they were, the points of a
scatter over dates were walked in the order of their y values, `[` and
`]` found no extreme, the correlation and the x range went, and each
tone failed. Any other axis is put back into the space the reader sees
([`untransform_positions()`](https://r.maidr.ai/reference/untransform_positions.md)).

#### Usage

    Ggplot2PointLayerProcessor$announced_positions(
      values,
      built,
      axis,
      panel_id = NULL
    )

#### Arguments

- `values`:

  The axis's built positions

- `built`:

  Built plot data

- `axis`:

  `"x"` or `"y"`

- `panel_id`:

  Panel ID for faceted plots (optional)

#### Returns

The positions to send

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$axis_time_format()`

The format a date, date-time or clock-time axis is drawn with

The kind follows the scale's transformation, `date`, `time` or `hms`,
and a date-time is drawn in the scale's time zone, as the histogram's
bins are
([`time_axis_format()`](https://r.maidr.ai/reference/time_axis_format.md)).

#### Usage

    Ggplot2PointLayerProcessor$axis_time_format(built, axis, panel_id = NULL)

#### Arguments

- `built`:

  Built plot data

- `axis`:

  `"x"` or `"y"`

- `panel_id`:

  Panel ID for faceted plots (optional)

#### Returns

An AxisFormat, or NULL for any other axis

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$generate_selectors()`

Generate selectors for point elements

#### Usage

    Ggplot2PointLayerProcessor$generate_selectors(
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

### `Ggplot2PointLayerProcessor$find_panel_grob()`

Find the panel grob this layer draws into

#### Usage

    Ggplot2PointLayerProcessor$find_panel_grob(gt, panel_ctx = NULL)

#### Arguments

- `gt`:

  The gtable to search

- `panel_ctx`:

  Panel context for patchwork leaves and facets; NULL for a single plot,
  where the panel is the cell literally named "panel"

#### Returns

The panel grob or NULL

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$find_children_by_type()`

Find children by type pattern

#### Usage

    Ggplot2PointLayerProcessor$find_children_by_type(grob, type_pattern)

#### Arguments

- `grob`:

  The grob to search

- `type_pattern`:

  Pattern to match

#### Returns

List of matching children

------------------------------------------------------------------------

### `Ggplot2PointLayerProcessor$clone()`

The objects of this class are cloneable with this method.

#### Usage

    Ggplot2PointLayerProcessor$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.
