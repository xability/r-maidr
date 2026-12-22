# A heat layer's data with the cluster each column and row is in

maidr.js reads `xClusters` and `yClusters` beside `x` and `y`, one name
per column and per row in the same order, neighbours of one name being
one cluster. A side with no clusters has no field.

## Usage

``` r
heat_with_clusters(data, columns = NULL, rows = NULL)
```

## Arguments

- data:

  The layer's data: `x`, `y` and `points`

- columns, rows:

  The name of the cluster each is in, in drawn order, or NULL

## Value

`data`, with the fields of the sides that have clusters
