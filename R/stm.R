# The charts of the stm package (Structural Topic Models).
#
# stm draws every chart with Base R graphics called from inside its own
# namespace, where maidr's wrappers do not see them: a recorded `plot(fit)`
# held a model, not the bars, intervals or words it drew. So while maidr is
# recording, an stm function is run as a copy whose graphics calls reach the
# wrappers (`stm_drawing_env()`). The chart is drawn once, its plot(),
# lines(), text() and axis() calls are recorded with the values they drew --
# which matters, since stm simulates intervals and shuffles words as it
# draws -- and are replayed and laid out as any others are.
#
# Those calls are the parts of one chart rather than charts of their own: an
# interval is a point and a two-point line. `stm_annotate()` marks them on
# their recorded entries (`maidr_stm`). One call carries the reading of the
# chart, a layer and where its marks are drawn, and the rest are marked
# "part", which the orchestrator leaves out. A chart whose calls do not have
# the expected shape is left as recorded, and read as any Base R chart is.

#' The stm functions maidr exports a recording copy of
#'
#' `plot()` of stm's objects is recorded through maidr's own `plot()`.
#' `cloud()` is also a lattice function.
#'
#' @keywords internal
#' @noRd
STM_FUNCTIONS <- c(
  "plotQuote", "plotModels", "plotRemoved", "plotTopicLoess", "topicQuality",
  "topicLasso", "cloud"
)

# The classes stm draws with `plot()`, and the method that draws each.
STM_PLOT_METHODS <- c(
  STM = "plot.STM",
  estimateEffect = "plot.estimateEffect",
  searchK = "plot.searchK",
  topicCorr = "plot.topicCorr",
  STMpermute = "plot.STMpermute",
  MultimodDiagnostic = "plot.MultimodDiagnostic",
  findThoughts = "plot.findThoughts"
)

#' The stm method `plot()` draws an object with, or NULL
#' @param x The object `plot()` was given
#' @return The method's name
#' @keywords internal
#' @noRd
stm_plot_method <- function(x) {
  # `inherits()` alone would take in any package's class of the same name.
  method <- STM_PLOT_METHODS[intersect(class(x), names(STM_PLOT_METHODS))]
  if (length(method) == 0L || !requireNamespace("stm", quietly = TRUE)) {
    return(NULL)
  }
  method <- method[[1L]]
  if (exists(method, envir = asNamespace("stm"), inherits = FALSE)) method
}

.maidr_stm <- new.env(parent = emptyenv())

#' stm's drawing functions, with their graphics calls recorded
#'
#' An environment inside stm's namespace holding maidr's wrappers under the
#' names of the graphics functions, and a copy of each stm function that
#' calls one, directly or through another. stm itself is left as it is.
#'
#' @return An environment
#' @keywords internal
#' @noRd
stm_drawing_env <- function() {
  ns <- asNamespace("stm")
  if (identical(.maidr_stm$ns, ns)) {
    return(.maidr_stm$env)
  }
  env <- new.env(parent = ns)
  graphics_calls <- c(get_all_function_names(), "wordcloud")
  for (name in graphics_calls) {
    # Looked up as it is called: `wrap_function()` installs some wrappers
    # when their package loads.
    assign(name, eval(substitute(
      function(...) get(NAME, envir = WHERE)(...),
      list(NAME = name, WHERE = topenv())
    )), envir = env)
  }
  # stm draws the topic network and the word cloud as `igraph::plot.igraph()`
  # and `wordcloud::wordcloud()`.
  assign("::", function(pkg, name) {
    pkg <- as.character(substitute(pkg))
    name <- as.character(substitute(name))
    if (pkg == "igraph" && name == "plot.igraph") {
      name <- "plot"
    } else if (!(pkg == "wordcloud" && name == "wordcloud")) {
      return(getExportedValue(pkg, name))
    }
    get(name, envir = env)
  }, envir = env)

  functions <- Filter(is.function, mget(ls(ns, all.names = TRUE), envir = ns))
  called <- lapply(functions, function(f) all.names(body(f)))
  drawing <- c(graphics_calls, "plot.igraph")
  repeat {
    more <- setdiff(names(functions)[vapply(called, function(names) {
      any(names %in% drawing)
    }, logical(1))], drawing)
    if (length(more) == 0L) break
    drawing <- c(drawing, more)
  }
  for (name in intersect(drawing, names(functions))) {
    copy <- functions[[name]]
    environment(copy) <- env
    assign(name, copy, envir = env)
  }
  .maidr_stm$ns <- ns
  .maidr_stm$env <- env
  env
}

#' Draw an stm chart, recording it while maidr is recording
#'
#' @param .stm_function The stm function's name
#' @param ... Its arguments
#' @return What the function returns, with its visibility
#' @keywords internal
#' @noRd
stm_draw <- function(.stm_function, ...) {
  # Not named `name`, which an `n = ` meant for stm would partially match.
  name <- .stm_function
  if (!requireNamespace("stm", quietly = TRUE)) {
    stop(
      "Package 'stm' is required for ", name, "(). ",
      "Please install it via install.packages('stm').",
      call. = FALSE
    )
  }
  original <- get(name, envir = asNamespace("stm"), inherits = FALSE)
  if (!is_patching_enabled()) {
    return(original(...))
  }
  from <- .maidr_base_r_pages$next_id
  result <- withVisible(get(name, envir = stm_drawing_env())(...))
  args <- list(...)
  matched <- tryCatch(
    as.list(match.call(original, as.call(c(list(as.name(name)), args)), expand.dots = TRUE))[-1L],
    error = function(e) args
  )
  stm_annotate(name, matched, result$value, from)
  as_drawn(result)
}

#' Mark the calls an stm chart was recorded as with what they draw
#'
#' @param name The stm function
#' @param args Its arguments, by name
#' @param value What it returned
#' @param from The id of the first call it could have recorded
#' @return NULL (invisible)
#' @keywords internal
#' @noRd
stm_annotate <- function(name, args, value, from) {
  device_id <- grDevices::dev.cur()
  storage <- get_device_storage(device_id)
  drawn <- which(vapply(storage$calls, function(call) {
    isTRUE(call$id >= from) && !identical(call$class_level, "LAYOUT")
  }, logical(1)))
  if (length(drawn) == 0L) {
    return(invisible(NULL))
  }
  calls <- storage$calls[drawn]
  starts <- vapply(calls, starts_base_r_plot, logical(1))
  reader <- switch(name,
    plot.STM = switch(match.arg(args$type, c("summary", "labels", "perspectives", "hist")),
      summary = stm_read_summary,
      labels = stm_read_labels,
      perspectives = stm_read_perspectives,
      hist = stm_read_histogram
    ),
    plot.estimateEffect = switch(
      match.arg(args$method, c("pointestimate", "difference", "continuous")),
      continuous = stm_read_curves,
      stm_read_intervals
    ),
    plot.searchK = ,
    plotRemoved = stm_read_diagnostic,
    plot.MultimodDiagnostic = stm_read_run_effects,
    plot.STMpermute = stm_read_permutation,
    plot.findThoughts = ,
    plotQuote = stm_read_quotes,
    plotTopicLoess = stm_read_curves,
    plotModels = stm_read_models,
    topicQuality = stm_read_quality,
    topicLasso = stm_read_lasso
  )
  # The topic network is one recorded `plot()` of a graph.
  if (name == "plot.topicCorr") {
    reader <- stm_read_network
  }
  if (!is.null(reader)) {
    # Each plot the function started, with what it drew on it. A call before
    # the first belongs to a plot already there (`add = TRUE`).
    for (at in split(seq_along(calls), cumsum(starts))) {
      read <- tryCatch(reader(calls[at], args, value), error = function(e) NULL)
      for (k in seq_along(read)) {
        storage$calls[[drawn[at[k]]]]$maidr_stm <- read[[k]]
      }
    }
    set_device_storage(device_id, storage)
  }
  pages <- unique(unlist(lapply(calls[starts], function(call) call$page)))
  if (length(pages) > 1L && !isTRUE(getOption("knitr.in.progress"))) {
    message(
      name, "() drew its charts on ", length(pages), " pages, and maidr reads ",
      "the last. To read them together, call par(mfrow = ) first; ",
      if (name == "plot.MultimodDiagnostic") {
        "to read one, choose it with `ind`."
      } else {
        "to read one, choose its topic."
      }
    )
  }
  invisible(NULL)
}

# Helpers of the readers. A reader is given the recorded calls of one plot,
# the stm function's arguments and its value, and returns what to mark each
# call with: one layer, or two, and "part" for the rest. NULL leaves the
# plot as recorded.

# The arguments of a recorded call by name, those given by position too.
stm_call_args <- function(call) {
  formals <- switch(call$function_name,
    text = function(x, y, labels, ...) NULL,
    legend = function(x, y, legend, ...) NULL,
    segments = function(x0, y0, x1, y1, ...) NULL,
    axis = function(side, at, labels, ...) NULL,
    function(x, y, ...) NULL
  )
  as.list(match.call(formals, as.call(c(list(quote(f)), call$args))))[-1L]
}

stm_named <- function(calls, name) {
  which(vapply(calls, function(call) identical(call$function_name, name), logical(1)))
}

# Text as it is read: stm wraps labels over lines.
stm_one_line <- function(text) {
  trimws(gsub("[[:space:]]+", " ", as.character(text)))
}

stm_axes <- function(calls, x = NULL, y = NULL, z = NULL) {
  frame <- stm_named(calls, "plot")
  args <- if (length(frame)) calls[[frame[1L]]]$args
  label <- function(name, default) {
    drawn <- base_r_annotation_text(args[[name]])
    if (is.character(drawn) && isTRUE(nzchar(trimws(drawn)))) stm_one_line(drawn) else default
  }
  build_axes(x = label("xlab", x), y = label("ylab", y), z = z)
}

# `layers`, by the position of the call each is read under.
stm_mark <- function(calls, layers) {
  marks <- rep(list("part"), length(calls))
  marks[as.integer(names(layers))] <- layers
  # What a chart is not read from keeps its own reading.
  own <- c(stm_named(calls, "abline"), stm_named(calls, "title"))
  marks[setdiff(own, as.integer(names(layers)))] <- list(NULL)
  marks
}

# A layer, and the grobs its marks are found as: `at` holds the x and y of
# each, in the order of the data (`stm_selectors()`).
stm_layer <- function(type, data, axes, element, tag, at, joined = FALSE, ...) {
  list(
    layer = list(type = type, data = data, axes = axes, ...),
    marks = list(element = element, tag = tag, at = at, joined = joined)
  )
}

# plot(fit, type = "summary"): a horizontal line per topic, as long as the
# topic's share, and its label. Read as the bars they stand for.
stm_read_summary <- function(calls, args, value) {
  lines <- lapply(calls[stm_named(calls, "lines")], stm_call_args)
  labels <- lapply(calls[stm_named(calls, "text")], stm_call_args)
  stopifnot(length(lines) > 0L, length(lines) == length(labels))
  data <- Map(function(line, label) {
    list(x = line$x[[2L]], y = stm_one_line(label$labels))
  }, lines, labels)
  layer <- stm_layer(
    "bar", unname(data), stm_axes(calls, "Expected Topic Proportions", "Topic"),
    "lines", "polyline", lines,
    orientation = "horz"
  )
  stm_mark(calls, list("1" = layer))
}

# plot(fit, type = "labels"): the ranked words of each topic, as text. A
# point per word, its rank against its topic, so a row is a topic.
stm_read_labels <- function(calls, args, value) {
  texts <- lapply(calls[stm_named(calls, "text")], stm_call_args)
  stopifnot(length(texts) > 0L)
  points <- list()
  for (i in seq_along(texts)) {
    # "<topic name> \n <words>", the words wrapped over lines.
    written <- regmatches(texts[[i]]$labels, regexpr("\n", texts[[i]]$labels), invert = TRUE)[[1L]]
    topic <- sub(":$", "", stm_one_line(written[[1L]]))
    words <- stm_one_line(written[[2L]])
    if (is.null(args$custom.labels)) {
      words <- strsplit(words, ", ", fixed = TRUE)[[1L]]
    }
    points <- c(points, lapply(seq_along(words), function(rank) {
      list(x = rank, y = i, yLabel = topic, label = words[[rank]], zGroup = topic)
    }))
  }
  topics <- unique(vapply(points, `[[`, character(1), "zGroup"))
  layer <- list(
    type = "point", data = points,
    axes = build_axes(x = "Rank", y = "Topic", z = "Topic"),
    # Page Up from the ranks across topics to the words of one.
    scatterGroups = list(label = "Topic", levels = as.list(topics))
  )
  # The words of a topic are one piece of text, with no mark for each.
  stm_mark(calls, list("1" = list(layer = layer)))
}

# plot(fit, type = "perspectives"): each word placed by which of two topics
# (or covariate levels) uses it more, and sized by how much both do. Its
# height is random, so its size is read in place of it.
stm_read_perspectives <- function(calls, args, value) {
  texts <- stm_named(calls, "text")
  stopifnot(length(texts) == 3L)
  words <- stm_call_args(calls[[texts[1L]]])
  # The right-hand side is labelled first, and the axis runs backwards.
  sides <- vapply(calls[texts[2:3]], function(call) {
    stm_one_line(stm_call_args(call)$labels)
  }, character(1))
  side <- ifelse(words$x > 0.1, sides[2L], ifelse(words$x < -0.1, sides[1L], "Both"))
  # So that a word further right on the page is further right to a reader.
  position <- -words$x
  stopifnot(all(is.finite(words$x)))
  data <- lapply(seq_along(words$x), function(i) {
    list(
      x = position[[i]], y = words$cex[[i]],
      label = as.character(words$labels[[i]]), zGroup = side[[i]]
    )
  })
  layer <- stm_layer(
    "point", data,
    build_axes(
      x = "Difference in use",
      y = "Word size", z = "Used more by"
    ),
    "text", "text", list(words),
    joined = TRUE,
    scatterGroups = list(
      label = "Used more by", levels = as.list(intersect(c(sides[2:1], "Both"), side))
    )
  )
  stm_mark(calls, list("1" = layer))
}

# The curves of plot(effect, method = "continuous") and plotTopicLoess(): for
# each topic its estimate and the two bounds of its interval.
stm_read_curves <- function(calls, args, value) {
  at <- stm_named(calls, "lines")
  lines <- lapply(calls[at], stm_call_args)
  stopifnot(length(lines) > 0L, length(lines) %% 3L == 0L)
  topics <- value$topics %||% args$topics %||% args$x$topics
  key <- stm_named(calls, "legend")
  names <- if (length(key)) stm_call_args(calls[[key[1L]]])$legend
  middle <- seq(1L, length(lines), by = 3L)
  if (length(names) != length(middle)) {
    names <- paste("Topic", topics)
  }
  names <- stm_one_line(names)
  # The curve at one value of a moderator, which a second call sets beside
  # the curve at another.
  if (!is.null(args$moderator) && length(args$moderator.value) == 1L) {
    names <- paste0(names, ", ", args$moderator, " = ", args$moderator.value)
  }
  data <- lapply(seq_along(middle), function(k) {
    line <- lines[[middle[k]]]
    low <- lines[[middle[k] + 1L]]$y
    high <- lines[[middle[k] + 2L]]$y
    lapply(seq_along(line$x), function(i) {
      list(
        x = as.numeric(line$x[[i]]), y = line$y[[i]],
        yMin = low[[i]], yMax = high[[i]], z = names[[k]]
      )
    })
  })
  covariate <- if (is.character(args$covariate)) args$covariate else "Covariate"
  layer <- stm_layer(
    "line", data, stm_axes(calls, covariate, "Expected Topic Proportion", "Topic"),
    "lines", "polyline", lines[middle]
  )
  # A single curve goes by its name when others are drawn beside it.
  if (length(names) == 1L) layer$layer$name <- names
  # With add = TRUE there is no plot() call, and the lines are read under
  # the first of their own.
  frame <- stm_named(calls, "plot")
  under <- if (length(frame)) frame[1L] else at[1L]
  stm_mark(calls, stats::setNames(list(layer), under))
}

# plot(effect, method = "pointestimate") and "difference": a point per
# estimate, a line for its interval, its label as an axis tick, and a dashed
# line at zero. A difference is read against that zero.
stm_read_intervals <- function(calls, args, value) {
  at <- stm_named(calls, "points")
  points <- lapply(calls[at], stm_call_args)
  lines <- lapply(calls[stm_named(calls, "lines")], stm_call_args)[-1L]
  ticks <- lapply(calls[stm_named(calls, "axis")], stm_call_args)
  stopifnot(
    length(points) > 0L, length(points) == length(lines), length(points) == length(ticks)
  )
  difference <- identical(match.arg(
    args$method, c("pointestimate", "difference", "continuous")
  ), "difference")
  topics <- value$topics
  data <- lapply(seq_along(points), function(i) {
    name <- stm_one_line(ticks[[i]]$labels)
    if (is.na(ticks[[i]]$labels) || !nzchar(name)) {
      # stm labels only the first level's topics with verbose.labels = FALSE.
      name <- paste("Topic", topics[(i - 1L) %% length(topics) + 1L])
    }
    list(x = name, y = points[[i]]$x, yMin = min(lines[[i]]$x), yMax = max(lines[[i]]$x))
  })
  if (anyDuplicated(vapply(data, `[[`, character(1), "x"))) {
    levels <- as.character(value$uvals)
    for (i in seq_along(data)) {
      level <- levels[(i - 1L) %/% length(topics) + 1L]
      data[[i]]$x <- paste0(data[[i]]$x, " (", level, ")")
    }
  }
  axes <- stm_axes(
    calls, if (difference) "Difference in Topic Proportion" else "Estimated Topic Proportion",
    "Topic"
  )
  # The rows are drawn from the top down, and read from the bottom up.
  rows <- rev(seq_along(data))
  layer <- stm_layer(
    if (difference) "forest" else "error_bar", data[rows], axes,
    "lines", "polyline", lines[rows],
    orientation = "horz"
  )
  if (difference) layer$layer$forestOptions <- list(nullValue = 0)
  frame <- stm_named(calls, "plot")
  under <- if (length(frame)) frame[1L] else at[1L]
  stm_mark(calls, stats::setNames(list(layer), under))
}

# The panels of plot(searchK) and plotRemoved(): one line each. searchK also
# draws its points, and keeps its results in list columns.
stm_read_diagnostic <- function(calls, args, value) {
  # searchK leaves out the panel of a measure it does not have.
  line <- lapply(calls[stm_named(calls, "lines")], stm_call_args)
  stopifnot(length(line) == 1L)
  x <- as.numeric(unlist(line[[1L]]$x))
  y <- as.numeric(unlist(line[[1L]]$y))
  stopifnot(length(x) > 0L, length(x) == length(y))
  data <- lapply(seq_along(x), function(i) list(x = x[[i]], y = y[[i]]))
  layer <- stm_layer(
    "line", list(data), stm_axes(calls, "Threshold (Minimum No. Documents Appearing)"),
    "lines", "polyline", list(list(x = x, y = y))
  )
  marks <- stm_mark(calls, list("1" = layer))
  # plotRemoved() draws a dashed line at how many there are to remove.
  total <- stm_named(calls, "abline")
  if (length(total) == 1L) {
    most <- calls[[total]]$args$a
    counted <- sub("^Number of (.*) Removed$", "\\1", layer$layer$axes$y$label)
    marks[[total]] <- stm_layer(
      "line", list(lapply(range(x), function(at) list(x = at, y = most))),
      layer$layer$axes, "abline-ab", "polyline", NULL,
      name = paste("Total number of", tolower(counted))
    )
  }
  marks
}

# plot(fit, type = "hist"): a histogram per topic with a line at its median.
# Its bars are read as any histogram's are; it leaves its axis without a
# title.
stm_read_histogram <- function(calls, args, value) {
  axes <- stm_axes(calls, "Document-Topic Proportion", "Frequency")
  bars <- stm_named(calls, "hist")
  median <- stm_named(calls, "abline")
  marks <- vector("list", length(calls))
  marks[[bars]] <- list(read_as = "hist", layer = list(axes = axes))
  marks[[median]] <- list(read_as = "line", layer = list(axes = axes, name = "Median"))
  marks
}

# plot(multiSTM(), ind = 4): the covariate's effect on a topic in each run,
# with a line at zero and one at the run the others are compared with. The
# other charts it draws are plain histograms and scatter plots.
stm_read_run_effects <- function(calls, args, value) {
  lines <- stm_named(calls, "abline")
  stopifnot(length(lines) == 2L, length(stm_named(calls, "hist")) == 1L)
  marks <- vector("list", length(calls))
  marks[lines] <- lapply(c("Zero", "Reference run"), function(name) {
    list(read_as = "line", layer = list(name = name))
  })
  marks
}

# plot(permutationTest()): the effect in each model whose treatment was
# reassigned at random, and last, in red, in the model itself.
stm_read_permutation <- function(calls, args, value) {
  points <- resolve_xy_args(calls[[stm_named(calls, "plot")]]$args)
  bars <- lapply(calls[stm_named(calls, "segments")], stm_call_args)
  low <- unlist(lapply(bars, `[[`, "x0"))
  high <- unlist(lapply(bars, `[[`, "x1"))
  n <- length(points$x)
  stopifnot(length(bars) == 2L, n == length(low), n == length(high))
  names <- c(paste("Permutation", seq_len(n - 1L)), "Observed treatment")
  data <- lapply(seq_len(n), function(i) {
    list(x = names[[i]], y = points$x[[i]], yMin = low[[i]], yMax = high[[i]])
  })
  layer <- stm_layer(
    "forest", data, stm_axes(calls, "Treatment Effect", "Model"),
    "segments", "polyline", NULL,
    orientation = "horz", forestOptions = list(nullValue = 0)
  )
  layer$marks$each <- lengths(lapply(bars, `[[`, "x0"))
  marks <- stm_mark(calls, list("1" = layer))
  # The line at zero is the layer's null value.
  marks[stm_named(calls, "abline")] <- "part"
  marks
}

# plotQuote() and plot(findThoughts()): passages of text, one under another.
# Each is a point, first to last, its length the one measure drawn of it.
stm_read_quotes <- function(calls, args, value) {
  # Drawn from the last up.
  quotes <- rev(lapply(calls[stm_named(calls, "text")], stm_call_args))
  stopifnot(length(quotes) > 0L)
  data <- lapply(seq_along(quotes), function(i) {
    text <- stm_one_line(quotes[[i]]$labels)
    list(
      x = i, xLabel = paste("Quote", i),
      y = lengths(strsplit(text, " ", fixed = TRUE)), label = text
    )
  })
  layer <- stm_layer(
    "point", rev(data), build_axes(x = "Quote", y = "Length in words"),
    "text", "text", rev(quotes),
    joined = TRUE
  )
  stm_mark(calls, list("1" = layer))
}

# plotModels(): a point per topic of each model, and each model's average,
# written as its number.
stm_read_models <- function(calls, args, value) {
  points <- lapply(calls[stm_named(calls, "points")], stm_call_args)
  means <- stm_call_args(calls[[stm_named(calls, "text")]])
  models <- stm_one_line(means$labels)
  stopifnot(length(points) == length(models), length(means$x) == length(models))
  models <- ifelse(grepl("^[0-9]+$", models), paste("Model", models), models)
  data <- unlist(lapply(seq_along(points), function(k) {
    lapply(seq_along(points[[k]]$x), function(i) {
      list(
        x = points[[k]]$x[[i]], y = points[[k]]$y[[i]],
        label = paste("Topic", i), zGroup = models[[k]]
      )
    })
  }), recursive = FALSE)
  axes <- stm_axes(calls, "Semantic Coherence", "Exclusivity", "Model")
  topics <- stm_layer(
    "point", data, axes, "points", "use", points,
    joined = TRUE, scatterGroups = list(label = "Model", levels = as.list(unique(models)))
  )
  averages <- stm_layer(
    "point",
    lapply(seq_along(models), function(k) {
      list(x = means$x[[k]], y = means$y[[k]], label = models[[k]])
    }),
    stm_axes(calls, "Semantic Coherence", "Exclusivity"),
    "text", "text", list(means),
    joined = TRUE, name = "Average of each model"
  )
  layers <- list(topics, averages)
  stm_mark(calls, stats::setNames(layers, c(1L, stm_named(calls, "text"))))
}

# topicQuality(): each topic's name written at its two scores.
stm_read_quality <- function(calls, args, value) {
  texts <- lapply(calls[stm_named(calls, "text")], stm_call_args)
  stopifnot(length(texts) > 0L)
  data <- lapply(texts, function(text) {
    list(x = text$x[[1L]], y = text$y[[1L]], label = stm_one_line(text$labels))
  })
  layer <- stm_layer(
    "point", data, stm_axes(calls, "Semantic Coherence", "Exclusivity"),
    "text", "text", texts,
    joined = TRUE
  )
  stm_mark(calls, list("1" = layer))
}

# topicLasso(): a dot per coefficient that is not zero, its label beside it.
stm_read_lasso <- function(calls, args, value) {
  dots <- resolve_xy_args(calls[[stm_named(calls, "plot")]]$args)
  labels <- stm_one_line(stm_call_args(calls[[stm_named(calls, "text")]])$labels)
  stopifnot(length(dots$x) == length(labels))
  data <- lapply(seq_along(labels), function(i) list(x = dots$x[[i]], y = labels[[i]]))
  # stm's default title is the two ends of the axis, not what it measures.
  axes <- if (is.null(args$xlab)) {
    build_axes(x = "Effect on Outcome", y = "Term")
  } else {
    stm_axes(calls, "Effect on Outcome", "Term")
  }
  layer <- stm_layer(
    "dot", data, axes, "points", "use", list(dots),
    joined = TRUE, orientation = "horz"
  )
  stm_mark(calls, list("1" = layer))
}

# plot(topicCorr()): the topics, linked where they are correlated.
stm_read_network <- function(calls, args, value) {
  graph <- resolve_xy_args(calls[[1L]]$args)$x
  ids <- seq_len(igraph::vcount(graph))
  ends <- igraph::as_edgelist(graph, names = FALSE)
  layer <- visnetwork_layer(
    data.frame(id = ids, label = stm_one_line(igraph::vertex_attr(graph, "label"))),
    data.frame(from = ends[, 1L], to = ends[, 2L])
  )
  stopifnot(!is.null(layer))
  layer$axes <- build_axes(x = "Topic")
  circles <- igraph_circles_only(graph, calls[[1L]]$args)
  spec <- list(
    layer = layer[setdiff(names(layer), "id")],
    marks = if (circles) {
      list(element = "symbols-circle", tag = "circle", at = NULL, each = length(ids))
    }
  )
  stm_mark(calls, list("1" = spec))
}

#' Reads a chart of the stm package from what its calls were marked with
#' @keywords internal
#' @noRd
BaseRStmLayerProcessor <- R6::R6Class(
  "BaseRStmLayerProcessor",
  inherit = LayerProcessor,
  public = list(
    process = function(plot, layout, built = NULL, gt = NULL, grob_id = NULL,
                       panel_id = NULL, panel_ctx = NULL, layer_info = NULL) {
      spec <- layer_info$plot_call$maidr_stm
      layer <- spec$layer
      if (!is.null(spec$read_as)) {
        # Read as any such call is, and named as stm means it.
        reader <- BaseRProcessorFactory$new()$create_processor(spec$read_as, layer_info)
        read <- reader$process(plot, layout, built, gt = gt, layer_info = layer_info)
        return(utils::modifyList(read, layer))
      }
      layer$title <- layer$title %||%
        recorded_main_title(layer_info$group$high_call$args)
      layer$selectors <- stm_selectors(
        gt, spec$marks, layer_info$group_index %||% layer_info$index, length(layer$data)
      )
      layer
    },
    needs_reordering = function() FALSE
  )
)

#' The selectors of an stm layer's marks
#'
#' Found by where each is drawn, since other calls draw on the same plot:
#' the zero line of an interval chart is one of its lines, and
#' `add = TRUE` draws one chart's lines after another's.
#'
#' @param gt The drawn grob tree
#' @param marks Where the marks are, from `stm_layer()`; `each` is how many of
#'   them each grob holds, where that is more than one
#' @param plot The plot's number, which the grob names carry
#' @param n How many items the layer has
#' @return A list of selectors, one selector joining them all, or an empty
#'   list where a mark is not found
#' @keywords internal
#' @noRd
stm_selectors <- function(gt, marks, plot, n) {
  if (is.null(gt) || is.null(marks)) {
    return(list())
  }
  if (is.null(marks$at)) {
    # Drawn by calls of their own, all of them the layer's.
    names <- find_graphics_plot_grobs(gt, marks$element, plot)
  } else {
    names <- character()
    for (at in marks$at) {
      found <- graphics_plot_grobs_through(gt, marks$element, plot, at$x, at$y)
      found <- setdiff(found, names)
      if (length(found) == 0L) {
        return(list())
      }
      names <- c(names, found[[1L]])
    }
  }
  if (length(names) == 0L) {
    return(list())
  }
  each <- marks$each
  if (!is.null(each)) {
    if (length(each) != length(names) || sum(each) != n) {
      return(list())
    }
    return(as.list(paste0(
      "g#", rep(names, each), "\\.1 > ", marks$tag, ":nth-of-type(", sequence(each), ")"
    )))
  }
  selectors <- paste0("g#", names, "\\.1 ", marks$tag)
  as.list(if (isTRUE(marks$joined)) paste(selectors, collapse = ", ") else selectors)
}

#' Draw the charts of the stm package accessibly
#'
#' @description
#' maidr reads every chart the stm package (Structural Topic Models) draws.
#' `plot()` of its objects is recorded as any other `plot()` call is: draw
#' the chart, then call [show()] or [save_html()]. stm's charts with a
#' function of their own are drawn by the functions here, which take the
#' arguments of the stm function of the same name, draw what it draws and
#' return what it returns. With interception off ([maidr_off()]) they call
#' it and nothing more.
#'
#' @details
#' stm is a suggested package. Attach it *before* maidr, so that a bare
#' `topicQuality()` or `cloud()` is maidr's; attached after it, call
#' `maidr::topicQuality()`. `plot()` is recorded in either order. A call that
#' names stm, as `stm::topicQuality()`, is not recorded, nor is one of a
#' `plot()` method by its own name, as `plot.STM(fit)`: call `plot(fit)`.
#'
#' What each chart is read as:
#'
#' - `plot()` of an `stm` model: the expected topic proportions as horizontal
#'   bars; `type = "labels"` as the ranked words of each topic;
#'   `type = "perspectives"` as words placed by which topic uses them more;
#'   `type = "hist"` as a histogram per topic, with its median.
#' - `plot()` of an `estimateEffect()`: point estimates with their intervals;
#'   `method = "difference"` as a forest plot against zero;
#'   `method = "continuous"` as a line per topic with its interval, as
#'   `plotTopicLoess()` is.
#' - `plot()` of a `searchK()`, and `plotRemoved()`: a line per panel.
#' - `plot()` of a `topicCorr()`: a network of topics.
#' - `plot()` of a `permutationTest()`: a forest plot of the effect in each
#'   model.
#' - `plot()` of a `multiSTM()`: its histograms and scatter plots.
#' - `plotQuote()` and `plot()` of a `findThoughts()`: each passage, with its
#'   length.
#' - `plotModels()` and `topicQuality()`: a point per topic, by its semantic
#'   coherence and exclusivity.
#' - `topicLasso()`: a dot per term, by its effect.
#' - `cloud()`: the word cloud of a topic.
#' - `toLDAvis()`, which opens a page of its own: see [maidr_ldavis()].
#'
#' @section `cloud()` and lattice:
#' lattice also has a function named `cloud()`, a 3D scatter plot. Given a
#' formula or a matrix, maidr's `cloud()` calls lattice's.
#'
#' @param ... The arguments of the stm function of the same name.
#' @return What the stm function returns.
#' @examples
#' \dontrun{
#' library(stm)
#' library(maidr)
#'
#' prep <- estimateEffect(1:3 ~ treatment, gadarianFit, gadarian)
#' plot(prep, "treatment", method = "pointestimate")
#' show()
#'
#' plot(gadarianFit, type = "perspectives", topics = c(1, 2))
#' show()
#'
#' cloud(gadarianFit, topic = 1)
#' show()
#' }
#' @name stm-charts
NULL

#' @rdname stm-charts
#' @export
plotQuote <- function(...) stm_draw("plotQuote", ...)

#' @rdname stm-charts
#' @export
plotModels <- function(...) stm_draw("plotModels", ...)

#' @rdname stm-charts
#' @export
plotRemoved <- function(...) stm_draw("plotRemoved", ...)

#' @rdname stm-charts
#' @export
plotTopicLoess <- function(...) stm_draw("plotTopicLoess", ...)

#' @rdname stm-charts
#' @export
topicQuality <- function(...) stm_draw("topicQuality", ...)

#' @rdname stm-charts
#' @export
topicLasso <- function(...) stm_draw("topicLasso", ...)

#' @rdname stm-charts
#' @export
cloud <- function(...) {
  # Only the first argument is evaluated here: lattice reads the others from
  # its `data`.
  named <- ...names()
  first <- if (...length() > 0L) tryCatch(..1, error = function(e) NULL)
  if ("stmobj" %in% named || inherits(first, "STM")) {
    return(stm_draw("cloud", ...))
  }
  call <- sys.call()
  call[[1L]] <- quote(lattice::cloud)
  eval.parent(call)
}
