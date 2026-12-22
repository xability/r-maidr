# plot_ly() stores ~column. ggplotly() can wrap the column in a quosure.
# Read only those references. Plotly evaluates any other expressions itself.
plotly_scatter_column <- function(mapping) {
  if (!inherits(mapping, "formula") || length(mapping) != 2L) return(NULL)
  column <- rlang::f_rhs(mapping)
  if (rlang::is_quosure(column)) column <- rlang::quo_get_expr(column)
  # A common way to group a numeric code in both plot_ly and ggplotly.
  # Only the simple conversion preserves the labels without evaluating code.
  categorical <- is.call(column) && length(column) == 2L &&
    is.symbol(column[[1L]]) && as.character(column[[1L]]) %in% c("factor", "as.factor")
  if (categorical) column <- column[[2L]]
  if (is.symbol(column)) list(name = as.character(column), categorical = categorical)
}

plotly_scatter_markers <- function(trace) {
  mode <- trace[["mode"]] %||% "markers"
  isTRUE((trace[["type"]] %||% "scatter") %in% c("scatter", "scattergl")) &&
    is.character(mode) && length(mode) == 1L &&
    grepl("markers", mode, fixed = TRUE) && !grepl("lines", mode, fixed = TRUE)
}

plotly_scatter_source <- function(widget, attrs, explicit) {
  fields <- c("color", "colour", "fill", "symbol", "shape", "split", "size", "alpha")
  columns <- lapply(attrs[intersect(fields, names(attrs))], plotly_scatter_column)
  columns <- Filter(Negate(is.null), columns)
  if (!explicit && !length(columns)) return(NULL)
  data <- plotly::plotly_data(widget)
  value <- function(field) {
    mapping <- attrs[[field]]
    column <- plotly_scatter_column(mapping)
    if (!is.null(column)) {
      mapping <- data[[column$name]]
      if (column$categorical && !is.null(mapping)) mapping <- factor(mapping)
    }
    if (is.atomic(mapping) && !is.expression(mapping) && is.null(dim(mapping))) mapping
  }
  x <- value("x")
  y <- value("y")
  n <- length(x)
  if (!n || n != length(y)) return(NULL)

  source <- list(x = x, y = y, ids = value("ids"))
  for (field in names(columns)) {
    name <- columns[[field]]$name
    v <- value(field)
    if (length(v) != n) next
    if (is.numeric(v) && field %in% c("color", "colour", "fill", "size", "alpha")) {
      if (is.null(source[["z"]])) {
        source$z <- v
        source$zLabel <- name
      }
    } else if (is.null(source[["group"]])) {
      source$group <- as.character(v)
      source$groupLabel <- name
      if (is.factor(v)) source$levels <- as.list(levels(v))
    }
  }
  source
}

# Prefer author-supplied IDs. Plotly does not always have point IDs.
# Match a whole ordered series, including its group where needed. Matching
# individual coordinates would confuse groups drawn at the very same points.
plotly_scatter_rows <- function(source, traces) {
  ids <- source$ids
  if (length(ids) == length(source$x) && !anyNA(ids) && !anyDuplicated(ids) &&
      all(vapply(traces, function(t) length(t$ids) == length(t$x), logical(1)))) {
    rows <- lapply(traces, function(t) match(as.character(t$ids), as.character(ids)))
    all_rows <- unlist(rows, use.names = FALSE)
    if (!anyNA(all_rows) && !anyDuplicated(all_rows)) return(rows)
  }

  rows <- list(seq_along(source$x))
  if (length(traces) > 1L) {
    groups <- source[["group"]]
    labels <- vapply(traces, function(t) {
      if (is.character(t$name) && length(t$name) == 1L) t$name else ""
    }, character(1))
    if (is.null(groups) || anyDuplicated(labels) || !all(labels %in% groups)) return(NULL)
    rows <- lapply(labels, function(label) which(groups == label))
  }
  same <- function(a, b) {
    if (is.numeric(a) && is.numeric(b)) return(identical(as.numeric(a), as.numeric(b)))
    identical(as.vector(a), as.vector(b))
  }
  for (i in seq_along(traces)) {
    t <- traces[[i]]
    at <- rows[[i]]
    if (length(at) != length(t$x)) {
      at <- at[!is.na(source$x[at]) & !is.na(source$y[at])]
    }
    if (!same(source$x[at], t$x) || !same(source$y[at], t$y)) return(NULL)
    rows[[i]] <- at
  }
  rows
}

# Called by the widget's preRenderHook in place of the ordinary plotly_build.
# Let Plotly do its own splitting, ordering and removal of missing points once.
widget_plotly_scatter <- function(widget, scatter) {
  supplied <- lengths(Filter(Negate(is.null), scatter[c("z", "group")]))
  explicit <- length(supplied) > 0L
  attrs <- widget$x$attrs
  # add_markers(plot_ly(...)) inherits an initial specification without a type.
  i <- length(attrs)
  single <- i == 1L || (i == 2L && is.null(attrs[[1L]][["type"]]))
  source <- NULL
  if (single) {
    spec <- attrs[[i]]
    if (plotly_scatter_markers(spec) &&
        is.null(spec[["frame"]]) && is.null(spec[["z"]])) {
      source <- plotly_scatter_source(widget, spec, explicit)
    }
  }

  widget <- plotly::plotly_build(widget)
  traces <- widget$x$data
  unchanged <- list(widget = widget, scatter = scatter)
  if (!explicit && is.null(source[["z"]]) && is.null(source[["group"]])) return(unchanged)

  # A continuous colour scale can add an invisible scatter trace for the
  # colour bar. Keep its slot in the array but give it no data points.
  markers <- which(vapply(traces, function(t) {
    colour_bar <- !is.null(t$marker$colorbar) && isFALSE(t$showlegend) &&
      (isTRUE(t$opacity == 0) || isTRUE(t$marker$opacity == 0)) &&
      isTRUE(t$hoverinfo %in% c("none", "skip")) && length(t$x) <= 2L
    plotly_scatter_markers(t) && !colour_bar
  }, logical(1)))
  if (length(markers) && !is.null(source)) {
    rows <- plotly_scatter_rows(source, traces[markers])
    if (!is.null(rows)) {
      if (any(supplied != length(source$x))) {
        stop("Supply one value per original Plotly scatter row.", call. = FALSE)
      }
      if (is.null(scatter[["z"]])) {
        scatter$z <- source[["z"]]
        scatter$zLabel <- scatter$zLabel %||% source$zLabel
      }
      if (is.null(scatter[["group"]])) {
        scatter$group <- source[["group"]]
        scatter$groupLabel <- scatter$groupLabel %||% source$groupLabel
        scatter$levels <- scatter$levels %||% source$levels
      }
      values <- vector("list", length(traces))
      values[markers] <- lapply(rows, function(at) {
        widget_scatter_arrays(list(z = scatter[["z"]][at], group = scatter[["group"]][at]))
      })
      scatter$traces <- values
      scatter$z <- scatter$group <- NULL
      return(list(widget = widget, scatter = scatter))
    }
  }
  if (explicit) {
    if (length(markers) != 1L || !is.null(source)) {
      stop("Cannot align these Plotly scatter values with the drawn traces.", call. = FALSE)
    }
    n <- length(traces[[markers]]$x)
    if (any(supplied != n)) {
      stop("Supply one value per drawn Plotly scatter point.", call. = FALSE)
    }
  }
  unchanged
}
