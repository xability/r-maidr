# Whether a formula call must be made from the caller's own frame

R's formula methods read the arguments beside the formula within `data`:
`subset` in all of them, and `cex`, `col` and the rest too in
[`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md),
[`points()`](https://r.maidr.ai/reference/base-r-wrappers.md),
[`lines()`](https://r.maidr.ai/reference/base-r-wrappers.md) and
[`text()`](https://r.maidr.ai/reference/base-r-wrappers.md). They read
them as written, which a wrapper's `...` hides from them: what they find
is a promise, evaluated where the caller is. With no such name there the
call failed and was made again (see
[`retry_call_in_caller_frame()`](https://r.maidr.ai/reference/retry_call_in_caller_frame.md)),
but a variable of the caller's with a column's name was taken in the
column's place, silently:

## Usage

``` r
reads_within_data(.function_name, .original_function, ...)
```

## Arguments

- .function_name:

  Name of the wrapped function. Dotted, as is the next, so that no
  argument of the call, `fun = max` say, matches it in part.

- .original_function:

  The unwrapped function

- ...:

  The call's arguments, passed on as promises

## Value

TRUE when the call is to be made from the caller's frame

## Details


    x <- c(9, 9, 0, 0, 9)
    d <- data.frame(x = 1:5, y = 5:1)
    plot(y ~ x, data = d, subset = x > 1) # drew rows 1, 2 and 5

So a call that gives a `subset`, or names a column of `data` in another
argument, is made from the caller's frame to begin with, and recorded as
written.

Only the arguments every such method evaluates itself are forced: the
formula and `data`, and those only once the arguments as written may
need it. One that cannot be evaluated is left for the original to
report.
