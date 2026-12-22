# The clusters of a scatter's points, where its marks keep them apart

The clusters of a scatter's points, where its marks keep them apart

## Usage

``` r
base_scatter_clusters(call, styles, rows, n)
```

## Arguments

- call:

  The recorded plot() or points() call

- styles:

  The points' styles, from `base_scatter_styles()`, already subset to
  `rows`

- rows:

  The points that are drawn

- n:

  The number of points before that subset

## Value

A list of `group` and `label`, or `NULL`
