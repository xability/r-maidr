# Build a single AxisConfig

Drops the fields that are absent, so an axis only carries what its
caller could establish. Returns a named empty list when nothing could
be: passed to
[`build_axes()`](https://r.maidr.ai/reference/build_axes.md), that drops
the axis key entirely.

## Usage

``` r
build_axis_config(
  label = NULL,
  min = NULL,
  max = NULL,
  tickStep = NULL,
  scale = NULL
)
```

## Arguments

- label:

  Axis label, or NULL

- min:

  Axis minimum, or NULL

- max:

  Axis maximum, or NULL

- tickStep:

  Distance between ticks, or NULL

- scale:

  `"log"` for a scatter's axis drawn on a logarithmic scale of any base,
  or NULL. MAIDR.js then cuts the grid evenly along the axis as it is
  drawn.

## Value

A named list (AxisConfig), possibly empty
