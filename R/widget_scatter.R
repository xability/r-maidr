# One file shared by all three readers and a small adapter for each render
# path. Keep these outside the directory replaced by a maidr.js upgrade.
widget_scatter_dependency <- function() {
  htmltools::htmlDependency(
    name = "maidr-widget-scatter", version = "1.0.0", package = "maidr",
    src = "maidr-scatter", script = c("common.js", "series.js", "plotly.js"),
    all_files = FALSE
  )
}

# Formulas name columns. Evaluating an expression against already sorted,
# scaled, or split data would give it a different meaning in each widget.
widget_scatter_column <- function(value) {
  if (!inherits(value, "formula")) return(NULL)
  if (length(value) != 2L || !is.symbol(value[[2L]])) {
    stop("Use a single column such as ~hp for a scatter mapping.", call. = FALSE)
  }
  as.character(value[[2L]])
}

widget_scatter_values <- function(z, group, z_label, group_label, column) {
  z_name <- widget_scatter_column(z)
  group_name <- widget_scatter_column(group)
  if (!is.null(z_name)) z <- column(z_name)
  if (!is.null(group_name)) group <- column(group_name)
  z_label <- z_label %||% z_name
  group_label <- group_label %||% group_name

  if (is.character(z) || is.factor(z)) {
    if (!is.null(group)) stop("Supply only one category in z or group.", call. = FALSE)
    group <- z
    group_label <- group_label %||% z_label
    z <- z_label <- NULL
  }
  if (!is.null(z) && (!is.numeric(z) || !is.null(dim(z)) || !length(z))) {
    stop("z must be a numeric vector, a factor or a character vector.", call. = FALSE)
  }
  if (!is.null(group) && (!is.atomic(group) || !is.null(dim(group)) || !length(group))) {
    stop("group must be a vector of categories.", call. = FALSE)
  }
  if (!is.null(z) && !is.null(group) && length(z) != length(group)) {
    stop("Supply one value per scatter row for both z and group.", call. = FALSE)
  }
  out <- list()
  if (!is.null(z)) out$z <- as.numeric(z)
  if (!is.null(group)) {
    out$group <- as.character(group)
    if (is.factor(group)) out$levels <- as.list(levels(group))
    if (is.numeric(group)) out$levels <- as.list(as.character(sort(unique(group))))
  }
  out$zLabel <- z_label
  out$groupLabel <- group_label
  out
}

# Retain array shape even for a single point, a single series and missing
# measurements. A named vector otherwise becomes an object in htmlwidgets.
widget_scatter_arrays <- function(values) {
  out <- list()
  if (!is.null(values[["z"]])) out$z <- as.list(unname(values[["z"]]))
  if (!is.null(values[["group"]])) out$group <- as.list(unname(values[["group"]]))
  out
}

widget_scatter_missing <- function(name) {
  stop("Cannot match column '", name, "' to the scatter points.", call. = FALSE)
}

# ECharts sorts rows by x by default, and highcharter can split them into
# several series. Resolve each column where its series actually stores it.
widget_series_scatter <- function(widget, adapter, z, group, z_label, group_label) {
  if (is.null(z) && is.null(group)) {
    return(widget_scatter_values(NULL, NULL, z_label, group_label, NULL))
  }
  high <- identical(adapter, "highcharts")
  opts <- if (high) widget$x$hc_opts else widget$x$opts
  series <- opts$series
  indices <- which(vapply(series, function(s) {
    is.list(s) && isTRUE((s$type %||% opts$chart$type) %in% c("scatter", "bubble"))
  }, logical(1)))
  if (!length(indices)) stop("No scatter or bubble series in this widget.", call. = FALSE)
  if (length(indices) > 1L && any(vapply(list(z, group), function(x) {
    !is.null(x) && !inherits(x, "formula")
  }, logical(1)))) {
    stop("For multiple series, name the source column with a formula such as ~hp.",
         call. = FALSE)
  }
  traces <- vector("list", length(series))
  levels <- character()
  for (index in indices) {
    s <- series[[index]]
    points <- s$data
    column <- function(name) {
      if (high) {
        if (is.data.frame(points) && name %in% names(points)) return(points[[name]])
        cells <- lapply(points, function(p) if (is.list(p)) p[[name]])
        if (!length(cells) || any(lengths(cells) != 1L)) widget_scatter_missing(name)
        return(do.call(c, unname(cells)))
      }
      frames <- widget$x$data
      frame <- if (length(frames) == 1L) {
        frames[[1L]]
      } else if (length(s$name) == 1L) {
        frames[[as.character(s$name)]]
      }
      if (!is.data.frame(frame) || !name %in% names(frame) || nrow(frame) != length(points)) {
        widget_scatter_missing(name)
      }
      frame[[name]]
    }
    values <- widget_scatter_values(z, group, z_label, group_label, column)
    traces[[index]] <- widget_scatter_arrays(values)
    if (any(lengths(traces[[index]]) != NROW(points))) {
      stop("Supply one value per source scatter row.", call. = FALSE)
    }
    levels <- union(levels, unlist(values$levels, use.names = FALSE))
  }
  out <- list(traces = traces)
  if (length(levels)) out$levels <- as.list(levels)
  out$zLabel <- values$zLabel
  out$groupLabel <- values$groupLabel
  out
}

# Plotly applies its scales, drops missing coordinates and splits into
# traces at print time. Run its build once, at the same point in the
# htmlwidgets lifecycle, and update only our own render hook.
widget_scatter_prerender <- function(widget) {
  hooks <- widget$jsHooks$render
  index <- which(vapply(hooks, function(h) identical(h$code, MAIDR_HTMLWIDGET_BIND_JS),
                        logical(1)))[1L]
  if (is.na(index)) return(plotly::plotly_build(widget))
  prepared <- widget_plotly_scatter(widget, hooks[[index]]$data$scatter)
  widget <- prepared$widget
  scatter <- prepared$scatter
  scatter <- utils::modifyList(scatter, widget_scatter_arrays(scatter))
  widget$jsHooks$render[[index]]$data$scatter <- scatter
  widget
}

widget_scatter_settings <- function(widget, adapter, z, group, z_label, group_label) {
  for (label in list(z_label, group_label)) {
    if (!is.null(label) && (!is.character(label) || length(label) != 1L ||
        is.na(label) || !nzchar(trimws(label)))) {
      stop("Scatter labels must each be a single nonempty string.", call. = FALSE)
    }
  }
  if (adapter == "plotly") {
    source <- NULL
    return(widget_scatter_values(z, group, z_label, group_label, function(name) {
      if (is.null(source)) source <<- plotly::plotly_data(widget)
      if (!name %in% names(source)) widget_scatter_missing(name)
      source[[name]]
    }))
  }
  widget_series_scatter(widget, adapter, z, group, z_label, group_label)
}
