# Launch Biblioshiny with accessible charts

Runs the dashboard shipped with the installed version of bibliometrix.
MAIDR follows Plotly charts as they are drawn and updated, reads the
networks and word clouds from their widgets, and makes the reference
matching plots and PRISMA flow diagram keyboard navigable.

## Usage

``` r
maidr_biblioshiny(
  host = getOption("shiny.host", "127.0.0.1"),
  port = 3838,
  launch.browser = TRUE,
  maxUploadSize = 500,
  max.rows = Inf,
  use_cdn = FALSE
)
```

## Arguments

- host:

  IP address to listen on. Defaults to this computer only.

- port:

  TCP port. If the default port 3838 is busy, use `NULL` to let Shiny
  choose a free port.

- launch.browser:

  Whether to open a browser, or a function taking the URL of the running
  application.

- maxUploadSize:

  Maximum upload size in megabytes.

- max.rows:

  Maximum number of records accepted by Biblioshiny.

- use_cdn:

  Load MAIDR from the CDN, as in
  [`maidr_htmlwidget()`](https://r.maidr.ai/reference/maidr_htmlwidget.md).
  The default uses the bundled copy.

## Value

The value returned when the Shiny application stops.

## Details

The integration targets the two-file app in bibliometrix 5.6. The app's
own startup checks may install missing dependencies in your R library.
While the app runs, the working directory is the installed app
directory. The launcher restores your working directory when the app
stops. The installed app files and the regular
[`bibliometrix::biblioshiny()`](https://rdrr.io/pkg/bibliometrix/man/biblioshiny.html)
entry point are unchanged. Use
[`maidr_bibliometrix()`](https://r.maidr.ai/reference/maidr_bibliometrix.md)
for analysis results outside the dashboard.

## Examples

``` r
if (FALSE) { # \dontrun{
maidr_biblioshiny()
} # }
```
