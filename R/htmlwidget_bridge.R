#' Make an interactive chart htmlwidget accessible
#'
#' Attaches MAIDR to an interactive chart drawn by another R package, so a
#' screen reader user can explore it with the keyboard, hear it as
#' sonification, and read it as text and braille. MAIDR reads the chart in
#' the browser or, for visNetwork and wordcloud2, uses the data supplied to
#' the canvas widget in R.
#' For scatter plots, the widget also carries the original measurements
#' and category names when available.
#'
#' Supported widgets:
#' \itemize{
#'   \item \strong{plotly}: \code{plotly::plot_ly()} and
#'     \code{plotly::ggplotly()}. The scatter reader handles numeric marker
#'     plots. Other Plotly charts use MAIDR's automatic detection.
#'   \item \strong{highcharter}: \code{highcharter::highchart()},
#'     \code{highcharter::hchart()} and the stock, map and gantt variants.
#'   \item \strong{echarts4r}: \code{echarts4r::e_charts()}. The chart is
#'     switched to ECharts' SVG renderer, since MAIDR highlights the mark
#'     being read by finding it among the drawn SVG elements, and the
#'     default canvas renderer draws none.
#'   \item \strong{visNetwork}: networks supplied as nodes and edges.
#'     Follow links in either direction for undirected links, or along the
#'     arrows for directed links. Edge labels, weights and node attributes
#'     are read with the nodes. DOT and Gephi imports are unsupported.
#'   \item \strong{wordcloud2}: terms with their original positive weights,
#'     including terms too large to fit on the canvas. Both canvas widgets
#'     support keyboard exploration without individual mark highlighting.
#' }
#'
#' Which chart types each library supports is decided by its MAIDR adapter;
#' see \url{https://maidr.ai/} for the lists. A chart the adapter cannot read
#' is left as it was drawn, with a warning in the browser console.
#'
#' The widget keeps working everywhere an htmlwidget does: the RStudio
#' viewer, \code{htmlwidgets::saveWidget()}, R Markdown and Quarto documents,
#' and Shiny (\code{plotly::renderPlotly()},
#' \code{highcharter::renderHighchart()}, \code{echarts4r::renderEcharts4r()},
#' \code{visNetwork::renderVisNetwork()}, \code{wordcloud2::renderWordcloud2()}),
#' where the chart is read again each time the server re-renders it.
#'
#' Applying it twice returns the widget unchanged.
#'
#' @section Scatter plots:
#' Scatter mappings apply to Plotly, highcharter and echarts4r.
#' visNetwork and wordcloud2 reject these arguments.
#'
#' Larger measurements sound farther away. Each category has an instrument.
#' Start with all points, then use Page Up and Page Down to compare groups.
#' Press Enter to explore points at the same position one at a time.
#'
#' A numeric Plotly marker plot can use the original columns mapped to
#' colour, size or opacity. A Highcharts bubble carries its own measurement,
#' and an echarts4r scatter can use the size column before scaling. Named
#' scatter series on the same axes supply groups. If only a varying marker
#' size or opacity is available, it supplies a relative distance cue.
#'
#' Use a column reference such as `z = ~hp` to preserve the units of a
#' measurement, including when a widget groups or sorts observations.
#' Column references require the widget to retain those columns. A single
#' series also accepts vectors in the series' own order. For echarts4r,
#' `e_charts()` sorts by x unless `reorder = FALSE`. For a single
#' `plot_ly()` mapping use the original rows before the split into traces.
#' Leave in rows with missing coordinates.
#'
#' The enriched Plotly reading applies to numeric Cartesian marker plots.
#' Mixed Plotly figures, such as points with a fitted line, keep their
#' usual reading. Scatter groups and distance require maidr.js 5.2.0 or later.
#'
#' @section Fan charts in echarts4r:
#' ECharts has no series for a band: a fan chart is drawn as a median
#' `e_line()` and, for each band, an invisible line holding its lower edge
#' with an `e_area()` of its width stacked on it. Nothing in the chart says
#' which quantiles those edges are, so they are stated with
#' `percentile_bands`, and MAIDR then reads the median and its bands as one
#' percentile band layer (experimental): each position announced with its
#' median and the edges of every band, as ECharts computed them for drawing.
#' Name the median's series and each band's filled series by the `name`
#' (or `id`) ECharts knows it by -- in echarts4r, the `name` given to
#' `e_line()` and `e_area()`, or the column name when none was given. Each
#' band's `lower` and `upper` are fractions, `0.05` rather than `5`, every
#' `lower` below 0.5 and every `upper` above it, and the bands must nest.
#' Draw the fan over a category x axis, a character or factor column given
#' to `e_charts()`: over a numeric x axis ECharts stacks each series on the
#' x values rather than the y, so neither the picture nor the reading is a
#' band. A width series stacks on a negative lower edge only under
#' `stackStrategy = "all"`.
#'
#' The option is read by maidr.js 4.15.0 and later, the version bundled with
#' this package. With `use_cdn = TRUE` and a `maidr.cdn_version` pinned below
#' 4.15.0, `percentile_bands` is checked and then ignored with a warning, and
#' the series read as they would be without it.
#'
#' @param widget An htmlwidget created by plotly, highcharter, echarts4r,
#'   visNetwork or wordcloud2.
#' @param use_cdn Logical. Where the MAIDR scripts are loaded from:
#'   \itemize{
#'     \item \code{FALSE} (default): the copy bundled with this package,
#'       which works offline and makes no network request.
#'     \item \code{TRUE}: the jsDelivr CDN, which loads the latest published
#'       MAIDR unless \code{maidr.cdn_version} pins one; see
#'       \code{?"maidr-options"}.
#'   }
#'   Scatter groups and distance are read by maidr.js 5.2.0 and later. With
#'   \code{use_cdn = TRUE} and a \code{maidr.cdn_version} pinned below
#'   5.2.0 the scatter is read as it was before, with no groups to compare
#'   and no distance; a warning says so only when \code{z}, \code{group}
#'   or one of their labels was supplied.
#' @param percentile_bands echarts4r only. The fan charts the chart draws,
#'   each read as one percentile band layer; see "Fan charts in echarts4r"
#'   below. A list of fans, or a single fan, each a list with:
#'   \itemize{
#'     \item \code{median}: the name of the median's line series.
#'     \item \code{bands}: a data frame with columns \code{series},
#'       \code{lower} and \code{upper}, or a list of lists with those
#'       elements, one per band: the name of the band's filled series and
#'       the quantiles of its lower and upper edges, as fractions.
#'     \item \code{title}, \code{name} (optional): the layer's title and
#'       name, in place of the ones read from the chart.
#'   }
#'   \code{NULL} (default) declares none.
#' @param hover_mode highcharter and echarts4r only. How the pointer moves
#'   the reader through the chart: \code{"pointermove"}, \code{"click"} or
#'   \code{"off"}, as in \code{\link{show}()}, written into the chart MAIDR
#'   reads once it has been drawn. \code{NULL} (default) takes
#'   \code{getOption("maidr.hover_mode")}, and when that is unset writes
#'   nothing, so maidr.js uses the reader's own setting. A plotly chart is
#'   read by the MAIDR core itself, which takes no hover mode from R: an
#'   explicit \code{hover_mode} is refused for one, and the option is not
#'   applied to it. The two canvas widgets have no individual marks for
#'   pointer navigation and also refuse an explicit \code{hover_mode}.
#' @param z Optional numeric scatter measurement. A character vector or a
#'   factor supplies categories. Can also name one column with `~column`.
#' @param group Optional category vector or `~column` for scatter points.
#' @param z_label,group_label Optional names to announce for the measurement
#'   and category, such as `"Horsepower"` and `"Cylinders"`.
#' @return The widget, with MAIDR attached. Print it, return it from a
#'   Shiny render function, or save it as you would the original.
#' @examples
#' if (requireNamespace("plotly", quietly = TRUE)) {
#'   w <- plotly::plot_ly(
#'     x = c("Mon", "Tue", "Wed"), y = c(20, 14, 23), type = "bar"
#'   )
#'   w <- maidr_htmlwidget(w)
#' }
#' \dontrun{
#' # Pipe-friendly
#' plotly::plot_ly(mtcars, x = ~wt, y = ~mpg, type = "scatter", mode = "markers") |>
#'   maidr_htmlwidget(z = ~hp, group = ~cyl,
#'                    z_label = "Horsepower", group_label = "Cylinders")
#'
#' library(echarts4r)
#' mtcars |>
#'   e_charts(wt) |>
#'   e_scatter(mpg, hp) |>
#'   maidr_htmlwidget(group = ~cyl, z_label = "Horsepower")
#'
#' # A fan chart: a median and a 90% band drawn as a stacked area
#' fan <- data.frame(
#'   week = paste("Week", 1:8),
#'   median = c(10, 12, 13, 15, 16, 18, 19, 21),
#'   lower = c(8, 9, 9, 10, 10, 11, 11, 12)
#' )
#' fan$width <- 2 * (fan$median - fan$lower)
#' fan |>
#'   e_charts(week) |>
#'   e_line(median, name = "Median") |>
#'   e_line(lower, stack = "band", name = "lower", symbol = "none",
#'          lineStyle = list(opacity = 0)) |>
#'   e_area(width, stack = "band", name = "90% interval", symbol = "none") |>
#'   maidr_htmlwidget(
#'     percentile_bands = list(
#'       median = "Median",
#'       bands = data.frame(series = "90% interval", lower = 0.05, upper = 0.95)
#'     )
#'   )
#' }
#' @export
maidr_htmlwidget <- function(widget, use_cdn = FALSE, percentile_bands = NULL,
                             hover_mode = NULL, z = NULL, group = NULL,
                             z_label = NULL, group_label = NULL) {
  adapter <- maidr_htmlwidget_adapter(widget)

  if (!is.logical(use_cdn) || length(use_cdn) != 1L || is.na(use_cdn)) {
    stop("`use_cdn` must be TRUE or FALSE.", call. = FALSE)
  }

  # Plotly still uses automatic binding for charts outside the scatter path.
  # The two canvas widgets have no individual marks to hover over.
  check_hover_mode(hover_mode)
  canvas <- adapter %in% c("visNetwork", "wordcloud2")
  if (canvas && (!is.null(z) || !is.null(group) ||
                 !is.null(z_label) || !is.null(group_label))) {
    stop("Scatter mappings are not supported for visNetwork or wordcloud2.",
         call. = FALSE)
  }
  if (identical(adapter, "plotly") || canvas) {
    if (!is.null(hover_mode)) {
      stop(
        "`hover_mode` is read only for a highcharter or echarts4r widget: ",
        if (canvas) "the chart is drawn on a canvas." else "MAIDR reads a plotly chart by itself.",
        call. = FALSE
      )
    }
  } else {
    hover_mode <- resolve_hover_mode(hover_mode)
  }

  options <- list()
  if (!is.null(percentile_bands)) {
    if (!identical(adapter, "echarts")) {
      stop(
        "`percentile_bands` is read only for an echarts4r widget.",
        call. = FALSE
      )
    }
    fans <- validate_percentile_bands(percentile_bands)
    warn_unknown_echarts_series(widget, fans)
    if (echarts_percentile_bands_available(use_cdn)) {
      options$percentileBands <- fans
    } else {
      warning(
        "`percentile_bands` needs maidr.js ", ECHARTS_PERCENTILE_BANDS_VERSION,
        " or later, and this widget loads ",
        maidr_widget_version(use_cdn), "; it is ignored, and the series are ",
        "read as they would be without it. Use `use_cdn = FALSE` for the ",
        "bundled maidr.js, or a `maidr.cdn_version` of ",
        ECHARTS_PERCENTILE_BANDS_VERSION, " or later.",
        call. = FALSE
      )
    }
  }

  already_bound <- vapply(
    widget$dependencies,
    function(dep) identical(dep$name, "maidr"),
    logical(1)
  )
  if (any(already_bound)) {
    return(widget)
  }

  if (identical(adapter, "echarts")) {
    widget$x$renderer <- "svg"
  }
  if (identical(adapter, "wordcloud2")) {
    # wordcloud2 0.2.1 appends this debug hook. The undeclared 'iii'
    # throws before htmlwidgets can run any following hook, including
    # MAIDR's. Keep all other hooks, including the author's own.
    debug <- "function(el,x){console.log(123);if(!iii){window.location.reload();iii=False;}}"
    widget$jsHooks$render <- Filter(function(hook) {
      !identical(gsub("[[:space:]]", "", hook$code), debug)
    }, widget$jsHooks$render)
  }

  deps <- maidr_html_dependencies(use_cdn = use_cdn)
  if (adapter %in% c("highcharts", "echarts")) {
    deps <- c(deps, list(maidr_adapter_dependency(adapter, use_cdn = use_cdn)))
  } else if (canvas) {
    # A percentage-width network measures its parent. The tab stop's
    # default fit-content width otherwise collapses around an empty canvas.
    deps <- c(deps, list(maidr_head_dependency("maidr-canvas-layout", "<style>
figure[id^='maidr-figure-canvas-'] > div[tabindex]:has(.maidr-canvas-fluid) {
  width: 100% !important;
}
figure[id^='maidr-figure-canvas-'] .wordcloud2 canvas { max-width: 100%; }
</style>")))
  }
  data <- list(adapter = adapter)
  version <- maidr_widget_version(use_cdn)
  if (canvas) {
    data$chart <- canvas_widget_schema(adapter, widget)
  } else if (identical(version, MAIDR_CDN_LATEST_TAG) ||
      !maidr_is_older_than_bundled(version, "5.2.0")) {
    scatter <- widget_scatter_settings(widget, adapter, z, group, z_label, group_label)
    if (adapter == "plotly" && !is.null(widget$preRenderHook) &&
        requireNamespace("plotly", quietly = TRUE) &&
        identical(widget$preRenderHook, plotly::plotly_build)) {
      widget$preRenderHook <- widget_scatter_prerender
    } else if (adapter == "plotly") {
      scatter <- utils::modifyList(scatter, widget_scatter_arrays(scatter))
    }
    data$scatter <- scatter
    deps <- c(deps, list(widget_scatter_dependency()))
  } else if (!is.null(z) || !is.null(group) || !is.null(z_label) || !is.null(group_label)) {
    warning("Scatter mappings need maidr.js 5.2.0 or later. Use the bundled version ",
            "or update the CDN version. The mappings were ignored.", call. = FALSE)
  }
  widget$dependencies <- c(widget$dependencies, deps)
  if (length(options) > 0L) {
    data$options <- options
  }
  if (!is.null(hover_mode)) {
    data$hoverMode <- hover_mode
  }
  htmlwidgets::onRender(widget, MAIDR_HTMLWIDGET_BIND_JS, data = data)
}

# The first maidr.js whose ECharts adapter reads `percentileBands`
# (xability/maidr#1369, first released in 4.15.0).
ECHARTS_PERCENTILE_BANDS_VERSION <- "4.15.0"

#' The maidr.js version a widget loads
#'
#' @param use_cdn Logical, as in [maidr_htmlwidget()].
#' @return The bundled `MAIDR_VERSION`, or the version CDN documents load,
#'   which may be `"latest"`
#' @keywords internal
maidr_widget_version <- function(use_cdn) {
  if (isTRUE(use_cdn)) maidr_cdn_version() else MAIDR_VERSION
}

#' Whether the maidr.js a widget loads reads ECharts' `percentileBands`
#'
#' The option shipped in the ECharts adapter of maidr.js 4.15.0, the version
#' bundled with this package, so only a `maidr.cdn_version` pinned below it
#' loads a maidr.js without it. An older maidr.js ignores an option it does
#' not know, so emitting it would do no harm, but nothing would be read
#' either and the author would never learn why; the option is therefore
#' dropped with a warning on the R side instead, as the `*_trace_available()`
#' checks drop a trace the bundle cannot build.
#'
#' @param use_cdn Logical, as in [maidr_htmlwidget()].
#' @return TRUE when the loaded maidr.js reads the option
#' @keywords internal
echarts_percentile_bands_available <- function(use_cdn = FALSE) {
  version <- maidr_widget_version(use_cdn)
  if (identical(version, MAIDR_CDN_LATEST_TAG)) {
    return(TRUE)
  }
  !maidr_is_older_than_bundled(version, ECHARTS_PERCENTILE_BANDS_VERSION)
}

#' Check the fan charts declared for an echarts4r widget
#'
#' The rules are the ones maidr.js's own validator applies
#' (`isValidBands()` in its trace declarations), checked here so that a
#' mistake is an error in R, where the author is, rather than a warning in
#' a browser console nobody opens: a median named by a non-empty string, at
#' least one band, each naming a series with a `lower` level from 0 to below
#' 0.5 and an `upper` one above 0.5 to 1, fractions rather than percentages,
#' and the bands nested, each strictly inside the next wider one.
#'
#' @param percentile_bands A fan -- a list with `median` and `bands` -- or a
#'   list of them.
#' @return A list of fans, each a list of `median`, `bands` (a list of
#'   `list(series, lower, upper)`) and, when given, `title` and `name`, in
#'   the shape maidr.js reads once serialised.
#' @keywords internal
validate_percentile_bands <- function(percentile_bands) {
  if (!is.list(percentile_bands) || is.data.frame(percentile_bands) ||
      length(percentile_bands) == 0L) {
    stop(
      "`percentile_bands` must be a list of fans, each a list of `median` ",
      "and `bands`.",
      call. = FALSE
    )
  }
  if ("median" %in% names(percentile_bands)) {
    percentile_bands <- list(percentile_bands)
  }
  lapply(seq_along(percentile_bands), function(i) {
    validate_percentile_fan(percentile_bands[[i]], sprintf("`percentile_bands[[%d]]`", i))
  })
}

#' Check one fan of `percentile_bands`
#'
#' @param fan A list with `median`, `bands` and optionally `title`, `name`
#' @param where How the fan is named in an error
#' @return The fan, normalised
#' @keywords internal
validate_percentile_fan <- function(fan, where) {
  fail <- function(...) stop(where, " ", ..., call. = FALSE)

  if (!is.list(fan) || is.data.frame(fan) || is.null(names(fan))) {
    fail("must be a list of `median` and `bands`.")
  }
  unknown <- setdiff(names(fan), c("median", "bands", "title", "name"))
  if (length(unknown) > 0L) {
    fail(
      "has unknown element(s) ", paste0("`", unknown, "`", collapse = ", "),
      "; expected `median`, `bands`, `title` and `name`."
    )
  }
  if (!is_band_text(fan$median)) {
    fail("must name its median series in `median`, a non-empty string.")
  }
  for (key in c("title", "name")) {
    if (!is.null(fan[[key]]) && !is_band_text(fan[[key]])) {
      fail("has a `", key, "` that is not a non-empty string.")
    }
  }

  bands <- percentile_band_rows(fan$bands, fail)
  bands <- lapply(seq_along(bands), function(j) {
    validate_percentile_band(bands[[j]], sprintf("`bands[[%d]]`", j), fail)
  })
  check_bands_nest(bands, fail)

  normalised <- list(median = fan$median, bands = bands)
  if (!is.null(fan$title)) normalised$title <- fan$title
  if (!is.null(fan$name)) normalised$name <- fan$name
  normalised
}

#' Whether a value is one non-empty string
#'
#' @param value Anything
#' @return TRUE for a single, non-missing, non-empty string
#' @keywords internal
is_band_text <- function(value) {
  is.character(value) && length(value) == 1L && !is.na(value) && nzchar(value)
}

#' A fan's bands as a list, one entry per band
#'
#' @param bands A data frame with `series`, `lower` and `upper` columns, or a
#'   list of lists
#' @param fail Raises an error located on the fan
#' @return A non-empty list
#' @keywords internal
percentile_band_rows <- function(bands, fail) {
  if (is.data.frame(bands)) {
    missing_cols <- setdiff(c("series", "lower", "upper"), names(bands))
    if (length(missing_cols) > 0L) {
      fail(
        "`bands` lacks the column(s) ",
        paste0("`", missing_cols, "`", collapse = ", "), "."
      )
    }
    bands <- lapply(seq_len(nrow(bands)), function(row) {
      list(
        series = as.character(bands$series[[row]]),
        lower = bands$lower[[row]],
        upper = bands$upper[[row]]
      )
    })
  }
  if (!is.list(bands) || length(bands) == 0L) {
    fail(
      "must list at least one band in `bands`, each with `series`, ",
      "`lower` and `upper`."
    )
  }
  bands
}

#' Check one band of a fan
#'
#' @param band A list of `series`, `lower` and `upper`
#' @param at How the band is named in an error
#' @param fail Raises an error located on the fan
#' @return The band, its levels as numbers
#' @keywords internal
validate_percentile_band <- function(band, at, fail) {
  if (!is.list(band) || is.null(names(band))) {
    fail(at, " must be a list of `series`, `lower` and `upper`.")
  }
  unknown <- setdiff(names(band), c("series", "lower", "upper"))
  if (length(unknown) > 0L) {
    fail(at, " has unknown element(s) ", paste0("`", unknown, "`", collapse = ", "), ".")
  }
  if (!is_band_text(band$series)) {
    fail(at, " must name its filled series in `series`, a non-empty string.")
  }
  level <- function(value, from, to) {
    is.numeric(value) && length(value) == 1L && is.finite(value) &&
      value >= from && value <= to
  }
  usable <- level(band$lower, 0, 0.5) && band$lower < 0.5 &&
    level(band$upper, 0.5, 1) && band$upper > 0.5
  if (!usable) {
    fail(
      at, " has levels ", format(band$lower), " and ", format(band$upper),
      "; expected a `lower` from 0 to below 0.5 and an `upper` above 0.5 ",
      "to 1, as fractions (0.05, not 5)."
    )
  }
  list(
    series = band$series,
    lower = as.numeric(band$lower),
    upper = as.numeric(band$upper)
  )
}

#' Check that a fan's bands nest, each strictly inside the next wider one
#'
#' @param bands Checked bands, from [validate_percentile_band()]
#' @param fail Raises an error located on the fan
#' @return NULL, invisibly
#' @keywords internal
check_bands_nest <- function(bands, fail) {
  lowers <- vapply(bands, function(band) band$lower, numeric(1))
  outermost_first <- bands[order(lowers)]
  for (k in seq_along(outermost_first)[-1L]) {
    outer <- outermost_first[[k - 1L]]
    inner <- outermost_first[[k]]
    if (!(inner$lower > outer$lower && inner$upper < outer$upper)) {
      fail(
        "has bands \"", outer$series, "\" and \"", inner$series,
        "\" that do not nest; each band must lie strictly inside the next ",
        "wider one."
      )
    }
  }
  invisible(NULL)
}

#' Warn about fan series the echarts4r widget does not draw
#'
#' maidr.js reports a series it cannot find in the browser console, where an
#' R author is unlikely to look, so a name that matches none of the widget's
#' series names or ids is said here too. Only a widget whose series are in
#' its options (`x$opts$series`) is checked; a name may still match a series
#' added later, as a Shiny proxy adds them, so this warns rather than stops.
#'
#' @param widget The echarts4r widget
#' @param fans Fans from [validate_percentile_bands()]
#' @return NULL, invisibly
#' @keywords internal
warn_unknown_echarts_series <- function(widget, fans) {
  series <- widget$x$opts$series
  if (!is.list(series) || length(series) == 0L) {
    return(invisible(NULL))
  }
  known <- unlist(lapply(series, function(s) {
    if (is.list(s)) c(s$name, s$id) else NULL
  }), use.names = FALSE)
  known <- as.character(known)

  wanted <- unique(unlist(lapply(fans, function(fan) {
    c(fan$median, vapply(fan$bands, function(band) band$series, character(1)))
  }), use.names = FALSE))
  missing_names <- setdiff(wanted, known)
  if (length(missing_names) > 0L) {
    warning(
      "`percentile_bands` names ",
      paste0("\"", missing_names, "\"", collapse = ", "),
      ", which the chart has no series of; series are named by the `name` ",
      "given to e_line() or e_area(), or their column. The chart has ",
      paste0("\"", unique(known), "\"", collapse = ", "), ".",
      call. = FALSE
    )
  }
  invisible(NULL)
}

#' Which MAIDR adapter reads a widget
#'
#' @param widget The object passed to [maidr_htmlwidget()].
#' @return `"plotly"`, `"highcharts"`, `"echarts"`, `"visNetwork"` or `"wordcloud2"`.
#' @keywords internal
maidr_htmlwidget_adapter <- function(widget) {
  if (!inherits(widget, "htmlwidget")) {
    stop(
      "`widget` must be an htmlwidget from plotly, highcharter or echarts4r, ",
      "or a visNetwork or wordcloud2 widget. ",
      "For a ggplot2, lattice or Base R plot, use maidr::show() instead.",
      call. = FALSE
    )
  }

  if (inherits(widget, "plotly")) {
    return("plotly")
  }
  if (inherits(widget, "highchart")) {
    return("highcharts")
  }
  if (inherits(widget, "echarts4r")) {
    return("echarts")
  }
  if (inherits(widget, "visNetwork")) {
    return("visNetwork")
  }
  if (inherits(widget, "wordcloud2")) {
    return("wordcloud2")
  }

  stop(
    sprintf(
      paste0("maidr cannot read a `%s` htmlwidget. Supported: plotly, highcharter, ",
             "echarts4r, visNetwork and wordcloud2."),
      class(widget)[[1]]
    ),
    call. = FALSE
  )
}

#' The dependency carrying a MAIDR chart-library adapter
#'
#' The adapters are UMD bundles published beside `maidr.js` -- `highcharts.js`
#' defines `window.maidrHighcharts`, `echarts.js` defines
#' `window.maidrECharts` -- and are bundled in the same directory, so the
#' local and CDN copies are always the same release as the core they run
#' against. Only the adapter's own file is declared (`all_files = FALSE`): the
#' directory also holds the multi-megabyte core, which the `maidr`
#' dependency already copies.
#'
#' @param adapter `"highcharts"` or `"echarts"`.
#' @param use_cdn Logical, as in [maidr_htmlwidget()].
#' @return A single htmltools::htmlDependency()
#' @keywords internal
maidr_adapter_dependency <- function(adapter, use_cdn = FALSE) {
  script <- paste0(adapter, ".js")
  if (isTRUE(use_cdn)) {
    return(htmltools::htmlDependency(
      name = paste0("maidr-", adapter),
      version = MAIDR_VERSION,
      src = c(href = maidr_cdn_url()),
      script = script
    ))
  }
  htmltools::htmlDependency(
    name = paste0("maidr-", adapter),
    version = MAIDR_VERSION,
    package = "maidr",
    src = sprintf("htmlwidgets/lib/maidr-%s", MAIDR_VERSION),
    script = script,
    all_files = FALSE
  )
}

# Runs after each render of the widget (htmlwidgets calls `onRender` hooks
# after every `renderValue`, so a Shiny re-render reads the new chart).
#
# Numeric Plotly scatters with extra point data claim their own graph div
# before the core scan. Other figures retain the core's automatic binding.
#
# An echarts4r widget's adapter options (`percentileBands`, from
# `maidr_htmlwidget(percentile_bands = )`) arrive as `data.options`, and are
# handed to `createMaidrFromEChart()` as its third argument.
#
# A hover mode (`maidr_htmlwidget(hover_mode = )`, or the `maidr.hover_mode`
# option) arrives as `data.hoverMode` and is written into the top level of
# the schema the adapter built, as `with_hover_mode()` writes it for a chart
# drawn in R, before the schema is handed over.
#
# The payload is handed to MAIDR through the `maidr:bindchart` event, which
# `maidr.js` listens for from the moment it loads, and the `maidr-data`
# attribute it reads is removed again once it has. Left in place, it would be
# found by the page scan `maidr.js` runs at DOMContentLoaded, which initialises
# the chart a second time and, finding a bound chart, skips the automatic
# detection that makes a plotly widget on the same page accessible.
MAIDR_HTMLWIDGET_BIND_JS <- "function (el, x, data) {
  function warn(message) {
    if (window.console) {
      console.warn('maidr: ' + message + '; the chart is left as drawn.');
    }
  }

  function bind(target, maidr) {
    if (data.hoverMode) {
      maidr.hoverMode = data.hoverMode;
    }
    target.setAttribute('maidr-data', JSON.stringify(maidr));
    target.dispatchEvent(
      new CustomEvent('maidr:bindchart', { bubbles: true, detail: maidr })
    );
    target.removeAttribute('maidr-data');
  }

  var scatter = data.scatter && window.maidrWidgetScatter;
  if (data.adapter === 'plotly') {
    if (scatter) {
      scatter.plotly(el, data, bind);
      return;
    }
    el.removeAttribute('data-maidr-auto');
    return;
  }

  if (data.adapter === 'visNetwork' || data.adapter === 'wordcloud2') {
    // Shiny bypasses onRender for a null value, a failed output or a
    // removed modal. Release the old reading in those cases only.
    var output = window.Shiny && window.jQuery && window.jQuery(el);
    function release() {
      if (output) output.off('.maidrCanvas');
      document.dispatchEvent(new CustomEvent('maidr:unbindchart', { detail: el }));
      el.removeAttribute('data-maidr-value');
    }
    // Bind the containing widget. wordcloud2 needs its canvas to stay
    // the first child, and visNetwork replaces its children on redraw.
    if (!data.chart) {
      release();
      warn('no readable ' + data.adapter + ' data');
      return;
    }
    if (output) {
      output.off('.maidrCanvas').on(
        'shiny:value.maidrCanvas shiny:error.maidrCanvas shiny:unbound.maidrCanvas',
        function (event) {
          if (event.target !== el) return;
          if (event.type === 'shiny:value' && event.value && event.value.x != null) return;
          release();
        }
      );
    }
    var reading = data.chart;
    reading.id = 'canvas-' + el.id;
    reading.live = !!window.Shiny;
    el.classList.toggle('maidr-canvas-fluid', !el.style.width || /%$/.test(el.style.width));
    var figure = document.getElementById('maidr-figure-' + reading.id);
    if (figure && figure.contains(el) && window.maidrLive &&
        window.maidrLive.setData && window.maidrLive.setData(reading)) {
      return;
    }
    bind(el, reading);
    return;
  }

  function attach(source, read) {
    var original = read();
    if (!scatter) {
      bind(el, original);
      return;
    }
    var enrich = scatter[data.adapter];
    var schema = enrich(el, source, original, data.scatter);
    var hasPoints = schema.subplots.some(function (row) {
      return row.some(function (panel) {
        return panel.layers.some(function (layer) { return layer.type === 'point'; });
      });
    });
    if (hasPoints && scatter.follow) {
      schema.live = true;
      var mounted = true;
      scatter.follow(el, source, data.adapter, function (visible) {
        if (!visible) {
          document.dispatchEvent(new CustomEvent('maidr:unbindchart', { detail: el }));
          mounted = false;
          return;
        }
        try {
          var update = enrich(el, source, read(), data.scatter);
          update.id = schema.id;
          update.live = true;
          if (data.hoverMode) update.hoverMode = data.hoverMode;
          if (!mounted || !window.maidrLive || !window.maidrLive.setData(update)) bind(el, update);
          mounted = true;
        } catch (e) {
          warn('could not refresh this scatter (' + e.message + ')');
        }
      });
    }
    bind(el, schema);
  }

  if (data.adapter === 'highcharts') {
    if (!window.Highcharts || !window.maidrHighcharts) {
      warn('the Highcharts adapter did not load');
      return;
    }
    var charts = (window.Highcharts.charts || []).filter(function (c) {
      return c && c.renderTo === el;
    });
    var chart = charts[charts.length - 1];
    if (!chart) {
      warn('no Highcharts chart was drawn into #' + el.id);
      return;
    }
    try {
      attach(chart, function () {
        return window.maidrHighcharts.highchartsToMaidr(chart, { id: el.id });
      });
    } catch (e) {
      warn('the Highcharts chart could not be read (' + e.message + ')');
    }
    return;
  }

  if (data.adapter === 'echarts') {
    var instance = window.echarts && window.echarts.getInstanceByDom(el);
    if (!instance || !window.maidrECharts) {
      warn('the ECharts adapter did not load');
      return;
    }
    // With animation disabled, ECharts can finish before onRender runs.
    // Adopt that drawing too, without attaching twice on the next frame.
    var done = false;
    function once() {
      if (done || instance.isDisposed()) return;
      done = true;
      instance.off('finished', once);
      try {
        attach(instance, function () {
          return window.maidrECharts.createMaidrFromEChart(instance, el, data.options || {});
        });
      } catch (e) {
        warn('the ECharts chart could not be read (' + e.message + ')');
      }
    }
    instance.on('finished', once);
    window.requestAnimationFrame(function () {
      // `animation.isFinished()` is ECharts' own, not its public API. If a
      // release drops it, the `finished` event above still reads the chart.
      try {
        if (!done && !instance.isDisposed() && instance.getZr().animation.isFinished()) once();
      } catch (e) {}
    });
  }
}"
