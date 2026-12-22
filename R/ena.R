#' Explore epistemic network analysis plots with MAIDR
#'
#' Makes the plots of the rENA package readable with MAIDR: the network of
#' codes with the weight of every connection, where each code sits in the
#' ENA space, the group means with their intervals, the units and the
#' trajectories. Tab to a plot and explore it with the MAIDR keyboard
#' commands. Page Up and Page Down move between the layers of a plot.
#'
#' @param x A plot from `rENA::ena.plot()` and the functions that add to it
#'   (`ena.plot.network()`, `ena.plot.points()`, `ena.plot.group()`,
#'   `ena.plot.trajectory()`, or the piped `add_network()`, `add_points()`,
#'   `add_group()`, `add_nodes()`, `add_trajectory()`, `with_means()` and
#'   `with_trajectory()`), its plotly or qeviz widget (`plot$plot`), a movie
#'   from `ena.plot.movie()`, a model that holds plots, such as the result
#'   of `rENA::ena()` or `ena.plotter()`, or a list of any of these.
#' @param use_cdn Use the MAIDR script from the CDN as in [maidr_htmlwidget()].
#'   Defaults to the bundled script.
#' @details
#' rENA draws a plot with plotly, one trace for each connection, code set,
#' unit and mean. `maidr_ena()` reads those traces back into the layers a
#' reader explores:
#' \itemize{
#'   \item \strong{Network}: the codes and their connections. Each code is
#'     read with the total weight of its connections, strongest connection
#'     first. A network drawn in two colours is a subtraction: a weight is
#'     positive where the first group is stronger and negative where the
#'     second is, and the layer names the groups when their means or points
#'     are drawn in the same colours.
#'   \item \strong{Codes}: where each code sits on the two dimensions.
#'   \item \strong{Means}: each group mean, with its confidence or outlier
#'     interval on both dimensions when one is drawn.
#'   \item \strong{Units}: the points, named when the plot names them and
#'     grouped by colour.
#'   \item \strong{Trajectories}: each trajectory as a line through its
#'     points in order. A movie is read as its last frame, which holds the
#'     complete trajectories.
#' }
#'
#' The weights are the ones the plot draws. `ena.plotter()`, `ena()` and
#' `add_network(edge.multiplier = )` multiply a network before drawing it,
#' and `ena.plot.network(scale.weights = TRUE)` rescales it, so those plots
#' are read on the scale they are drawn on. Weights below a `threshold` are
#' not drawn and are read as 0.
#'
#' Connection weights are read by maidr.js 5.3.0 and later. With an earlier
#' version, the weights are listed in a second network layer instead.
#'
#' The development version of rENA can also draw with qeviz
#' (`ena.plot(backend = "qeviz")`). Such a plot is read from the model the
#' widget carries: the same layers, with the weights of the model rather
#' than of the drawing, the confidence interval of each mean, and no
#' trajectories. qeviz draws where MAIDR cannot reach, so the code or point
#' being read is not outlined on the plot.
#' @return For a single plot, its widget with MAIDR attached: print
#'   it, save it with [htmlwidgets::saveWidget()] or return it from
#'   `plotly::renderPlotly()`. For a model or a list, a browsable HTML object
#'   with a heading for each plot, which [htmltools::save_html()] saves.
#' @examples
#' \dontrun{
#' library(rENA)
#' data(RS.data)
#' codes <- c("Data", "Technical.Constraints", "Performance.Parameters",
#'            "Client.and.Consultant.Requests", "Design.Reasoning",
#'            "Collaboration")
#' accum <- ena.accumulate.data(
#'   units = RS.data[, c("Condition", "UserName")],
#'   conversation = RS.data[, c("Condition", "GroupName")],
#'   codes = RS.data[, codes], window.size.back = 4
#' )
#' set <- ena.make.set(accum)
#' first <- as.matrix(set$points$Condition$FirstGame)
#' second <- as.matrix(set$points$Condition$SecondGame)
#' difference <- colMeans(as.matrix(set$line.weights$Condition$FirstGame)) -
#'   colMeans(as.matrix(set$line.weights$Condition$SecondGame))
#'
#' plot <- ena.plot(set, title = "First and second game")
#' plot <- ena.plot.group(plot, first, labels = "FirstGame", colors = "red",
#'                        confidence.interval = "box")
#' plot <- ena.plot.group(plot, second, labels = "SecondGame", colors = "blue",
#'                        confidence.interval = "box")
#' plot <- ena.plot.network(plot, network = difference,
#'                          colors = c("red", "blue"))
#' maidr_ena(plot)
#'
#' # Every plot of a model on one page
#' model <- ena(RS.data, units = c("Condition", "UserName"),
#'              conversation = c("Condition", "GroupName"), codes = codes,
#'              window.size.back = 4, groupVar = "Condition",
#'              groups = c("FirstGame", "SecondGame"))
#' maidr_ena(model)
#' }
#' @export
maidr_ena <- function(x, use_cdn = FALSE) {
  if (!is.logical(use_cdn) || length(use_cdn) != 1L || is.na(use_cdn)) {
    stop("`use_cdn` must be TRUE or FALSE.", call. = FALSE)
  }
  if (ena_is_plot(x)) {
    return(ena_widget(x, use_cdn))
  }
  plots <- ena_plots(x)
  if (!length(plots)) {
    stop("No ENA plots found in `x`.", call. = FALSE)
  }
  sections <- lapply(seq_along(plots), function(i) {
    widget <- ena_widget(plots[[i]], use_cdn)
    title <- attr(widget, "maidr_ena_title", exact = TRUE)
    name <- names(plots)[i]
    if (!is_band_text(title)) title <- if (is_band_text(name)) name else paste("ENA plot", i)
    htmltools::tags$section(htmltools::tags$h2(title), widget)
  })
  htmltools::browsable(do.call(htmltools::tagList, sections))
}

# A model keeps its plots in `plots`; ena.plotter() and a user may hand over
# a plain list. Anything that is not a plot is skipped, so a model with
# print.plots = FALSE or a NULL entry does not stop the others.
ena_is_plot <- function(x) inherits(x, c("ENAplot", "plotly", "qeviz"))

ena_plots <- function(x) {
  if (ena_is_plot(x)) return(list(x))
  if (!is.list(x) || is.data.frame(x)) return(list())
  if (inherits(x, "ena.set") || is.list(x[["plots"]])) x <- x[["plots"]]
  found <- lapply(x, ena_plots)
  for (i in seq_along(found)) {
    if (length(found[[i]]) == 1L && is_band_text(names(x)[i])) {
      names(found[[i]]) <- names(x)[i]
    }
  }
  unlist(unname(found), recursive = FALSE)
}

ena_widget <- function(x, use_cdn) {
  plot <- if (inherits(x, "ENAplot")) x else NULL
  widget <- if (is.null(plot)) x else plot$plot
  if (!inherits(widget, c("plotly", "qeviz"))) {
    stop("This ENA plot holds neither a plotly nor a qeviz widget.", call. = FALSE)
  }
  bound <- vapply(widget$dependencies, function(dep) identical(dep$name, "maidr"), logical(1))
  if (any(bound)) return(widget)

  weights <- ena_reads_weights(use_cdn)
  if (inherits(widget, "qeviz")) {
    built <- widget
    chart <- ena_qeviz_chart(widget$x, weights)
  } else {
    if (!requireNamespace("plotly", quietly = TRUE)) {
      stop("Install plotly to explore an ENA plot drawn with it.", call. = FALSE)
    }
    built <- plotly::plotly_build(widget)
    chart <- ena_chart(built$x, plot, weights)
    # The traces are read by position, so they must not be built again.
    built$preRenderHook <- NULL
  }
  if (is.null(chart)) {
    stop("No ENA network, points, means or trajectories found in this plot.", call. = FALSE)
  }
  built$dependencies <- c(built$dependencies, maidr_html_dependencies(use_cdn = use_cdn))
  built <- htmlwidgets::onRender(built, MAIDR_ENA_BIND_JS, data = list(chart = chart))
  attr(built, "maidr_ena_title") <- chart$title
  built
}

# The first maidr.js whose network layer reads `weight`.
ENA_LINK_WEIGHTS_VERSION <- "5.3.0"

ena_reads_weights <- function(use_cdn = FALSE) {
  version <- maidr_widget_version(use_cdn)
  identical(version, MAIDR_CDN_LATEST_TAG) ||
    !maidr_is_older_than_bundled(version, ENA_LINK_WEIGHTS_VERSION)
}

# The MAIDR figure for one built ENA plot, or NULL when nothing in it is an
# ENA layer.
ena_chart <- function(x, plot = NULL, weights = TRUE) {
  dims <- ena_dimensions(x$layout, plot)
  traces <- x$data
  movie <- length(x$frames) > 0L
  if (movie) {
    # Each frame redraws the trajectories up to its time. The last one holds
    # them whole, and no mark on the page stays put to be outlined.
    traces <- x$frames[[length(x$frames)]]$data
  }
  parts <- ena_classify(traces)
  layers <- c(
    ena_network_layers(parts, traces, dims, plot, weights),
    list(ena_mean_layer(parts, traces, dims)),
    list(ena_unit_layer(parts, traces, dims)),
    list(ena_trajectory_layer(parts, traces, dims))
  )
  layers <- Filter(Negate(is.null), layers)
  if (!length(layers)) return(NULL)
  # Layers in the order their first trace is drawn, as MAIDR lists the
  # layers of any plotly chart.
  layers <- layers[order(vapply(layers, function(layer) layer$first, numeric(1)))]
  layers <- lapply(seq_along(layers), function(i) {
    layer <- layers[[i]]
    layer$first <- NULL
    if (movie) layer$marks <- NULL
    layer$id <- as.character(i - 1L)
    layer
  })
  chart <- list(subplots = list(list(list(layers = layers))))
  title <- x$layout$title
  if (is.list(title)) title <- title$text
  if (is_band_text(title)) chart$title <- title
  chart
}

# The names of the two plotted dimensions: the axis titles when the plot has
# them, else the model's own dimension names with the variance each explains.
ena_dimensions <- function(layout, plot = NULL) {
  axis_title <- function(axis) {
    title <- axis$title
    if (is.list(title)) title <- title$text
    if (is_band_text(title) && nzchar(trimws(title))) trimws(title) else NULL
  }
  labels <- list(axis_title(layout$xaxis), axis_title(layout$yaxis))
  short <- c("Dimension 1", "Dimension 2")
  long <- short
  points <- if (!is.null(plot)) plot$enaset$points
  if (is.data.frame(points)) {
    cols <- names(points)[vapply(points, inherits, logical(1), what = "ena.dimension")]
    if (length(cols) >= 2L) {
      short <- long <- cols[1:2]
      variance <- plot$enaset$model$variance
      if (is.numeric(variance) && length(variance) >= 2L && all(is.finite(variance[1:2]))) {
        long <- sprintf("%s (%s%% of variance)", short, format(round(variance[1:2] * 100, 1)))
      }
    }
  }
  for (i in 1:2) {
    if (!is.null(labels[[i]])) short[i] <- long[i] <- labels[[i]]
  }
  # The long names label the axes. An interval names its dimensions again
  # on every mean, where the variance would only be in the way.
  list(axes = long, short = short)
}

ena_numbers <- function(value) {
  value <- unlist(value, use.names = FALSE)
  if (is.numeric(value)) as.numeric(value) else numeric(0)
}

ena_text <- function(value) {
  value <- unlist(value, use.names = FALSE)
  if (!length(value)) return(NA_character_)
  value <- trimws(as.character(value[[1]]))
  if (is.na(value) || !nzchar(value)) NA_character_ else value
}

# Sort each trace into the part of an ENA plot it draws. rENA marks none of
# them, so each is known by what only it sets: a connection is a two-point
# line whose `line` carries a name, the codes are the black markers with
# hover switched off, an interval box is a closed five-point line named for
# its interval, and a point is a marker that reports its coordinates.
ena_classify <- function(traces) {
  kind <- vapply(traces, function(trace) {
    x <- ena_numbers(trace$x)
    y <- ena_numbers(trace$y)
    type <- trace$type %||% "scatter"
    mode <- trace$mode %||% ""
    if (!type %in% c("scatter", "scattergl") || !length(x) || length(x) != length(y) ||
        identical(trace$visible, FALSE)) {
      return("other")
    }
    lines <- grepl("lines", mode, fixed = TRUE)
    markers <- grepl("markers", mode, fixed = TRUE)
    hover_off <- length(trace$hoverinfo) && all(unlist(trace$hoverinfo) == "none")
    if (lines && !markers && length(x) == 2L && !is.null(trace$line$name)) return("edge")
    if (lines && !markers && length(x) == 5L && is_band_text(trace$name) &&
        grepl("Int\\.$", trace$name) && x[1] == x[5] && y[1] == y[5]) {
      return("box")
    }
    if (lines && length(x) > 1L) return("trajectory")
    if (!markers) return("other")
    if (hover_off && is.null(trace$text) && length(x) == 1L) return("loop")
    if (hover_off && identical(toupper(ena_text(trace$marker$color)), "#000000")) return("nodes")
    "point"
  }, character(1))
  list(kind = kind)
}

# A colour as plotly was given it: an R colour name, a hex code or rgb().
ena_rgb <- function(colour) {
  colour <- ena_text(colour)
  if (is.na(colour)) return(NULL)
  if (grepl("^rgba?\\(", colour)) {
    parts <- suppressWarnings(as.numeric(strsplit(gsub("[^0-9.,]", "", colour), ",")[[1]]))
    if (length(parts) < 3L || anyNA(parts[1:3])) return(NULL)
    return(parts[1:3])
  }
  rgb <- tryCatch(grDevices::col2rgb(colour)[, 1], error = function(e) NULL)
  if (is.null(rgb)) NULL else as.numeric(rgb)
}

# Hue from 0 to 1, or NA for a colour too grey to have one. rENA fades a
# weak connection towards white and keeps its hue.
ena_hue <- function(colour) {
  rgb <- ena_rgb(colour)
  if (is.null(rgb)) return(NA_real_)
  hsv <- grDevices::rgb2hsv(rgb[1], rgb[2], rgb[3])
  if (hsv[2] < 0.02 || hsv[3] < 0.02) NA_real_ else hsv[1]
}

ena_same_hue <- function(a, b) {
  if (is.na(a) || is.na(b)) return(FALSE)
  gap <- abs(a - b)
  min(gap, 1 - gap) < 0.08
}

ena_colour_name <- function(hue) {
  names <- c("red", "orange", "yellow", "green", "cyan", "blue", "purple", "pink", "red")
  at <- c(0, 0.08, 0.16, 0.33, 0.5, 0.63, 0.78, 0.9, 1)
  names[[which.min(abs(at - hue))]]
}

# One row per plotted point. A point stands for a group rather than a unit
# when ena.plot.group() drew it: alone in its trace and outside any legend
# group, as a square, with crosshairs on it or with a box after it.
ena_point_table <- function(parts, traces) {
  at <- which(parts$kind == "point")
  rows <- lapply(at, function(i) {
    trace <- traces[[i]]
    x <- ena_numbers(trace$x)
    y <- ena_numbers(trace$y)
    n <- length(x)
    spread <- function(value) {
      value <- unlist(value, use.names = FALSE)
      if (!length(value)) return(rep(NA_character_, n))
      rep_len(trimws(as.character(value)), n)
    }
    cross <- function(error) {
      half <- ena_numbers(error$array)
      if (!isTRUE(error$visible) || !length(half)) return(rep(NA_real_, n))
      # Plotly draws the same distance either side of the point.
      rep_len(abs(half), n)
    }
    box <- if (i < length(traces) && parts$kind[[i + 1L]] == "box") traces[[i + 1L]]
    name <- ena_text(trace$name)
    square <- identical(ena_text(trace$marker$symbol), "square")
    legend <- ena_text(trace$legendgroup)
    half_x <- cross(trace$error_x)
    data.frame(
      trace = i, x = x, y = y,
      name = rep(name, n), text = spread(trace$text), legend = rep(legend, n),
      colour = rep(ena_text(trace$marker$color), n),
      hue = rep(ena_hue(trace$marker$color), n),
      half_x = half_x, half_y = cross(trace$error_y),
      box = rep(if (is.null(box)) NA_integer_ else i + 1L, n),
      mean = rep(n == 1L && is.na(legend) && (!is.null(box) || !is.na(half_x[1]) || square), n),
      stringsAsFactors = FALSE
    )
  })
  if (!length(rows)) {
    return(data.frame(
      trace = integer(0), x = numeric(0), y = numeric(0), name = character(0),
      text = character(0), legend = character(0), colour = character(0), hue = numeric(0),
      half_x = numeric(0), half_y = numeric(0), box = integer(0), mean = logical(0),
      stringsAsFactors = FALSE
    ))
  }
  rows <- do.call(rbind, rows)
  rows[is.finite(rows$x) & is.finite(rows$y), , drop = FALSE]
}

ena_round <- function(value) signif(value, 6)

ena_span <- function(lower, upper) {
  paste(format(signif(lower, 3)), "to", format(signif(upper, 3)))
}

ena_marks <- function(kind, traces) list(kind = kind, traces = as.list(as.integer(traces) - 1L))

ena_mean_layer <- function(parts, traces, dims) {
  points <- ena_point_table(parts, traces)
  units <- points[!points$mean & !is.na(points$legend) & points$legend != "Points", , drop = FALSE]
  points <- points[points$mean, , drop = FALSE]
  if (!NROW(points)) return(NULL)
  data <- lapply(seq_len(nrow(points)), function(i) {
    row <- points[i, ]
    label <- row$name
    if (is.na(label)) {
      # with_means() draws each mean in its points' colour and names neither.
      # The points themselves are filed under a legend group.
      set <- unique(units$legend[units$colour == row$colour])
      label <- if (length(set) == 1L) {
        paste("Mean of", set)
      } else if (is.na(row$hue) || nrow(points) == 1L) {
        if (nrow(points) == 1L) "Mean" else paste("Mean", i)
      } else {
        paste("Mean of the", ena_colour_name(row$hue), "points")
      }
    }
    intervals <- character(0)
    interval <- function(kind, x, y) {
      sprintf("%s: %s %s, %s %s", kind, dims$short[1], ena_span(x[1], x[2]),
              dims$short[2], ena_span(y[1], y[2]))
    }
    box_kind <- NA_character_
    if (!is.na(row$box)) {
      box <- traces[[row$box]]
      box_kind <- if (grepl("^Outlier", box$name)) "outlier interval" else "confidence interval"
      intervals <- c(intervals, interval(
        box_kind, range(ena_numbers(box$x)), range(ena_numbers(box$y))
      ))
    }
    if (!is.na(row$half_x) && !is.na(row$half_y)) {
      # rENA never draws both intervals as crosshairs, so beside a box the
      # crosshairs are the other one. Alone, the plot does not say which.
      kind <- switch(if (is.na(box_kind)) "" else box_kind,
        "outlier interval" = "confidence interval",
        "confidence interval" = "outlier interval",
        "interval"
      )
      intervals <- c(interval(
        kind, row$x + c(-1, 1) * row$half_x, row$y + c(-1, 1) * row$half_y
      ), intervals)
    }
    list(
      x = ena_round(row$x), y = ena_round(row$y),
      label = paste(c(label, intervals), collapse = "; ")
    )
  })
  list(
    type = "point", name = "Means", first = min(points$trace),
    axes = build_axes(dims$axes[1], dims$axes[2]), data = data,
    marks = ena_marks("point", points$trace)
  )
}

# The group a colour stands for: the name of the mean drawn in it.
ena_colour_groups <- function(parts, traces) {
  points <- ena_point_table(parts, traces)
  means <- points[points$mean & !is.na(points$name) & !is.na(points$hue), , drop = FALSE]
  means[!duplicated(round(means$hue, 2)), c("name", "hue"), drop = FALSE]
}

ena_group_of <- function(hue, groups) {
  for (i in seq_len(NROW(groups))) {
    if (ena_same_hue(hue, groups$hue[i])) return(groups$name[i])
  }
  NA_character_
}

ena_unit_layer <- function(parts, traces, dims) {
  points <- ena_point_table(parts, traces)
  points <- points[!points$mean, , drop = FALSE]
  if (!NROW(points)) return(NULL)
  groups <- ena_colour_groups(parts, traces)
  group <- vapply(points$hue, ena_group_of, character(1), groups = groups)
  # Next, the legend group the piped add_points() files each set under
  # ("Points" is the name every set gets by default). Colours nothing names
  # still tell the units apart.
  unnamed <- is.na(group) & !is.na(points$legend) & points$legend != "Points"
  group[unnamed] <- points$legend[unnamed]
  unnamed <- is.na(group)
  if (length(unique(points$colour)) > 1L && any(unnamed)) {
    shade <- ifelse(is.na(points$hue), NA_character_,
                    paste(vapply(points$hue, function(hue) {
                      if (is.na(hue)) "" else ena_colour_name(hue)
                    }, character(1)), "points"))
    colours <- unique(points$colour[unnamed])
    distinct <- !anyNA(shade[unnamed]) &&
      length(unique(shade[unnamed])) == length(colours)
    group[unnamed] <- if (distinct) {
      shade[unnamed]
    } else {
      paste("Group", match(points$colour[unnamed], colours))
    }
  }
  label <- ifelse(is.na(points$name), points$text, points$name)
  data <- lapply(seq_len(nrow(points)), function(i) {
    point <- list(x = ena_round(points$x[i]), y = ena_round(points$y[i]))
    if (!is.na(label[i])) point$label <- label[i]
    if (!is.na(group[i])) point$zGroup <- group[i]
    point
  })
  axes <- build_axes(dims$axes[1], dims$axes[2], if (any(!is.na(group))) "Group")
  list(
    type = "point", name = "Units", first = min(points$trace),
    axes = axes, data = data, marks = ena_marks("point", unique(points$trace))
  )
}

ena_trajectory_layer <- function(parts, traces, dims) {
  at <- which(parts$kind == "trajectory")
  lines <- lapply(at, function(i) {
    trace <- traces[[i]]
    x <- ena_numbers(trace$x)
    y <- ena_numbers(trace$y)
    keep <- is.finite(x) & is.finite(y)
    if (sum(keep) < 2L) return(NULL)
    name <- ena_text(trace$name)
    if (is.na(name)) name <- paste("Trajectory", match(i, at))
    list(trace = i, data = lapply(which(keep), function(j) {
      list(x = ena_round(x[j]), y = ena_round(y[j]), z = name)
    }))
  })
  lines <- Filter(Negate(is.null), lines)
  if (!length(lines)) return(NULL)
  used <- vapply(lines, "[[", numeric(1), "trace")
  list(
    type = "line", name = "Trajectories", first = min(used),
    axes = build_axes(dims$axes[1], dims$axes[2], "Trajectory"),
    data = lapply(lines, "[[", "data"), marks = ena_marks("line", used)
  )
}

# The codes and the connections between them. Each call to
# ena.plot.network() draws its codes and then its connections, so a run of
# connection traces belongs to the codes drawn before it.
ena_network_layers <- function(parts, traces, dims, plot = NULL, weights = TRUE) {
  nodes_at <- which(parts$kind == "nodes")
  edges_at <- which(parts$kind == "edge")
  if (!length(nodes_at) && !length(edges_at)) return(NULL)
  owner <- vapply(edges_at, function(i) {
    before <- nodes_at[nodes_at < i]
    if (length(before)) max(before) else if (length(nodes_at)) min(nodes_at) else 0L
  }, numeric(1))
  networks <- sort(unique(c(nodes_at, owner)))
  multiplier <- if (!is.null(plot)) plot$get("multiplier") else NULL
  if (!is.numeric(multiplier) || length(multiplier) != 1L || !is.finite(multiplier) ||
      multiplier <= 0) {
    multiplier <- 5
  }
  groups <- ena_colour_groups(parts, traces)
  palette <- if (!is.null(plot)) ena_hue(plot$palette[1]) else NA_real_
  many <- length(networks) > 1L
  layers <- lapply(seq_along(networks), function(k) {
    node_trace <- networks[k]
    suffix <- if (many) paste0(" ", k) else ""
    codes <- ena_codes(if (node_trace > 0L) traces[[node_trace]], plot)
    edges <- ena_edges(traces, edges_at[owner == node_trace], codes, multiplier, groups, palette)
    out <- ena_link_layers(edges$links, edges$label, codes, suffix, weights)
    if (node_trace > 0L && NROW(codes)) {
      layer <- ena_code_layer(codes, edges$links, dims, suffix)
      layer$first <- node_trace
      layer$marks <- ena_marks("point", node_trace)
      out <- c(out, list(layer))
    }
    out
  })
  unlist(layers, recursive = FALSE)
}

# The network layer for a set of connections, and, for a maidr.js that
# reads no weight on a network link, a second layer that lists them.
ena_link_layers <- function(links, label, codes, suffix = "", weights = TRUE) {
  if (!NROW(links)) return(list())
  network <- list(
    type = "network", name = paste0("Network", suffix), first = min(links$trace),
    axes = build_axes("Code", z = label),
    data = lapply(seq_len(nrow(links)), function(i) {
      list(source = links$source[i], target = links$target[i],
           weight = ena_round(links$weight[i]))
    }),
    marks = ena_marks("line", links$trace)
  )
  if (weights) return(list(network))
  details <- visnetwork_layer(
    data.frame(id = codes$label, label = codes$label),
    data.frame(from = links$source, to = links$target,
               weight = vapply(signif(links$weight, 3), format, character(1)))
  )
  if (is.null(details)) return(list(network))
  details$name <- paste0("Connection weights", suffix)
  details$first <- min(links$trace) + 0.5
  list(network, details)
}

# Where each code sits, with the total weight of its connections, which is
# what rENA sizes a code by.
ena_code_layer <- function(codes, links, dims, suffix = "") {
  weighted <- NROW(links) > 0L
  strength <- vapply(codes$label, function(code) {
    if (!weighted) return(0)
    sum(abs(links$weight[links$source == code | links$target == code]))
  }, numeric(1))
  list(
    type = "point", name = paste0("Codes", suffix),
    axes = build_axes(dims$axes[1], dims$axes[2], if (weighted) "Total connection weight"),
    data = lapply(seq_len(nrow(codes)), function(i) {
      point <- list(x = ena_round(codes$x[i]), y = ena_round(codes$y[i]),
                    label = codes$label[i])
      if (weighted) point$z <- ena_round(strength[[i]])
      point
    })
  )
}

# The codes a network draws, or, for one drawn with `layers = "edges"`, the
# model's own.
ena_codes <- function(trace, plot = NULL) {
  if (!is.null(trace)) {
    x <- ena_numbers(trace$x)
    label <- trimws(as.character(unlist(trace$text, use.names = FALSE)))
    if (length(label) != length(x)) label <- paste("Code", seq_along(x))
    return(data.frame(x = x, y = ena_numbers(trace$y), label = label, stringsAsFactors = FALSE))
  }
  nodes <- if (!is.null(plot)) plot$enaset$rotation$nodes
  if (!is.data.frame(nodes) || !"code" %in% names(nodes)) return(NULL)
  dims <- nodes[, vapply(nodes, is.numeric, logical(1)), drop = FALSE]
  if (ncol(dims) < 2L) return(NULL)
  data.frame(x = as.numeric(dims[[1]]), y = as.numeric(dims[[2]]),
             label = as.character(nodes$code), stringsAsFactors = FALSE)
}

# One row per connection, named by the codes at its two ends. A line is as
# wide as its weight times the plot's multiplier. In a subtraction the two
# groups' connections are drawn in two colours, and the second colour is
# the negative side.
ena_edges <- function(traces, at, codes, multiplier, groups, palette = NA_real_) {
  none <- list(links = NULL, label = NULL)
  if (!length(at) || !NROW(codes)) return(none)
  nearest <- function(x, y) {
    gap <- (codes$x - x)^2 + (codes$y - y)^2
    i <- which.min(gap)
    scale <- max(diff(range(codes$x)), diff(range(codes$y)), 1e-12)
    if (sqrt(gap[i]) > scale * 1e-6) NA_character_ else codes$label[i]
  }
  rows <- lapply(at, function(i) {
    trace <- traces[[i]]
    x <- ena_numbers(trace$x)
    y <- ena_numbers(trace$y)
    width <- ena_numbers(trace$line$width)
    data.frame(
      trace = i, source = nearest(x[1], y[1]), target = nearest(x[2], y[2]),
      weight = if (length(width)) abs(width[1]) / multiplier else NA_real_,
      hue = ena_hue(trace$line$color), stringsAsFactors = FALSE
    )
  })
  links <- do.call(rbind, rows)
  keep <- !is.na(links$source) & !is.na(links$target) & is.finite(links$weight)
  links <- links[keep, , drop = FALSE]
  if (!nrow(links)) return(none)

  label <- "Connection weight"
  hues <- links$hue[!is.na(links$hue)]
  first <- if (length(hues)) hues[[1]] else NA_real_
  other <- hues[!vapply(hues, ena_same_hue, logical(1), b = first)]
  if (length(other)) {
    second <- other[[1]]
    # Both colours must belong to a named mean for the groups to be named;
    # the group whose mean was drawn first is then the positive side.
    # Otherwise the positive side is the colour rENA gives a positive
    # weight by default, or else the colour of the strongest connection.
    named <- c(ena_group_of(first, groups), ena_group_of(second, groups))
    order <- match(named, groups$name)
    matched <- !anyNA(order) && order[1] != order[2]
    if (if (matched) order[2] < order[1] else ena_same_hue(second, palette)) {
      swap <- first
      first <- second
      second <- swap
      named <- rev(named)
    }
    negative <- vapply(links$hue, ena_same_hue, logical(1), b = second)
    links$weight[negative] <- -links$weight[negative]
    sides <- if (matched) {
      named
    } else {
      paste(c(ena_colour_name(first), ena_colour_name(second)), "lines")
    }
    label <- sprintf("Connection weight, %s minus %s", sides[1], sides[2])
  }
  list(links = links, label = label)
}

# rENA's other backend, qeviz, hands the browser the model itself: the
# codes, each network's weights by pair of codes, the point sets and the
# group means, with a `<qe-graph>` that says which of them are drawn. It
# draws inside a shadow root, where no selector reaches, so the plot is
# explored without an outline on the mark being read.
ena_qeviz_chart <- function(x, weights = TRUE) {
  model <- tryCatch(jsonlite::fromJSON(x$model, simplifyVector = FALSE), error = function(e) NULL)
  graph <- tryCatch(xml2::read_html(x$graph), error = function(e) NULL)
  if (!is.list(model) || is.null(graph) || isTRUE(model$directed)) return(NULL)
  axes <- c(model$x_col, model$y_col)
  if (length(axes) != 2L) return(NULL)
  dims <- list(axes = axes, short = axes)
  number <- function(row, key) {
    value <- row[[key]]
    if (is.numeric(value) && length(value) == 1L && is.finite(value)) value else NA_real_
  }
  rows <- function(table) if (is.list(table$data)) table$data else list()
  shown <- function(tag) xml2::xml_find_all(graph, paste0("//", tag))
  listed <- function(node, key) {
    value <- xml2::xml_attr(node, key)
    if (is.na(value)) character(0) else trimws(strsplit(value, ",", fixed = TRUE)[[1]])
  }

  id <- model$node_id_col %||% "code"
  codes <- do.call(rbind, lapply(rows(model$nodes), function(row) {
    data.frame(x = number(row, axes[1]), y = number(row, axes[2]),
               label = as.character(row[[id]] %||% NA), stringsAsFactors = FALSE)
  }))
  codes <- codes[!is.na(codes$label) & is.finite(codes$x) & is.finite(codes$y), , drop = FALSE]

  layers <- list()
  add <- function(layer) layers[[length(layers) + 1L]] <<- layer
  links <- NULL
  edge_tags <- shown("qe-edges")
  for (k in seq_along(edge_tags)) {
    name <- xml2::xml_attr(edge_tags[[k]], "network")
    network <- Filter(function(row) identical(row$name, name), rows(model$networks))
    if (!length(network) || NROW(codes) < 2L) next
    network <- network[[1]]
    # A weight is keyed by its two codes joined with a dot, and a code may
    # hold dots itself, so the keys are made from the codes, not split.
    pairs <- utils::combn(nrow(codes), 2)
    found <- lapply(seq_len(ncol(pairs)), function(i) {
      ends <- codes$label[pairs[, i]]
      weight <- number(network, paste(make.names(ends[1]), make.names(ends[2]), sep = "."))
      if (is.na(weight)) weight <- number(network, paste(ends[1], ends[2], sep = "."))
      if (is.na(weight)) weight <- number(network, paste(ends[1], ends[2], sep = " & "))
      data.frame(source = ends[1], target = ends[2], weight = weight, stringsAsFactors = FALSE)
    })
    found <- do.call(rbind, found)
    found <- found[!is.na(found$weight) & found$weight != 0, , drop = FALSE]
    if (!nrow(found)) next
    found <- found[order(-abs(found$weight)), , drop = FALSE]
    found$trace <- seq_len(nrow(found))
    label <- "Connection weight"
    colours <- vapply(listed(edge_tags[[k]], "colors"), ena_hue, numeric(1))
    if (any(found$weight < 0) && length(colours) >= 2L && !anyNA(colours[1:2])) {
      label <- sprintf("Connection weight, %s lines minus %s lines",
                       ena_colour_name(colours[1]), ena_colour_name(colours[2]))
    }
    suffix <- if (length(edge_tags) > 1L) paste0(" ", k) else ""
    for (layer in ena_link_layers(found, label, codes, suffix, weights)) add(layer)
    links <- rbind(links, found)
  }
  if (length(shown("qe-nodes")) && NROW(codes)) add(ena_code_layer(codes, links, dims))

  groups <- unlist(lapply(shown("qe-means"), listed, key = "groups"))
  means <- Filter(function(row) row$group %in% groups, rows(model$groups))
  means <- Filter(function(row) !is.na(number(row, axes[1])) && !is.na(number(row, axes[2])), means)
  if (length(means)) {
    add(list(
      type = "point", name = "Means", axes = build_axes(axes[1], axes[2]),
      data = lapply(means, function(row) {
        label <- as.character(row$group)
        bounds <- vapply(c(paste0(axes, ".low"), paste0(axes, ".high")), number,
                         numeric(1), row = row)
        if (!identical(row$intervals, "none") && !anyNA(bounds)) {
          label <- sprintf("%s; confidence interval: %s %s, %s %s", label,
                           axes[1], ena_span(bounds[1], bounds[3]),
                           axes[2], ena_span(bounds[2], bounds[4]))
        }
        list(x = ena_round(number(row, axes[1])), y = ena_round(number(row, axes[2])),
             label = label)
      })
    ))
  }

  point_tags <- shown("qe-points")
  if (length(point_tags)) {
    sets <- unlist(lapply(point_tags, function(tag) xml2::xml_attr(tag, "set")))
    # A <qe-points> that names no set draws the model's own units.
    units <- if (anyNA(sets)) rows(model$points) else list()
    units <- c(units, Filter(function(row) row$set %in% sets, rows(model$pointsets)))
    placed <- function(row) !is.na(number(row, axes[1])) && !is.na(number(row, axes[2]))
    units <- Filter(placed, units)
    many <- length(unique(unlist(lapply(units, function(row) row$set %||% "")))) > 1L
    unit_id <- model$id_col %||% "id"
    # A set holds bare coordinates; the model's own units name them.
    known <- rows(model$points)
    named <- function(row) {
      name <- row[[unit_id]]
      if (is_band_text(name)) return(name)
      for (unit in known) {
        same <- isTRUE(all.equal(number(unit, axes[1]), number(row, axes[1]))) &&
          isTRUE(all.equal(number(unit, axes[2]), number(row, axes[2])))
        if (same && is_band_text(unit[[unit_id]])) return(unit[[unit_id]])
      }
      NULL
    }
    if (length(units)) {
      add(list(
        type = "point", name = "Units",
        axes = build_axes(axes[1], axes[2], if (many) "Group"),
        data = lapply(units, function(row) {
          point <- list(x = ena_round(number(row, axes[1])), y = ena_round(number(row, axes[2])))
          point$label <- named(row)
          if (many) point$zGroup <- as.character(row$set %||% "Units")
          point
        })
      ))
    }
  }
  if (!length(layers)) return(NULL)
  layers <- lapply(seq_along(layers), function(i) {
    layer <- layers[[i]]
    layer$first <- NULL
    layer$marks <- NULL
    layer$id <- as.character(i - 1L)
    layer
  })
  chart <- list(subplots = list(list(list(layers = layers))))
  title <- xml2::xml_attr(xml2::xml_find_first(graph, "//qe-graph"), "plot-title")
  if (is_band_text(title)) chart$title <- title
  chart
}

# Plotly names each trace's group by a uid it makes up in the browser, so
# the selectors are written there, from the traces each layer was read from.
# A qeviz plot has no marks to name and is bound as it is.
MAIDR_ENA_BIND_JS <- "function (el, x, data) {
  var plotly = el.classList.contains('js-plotly-plot');
  var svg = !plotly ? el : (el._fullLayout && el._fullLayout._paper &&
    el._fullLayout._paper.node()) || el.querySelector('svg.main-svg');
  if (!svg || !data.chart) return;
  var chart = JSON.parse(JSON.stringify(data.chart));
  chart.id = 'ena-' + el.id;
  var traces = el._fullData || [];
  chart.subplots[0][0].layers.forEach(function (layer) {
    var marks = layer.marks;
    delete layer.marks;
    if (!marks || !plotly) return;
    var part = marks.kind === 'line' ? ' .lines path.js-line' : ' .points path.point';
    var css = marks.traces.map(function (i) {
      var uid = traces[i] && traces[i].uid;
      return uid && /^[\\w-]+$/.test(uid) ? '.scatterlayer g.trace.trace' + uid + part : null;
    });
    if (css.indexOf(null) >= 0) return;
    if (marks.kind === 'line') {
      // One drawn line for each connection or trajectory, in order.
      var drawn = css.every(function (one) { return svg.querySelectorAll(one).length === 1; });
      if (drawn) layer.selectors = css;
    } else if (svg.querySelectorAll(css.join(', ')).length === layer.data.length) {
      layer.selectors = css.join(', ');
    }
  });
  // Claim the plot before MAIDR's own Plotly reader, which would read each
  // connection as a separate line.
  el.setAttribute('data-maidr-auto', '1');
  if (el.maidrEnaSvg) {
    document.dispatchEvent(new CustomEvent('maidr:unbindchart', { detail: el.maidrEnaSvg }));
  }
  el.maidrEnaSvg = svg;
  svg.setAttribute('maidr-data', JSON.stringify(chart));
  svg.dispatchEvent(new CustomEvent('maidr:bindchart', { bubbles: true, detail: chart }));
  svg.removeAttribute('maidr-data');
}"
