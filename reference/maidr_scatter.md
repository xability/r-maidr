# Give a Base R or lattice scatter plot a measurement or a category

Supply a point's original measurement when a graphical parameter such as
`cex` has been scaled for drawing. Larger values sound farther away.
Categories have distinct instruments. Page Up and Page Down move between
the whole cloud and individual groups. Press Enter to inspect nearby or
overlapping points and Space to hear the current selection again.

## Usage

``` r
maidr_scatter(plot, z = NULL, group = NULL, z_label = NULL, group_label = NULL)
```

## Arguments

- plot:

  A single call to
  [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) or
  [`points()`](https://r.maidr.ai/reference/base-r-wrappers.md), or a
  [`lattice::xyplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html)
  object with points. Wrap a Base R call when drawing it, with recording
  enabled. The expression is evaluated once.

- z:

  A numeric vector of measurements. A character vector or factor
  supplies categories instead. Missing measurements have no distance
  cue.

- group:

  Optional group names or codes, one per row. Factor levels give their
  order. For a grouped
  [`xyplot()`](https://rdrr.io/pkg/lattice/man/xyplot.html), use its
  native `groups` argument. A Base R legend can also provide group
  names.

- z_label, group_label:

  Names to announce for the measurement and category, for example
  `"Depth (m)"` and `"Station"`.

## Value

The annotated trellis object, or the Base R call's result invisibly. Use
[`save_html()`](https://r.maidr.ai/reference/save_html.md) to export the
chart.

## Details

Use vectors aligned with the original rows, including rows with missing
coordinates. For a formula with a data frame, supply the full columns,
before subsetting. Use `subscripts = TRUE` for subsetted or conditioned
lattice plots so the rows can be matched to the right panel.

When no measurement is supplied, varying point sizes can give a relative
distance cue. Use `z` to report the original values in their own units.
The helper does not forward its arguments to the drawing functions.

## Examples

``` r
# \donttest{
maidr_scatter(
  plot(mtcars$wt, mtcars$mpg, pch = 19),
  z = mtcars$hp, z_label = "Horsepower",
  group = factor(mtcars$cyl), group_label = "Cylinders"
)

if (requireNamespace("lattice", quietly = TRUE)) {
  cars <- lattice::xyplot(mpg ~ wt, mtcars, groups = factor(cyl))
  cars <- maidr_scatter(cars, z = mtcars$hp, z_label = "Horsepower")
}
# }
```
