# Read the actual plotted tables, not the whole corpus or the scaled sizes,
# colour codes, text offsets and decorative polygons in ggplot_build().
biblio_plot_layers <- function(plot) {
  d <- plot$data
  has <- function(...) all(c(...) %in% names(d))
  # The same result tables can be reused in unrelated plots. Match the
  # displayed geometry too, so e.g. a column chart keeps its own reader.
  geoms <- vapply(plot$layers, function(layer) class(layer$geom)[1], character(1))
  points <- "GeomPoint" %in% geoms
  lines <- "GeomLine" %in% geoms
  if (points && has("Author", "year", "freq", "TCpY")) {
    authors <- as.character(d$Author)
    axis <- if (is.factor(d$Author)) levels(d$Author) else sort(unique(authors))
    label <- ifelse(is.finite(d$TCpY), paste("Citations per year", round(d$TCpY, 2)), "")
    return(list(biblio_points(
      d$year, match(authors, rev(axis)), "Year", "Author", label,
      d$freq, "Articles", categories = authors
    )))
  }
  if (points && has("item", "year_q1", "year_med", "year_q3", "freq")) {
    terms <- as.character(d$item)
    axis <- if (is.factor(d$item)) levels(d$item) else sort(unique(terms))
    slots <- match(terms, axis)
    # Two different facts about each topic. One layer for the median
    # and frequency, a second for the entire interquartile interval.
    medians <- biblio_points(
      d$year_med, slots, "Median year", "Term", z = d$freq,
      z_title = "Frequency", categories = terms
    )
    rows <- which(is.finite(d$year_q1) & is.finite(d$year_q3) & !is.na(slots))
    if (!length(rows)) return(list(medians))
    spans <- lapply(rows[order(slots[rows])], function(i) {
      list(list(x = terms[i], start = d$year_q1[i], end = d$year_q3[i]))
    })
    intervals <- list(
      type = "gantt", title = "Interquartile range", orientation = "horz",
      axes = build_axes("Year", "Term"),
      data = list(points = spans, unit = "years", firstLane = "bottom")
    )
    return(list(medians, intervals))
  }
  if (points && has("rcentrality", "freq") && (has("rdensity") || has("rimpact"))) {
    density <- has("rdensity")
    label <- d[["name_full"]] %||% d[["name"]] %||% d[["label"]]
    return(list(biblio_points(
      d$rcentrality, if (density) d$rdensity else d$rimpact,
      "Centrality", if (density) "Density" else "Impact", label, d$freq, "Frequency"
    )))
  }
  if (points && has("Dim1", "Dim2", "clust", "label")) {
    label <- as.character(d$label)
    label[!nzchar(label)] <- "Cluster centre"
    return(list(biblio_points(
      d$Dim1, d$Dim2, "Dimension 1", "Dimension 2", label, group = d$clust
    )))
  }
  if (points && has("dim1", "dim2", "nomi")) {
    return(list(biblio_points(d$dim1, d$dim2, "Dimension 1", "Dimension 2", d$nomi)))
  }
  if (points && has("Articles", "DomFactor", "Label", "Multi", "Quadrant")) {
    return(list(biblio_points(
      d$Articles, d$DomFactor, "Articles", "Dominance factor", d$Label,
      d$Multi, "Multi-authored articles", d$Quadrant, "Quadrant"
    )))
  }
  if (lines && has("N.Articles", "Freq", "Theoretical", "Fitted")) {
    return(list(biblio_lines(d$N.Articles, "Documents written", "Percent of authors",
      Observed = d$Freq * 100, Theoretical = d$Theoretical * 100, Fitted = d$Fitted * 100
    )))
  }
  if (lines && has("SO", "Rank", "cumFreq", "Zone", "Theoretical")) {
    sources <- paste(d$Rank, d$SO, d$Zone, sep = ", ")
    return(list(biblio_lines(sources, "Rank, source and zone", "Cumulative articles",
      Observed = d$cumFreq, Theoretical = d$Theoretical
    )))
  }
  if (lines && has("Year", "Citations", "diffMedian")) {
    return(list(biblio_lines(d$Year, "Year", "Cited references",
      Citations = d$Citations, "Deviation from median" = d$diffMedian
    )))
  }
  if ("GeomSegment" %in% geoms && has("from", "to", "name", "years", "id", "xend", "yend")) {
    # histPlot adds a row from each terminal paper to itself to draw it.
    # The network reader keeps the paper and omits those drawing edges.
    nodes <- data.frame(id = d$from, label = d$name, years = d$years)
    nodes$title_orig <- d[["title"]]
    nodes$LCS <- d[["LCS"]]
    nodes$GCS <- d[["GCS"]]
    nodes <- nodes[!duplicated(nodes$id), , drop = FALSE]
    return(list(visnetwork_layer(nodes, d, "to")))
  }
  biblio_thematic_layers(plot)
}

biblio_points <- function(x, y, x_title, y_title, label = NULL, z = NULL, z_title = NULL,
                          group = NULL, group_title = "Cluster", categories = NULL) {
  keep <- which(is.finite(x) & is.finite(y))
  points <- lapply(keep, function(i) {
    p <- list(x = x[[i]], y = y[[i]])
    if (!is.null(label) && !is.na(label[i])) p$label <- as.character(label[i])
    if (!is.null(z) && is.finite(z[i])) p$z <- z[[i]]
    if (!is.null(group) && !is.na(group[i])) p$zGroup <- as.character(group[i])
    if (!is.null(categories)) p$yLabel <- categories[[i]]
    p
  })
  layer <- list(type = "point", axes = build_axes(x_title, y_title, z_title), data = points)
  if (!is.null(group)) {
    groups <- unique(as.character(group[keep]))
    layer$scatterGroups <- list(label = group_title, levels = as.list(groups[!is.na(groups)]))
  }
  layer
}

biblio_lines <- function(x, x_title, y_title, ...) {
  series <- list(...)
  values <- lapply(names(series), function(name) {
    y <- series[[name]]
    lapply(seq_along(x), function(i) list(x = x[[i]], y = y[[i]], z = name))
  })
  list(type = "line", axes = build_axes(x_title, y_title, "Series"), data = values)
}

# plotThematicLayers() stores each plane's *relative* coordinates in x
# and y, its oblique projection in X and Y. Keep periods separate and
# read just the links that survive the chosen flow threshold.
biblio_thematic_layers <- function(plot) {
  point <- Find(function(layer) {
    inherits(layer$geom, "GeomPoint") &&
      all(c("x", "y", "freq", "group", "quadrant", "name") %in% names(layer$data))
  }, plot$layers)
  if (is.null(point)) return(NULL)
  d <- point$data
  layers <- lapply(unique(d$group), function(period) {
    pts <- d[d$group == period, , drop = FALSE]
    layer <- biblio_points(
      pts$x, pts$y, "Relative centrality", "Relative density",
      paste(pts$name, pts$quadrant, sep = ", "), pts$freq, "Frequency"
    )
    layer$title <- as.character(period)
    layer
  })
  links <- list()
  for (layer in plot$layers) {
    e <- layer$data
    if (inherits(layer$geom, "GeomSegment") &&
        all(c("lab_from", "lab_to", "weight") %in% names(e))) {
      links <- c(links, lapply(which(is.finite(e$weight) & e$weight > 0), function(i) {
        list(source = e$lab_from[i], target = e$lab_to[i], value = e$weight[i])
      }))
    }
  }
  if (length(links)) {
    layers[[length(layers) + 1L]] <- list(
      type = "sankey", data = links, axes = build_axes("Theme", "Lineage strength")
    )
  }
  layers
}

biblio_growth <- function(x) {
  .data <- rlang::.data
  d <- data.frame(
    year = rep(x[[1]], ncol(x) - 1L),
    count = unlist(x[-1], use.names = FALSE),
    series = rep(names(x)[-1], each = nrow(x))
  )
  p <- ggplot2::ggplot(d, ggplot2::aes(
    x = .data$year, y = .data$count, colour = .data$series, group = .data$series
  )) + ggplot2::labs(title = "Growth over time", x = "Year", y = "Count", colour = "Series")
  if (nrow(x) > 1L) p + ggplot2::geom_line() else p + ggplot2::geom_point()
}

biblio_life_cycle <- function(x) {
  .data <- rlang::.data
  observed <- x$data
  fit <- x$complete_curve
  curve <- function(title, fitted, actual) {
    d <- data.frame(year = fit$year, fitted = fitted)
    points <- data.frame(year = observed$PY, observed = actual)
    ggplot2::ggplot(d, ggplot2::aes(x = .data$year, y = .data$fitted)) +
      ggplot2::geom_line() +
      ggplot2::geom_point(data = points, ggplot2::aes(y = .data$observed)) +
      ggplot2::labs(title = title, x = "Year", y = "Publications",
                    caption = "Points show observations. The line shows the logistic model.")
  }
  plots <- list(
    curve("Annual publications", fit$annual, observed$n),
    curve("Cumulative publications", fit$cumulative, observed$cumulative)
  )
  capacity <- x$parameters_real_years$K
  keep <- which(fit$cumulative > 0 & fit$cumulative < capacity * 0.99)
  if (length(keep) > 2L) {
    cumulative <- fit$cumulative[keep]
    data <- data.frame(year = fit$year[keep], ratio = log10(cumulative / (capacity - cumulative)))
    plots[[3]] <- ggplot2::ggplot(data, ggplot2::aes(.data$year, .data$ratio)) +
      ggplot2::geom_line() +
      ggplot2::labs(title = "Fisher-Pry transform", x = "Year", y = "Log10 odds")
  }
  residuals <- data.frame(year = observed$PY, residual = x$residuals)
  plots[[length(plots) + 1L]] <- ggplot2::ggplot(
    residuals, ggplot2::aes(.data$year, .data$residual)
  ) + ggplot2::geom_col() + ggplot2::labs(title = "Annual residuals", x = "Year", y = "Residual")
  plots
}
