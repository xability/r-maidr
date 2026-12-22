# The clusters a plot() or points() call is coloured or shaped by

Looks in `col`, `bg` and `pch` for a variable or element called cluster
(`km$cluster`, `df$cluster_id`, `pal[cluster]`,
`factor(pam1$clustering)`) and reads its values. Only names and `$`,
`[[` or `@` on names are evaluated, so no call the user wrote is run a
second time.

## Usage

``` r
written_clusters(call_expr, env)
```

## Arguments

- call_expr:

  The call as written

- env:

  The frame it was written in

## Value

A list of cluster vectors, named by argument, or `NULL`
