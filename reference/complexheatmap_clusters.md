# The cluster each row or column of a ComplexHeatmap is drawn in: its slice

A slice is called what is written beside it, its own title, and else –
`row_title = NULL`, or one title for all the slices – what the split
calls it: the level of `row_split`, the number of the `row_km` cluster
or of the piece of a cut dendrogram, or, of a split by several
variables, their levels joined by commas, as 'ComplexHeatmap' joins
them. A name more than one slice has is numbered, `"a (2)"`, so two
neighbouring slices are never read as one.

## Usage

``` r
complexheatmap_clusters(capture, side)
```

## Arguments

- capture:

  The capture, from
  [`complexheatmap_capture()`](https://r.maidr.ai/reference/complexheatmap_capture.md),
  its `heatmap` the one read

- side:

  `"row"` or `"column"`

## Value

Character vector, one name per row (top first) or column drawn, or NULL
when the side is a single slice

## Details

In a list the slices are shared along one side, the rows of a horizontal
list and the columns of a vertical one, and only the main heat map
records their titles and split, so they are read from it.
