# The cluster each row or column of a pheatmap is drawn in

pheatmap draws a cluster as a run of rows or columns between two gaps:
those `cutree_rows` and `cutree_cols` cut the tree into, or those
`gaps_row` and `gaps_col` place in a side that is not clustered. The
gaps are read from where the cells are drawn – neighbours lie one cell
apart, and 4 big points more for each gap between them – so they are
found whichever function drew the chart. pheatmap names no cluster; they
are numbered in drawn order.

## Usage

``` r
pheatmap_clusters(plot, gt, side)
```

## Arguments

- plot:

  The pheatmap object

- gt:

  The gtable

- side:

  `"row"` or `"col"`

## Value

Character vector, one name per row (top first) or column drawn, or NULL
when the side has no gaps

## Details

With `kmeans_k` each row is a cluster's centre already, and the rows
have no clusters here.
