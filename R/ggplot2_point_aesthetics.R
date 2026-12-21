# Read a point's measure and category independently. ggplot2's built frame
# holds paint colours, glyph codes and radii. The source data holds the
# quantities the legend names. Resolve them once for the whole layer so
# panel filtering and dropped rows can use the same indices as x and y.
point_mappings <- function(plot, built, index) {
  layer <- plot$layers[[index]]
  plain <- identical(class(layer$geom)[1], "GeomPoint")
  # Volcano and Manhattan use the same point processor. They already
  # declare their own regions, so keep their existing colour reading.
  channels <- if (plain) {
    c("colour", "fill", "shape", "size", "alpha", "group")
  } else {
    "colour"
  }
  mapping <- built$plot$layers[[index]]$computed_mapping
  channels <- intersect(
    channels, setdiff(names(mapping), names(layer$aes_params))
  )
  if (!length(channels)) {
    return(list())
  }
  # The build has already scaled the aesthetics. Resolve the layer's own
  # source again, including any data function, once per extraction so all
  # mapped channels share the same rows and we avoid a call per channel.
  data <- tryCatch(layer$layer_data(plot$data), error = function(e) NULL)
  if (!is.data.frame(data) || nrow(data) != nrow(built$data[[index]])) {
    return(list())
  }

  result <- list()
  for (channel in channels) {
    # A literal inside aes(), like colour = "blue", is not a variable.
    expr <- mapping[[channel]]
    if (rlang::is_syntactic_literal(rlang::get_expr(expr))) {
      next
    }
    values <- tryCatch(rlang::eval_tidy(expr, data), error = function(e) NULL)
    if (!is.atomic(values) || !is.null(dim(values)) ||
        length(values) != nrow(data)) {
      next
    }
    scale <- built$plot$scales$get_scales(channel)
    if (inherits(
      scale, c("ScaleDiscreteIdentity", "ScaleContinuousIdentity")
    )) {
      next
    }
    if (channel == "colour") {
      result$color <- as.character(values)
    }
    discrete <- channel == "group" ||
      (!is.null(scale) && isTRUE(scale$is_discrete()))
    if (plain && discrete && is.null(result$group)) {
      legend <- point_group_legend(values, scale)
      if (length(legend$levels)) {
        result$group <- legend$values
        result$levels <- legend$levels
        result$group_label <- resolve_legend_label(plot, built, channel, index)
      }
    } else if (!discrete && channel != "shape" && is.null(result$z) &&
               is.numeric(values) && any(is.finite(values))) {
      result$z <- as.numeric(values)
      result$z_label <- resolve_legend_label(plot, built, channel, index)
    }
  }
  result
}

# Breaks give the order of the legend, which may differ from the scale
# limits. A point still belongs to its category when a break was suppressed.
point_group_legend <- function(values, scale) {
  groups <- as.character(values)
  groups[is.na(values) | !nzchar(trimws(groups))] <- NA_character_
  breaks <- tryCatch(scale$get_breaks(), error = function(e) NULL)
  labels <- as.character(
    tryCatch(scale$get_labels(breaks), error = function(e) NULL)
  )
  breaks <- as.character(breaks)
  if (length(labels) != length(breaks)) {
    labels <- breaks
  }
  limits <- if (is.null(scale)) {
    if (is.factor(values)) {
      levels(values)
    } else {
      as.character(sort(unique(values)))
    }
  } else {
    as.character(scale$get_limits())
  }
  keys <- unique(c(breaks, limits, groups))
  keys <- keys[!is.na(keys) & keys %in% groups]
  names <- labels[match(keys, breaks)]
  missing <- is.na(names) | !nzchar(trimws(names))
  names[missing] <- keys[missing]
  # Two matching captions must not silently merge two different groups.
  duplicate <- duplicated(names) | duplicated(names, fromLast = TRUE)
  names[duplicate] <- paste0(names[duplicate], " (", keys[duplicate], ")")
  list(values = names[match(groups, keys)], levels = names)
}

# Keep each named layer usable in readers that predate zGroup. The All
# layer and its subsets share axes and group metadata. Newer readers
# recognise views = FALSE and do not expand these layers a second time.
point_group_layers <- function(result, groups, present) {
  result$type <- "point"
  result$name <- "All"
  result$scatterGroups$views <- FALSE
  result$data <- lapply(result$data, function(point) {
    point$color <- NULL
    point
  })

  # ggplot2 draws the points in one grob, in row order. Its <use> elements
  # are numbered by their place among all the marks, before grouping.
  selectors <- result$selectors
  container <- NULL
  if (length(selectors) == 1L && grepl("^g#.* > use$", selectors[[1]])) {
    container <- sub("^g#(.*) > use$", "\\1", selectors[[1]])
  }
  layers <- lapply(present, function(level) {
    at <- which(groups == level)
    layer <- result
    layer$name <- group_layer_name(level, result$scatterGroups$label)
    layer$data <- result$data[at]
    layer$selectors <- if (is.null(container)) {
      list()
    } else {
      list(paste0("#", container, "\\.", at, collapse = ", "))
    }
    layer
  })
  list(multi_layer = TRUE, layers = c(list(result), layers))
}
