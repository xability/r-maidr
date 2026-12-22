# Make a wrapped call from the caller's own frame

Make a wrapped call from the caller's own frame

## Usage

``` r
call_in_caller_frame(
  original_function,
  recorded_call,
  caller_env,
  drawn = NULL
)
```

## Arguments

- original_function:

  The unwrapped plotting function

- recorded_call:

  [`match.call()`](https://rdrr.io/r/base/match.call.html) captured by
  the wrapper

- caller_env:

  The wrapper's calling frame

- drawn:

  An environment the titles the retried call draws are kept in, under
  their names, or NULL to keep none

## Value

Result of the call
