# Both readers pass the points in the order of the SVG marks, with the
# channel vectors already subset to those same rows. Keep the legend order
# independent of this order: a facet can lack the very first group.
scatter_channels <- function(layer, z = NULL, z_label = NULL, group = NULL,
                             group_label = NULL, levels = NULL) {
  n <- length(layer$data)
  if (!is.null(z)) {
    stopifnot(is.numeric(z), length(z) == n)
    if (any(is.finite(z))) {
      layer$axes$z <- list(label = z_label %||% "Z")
    }
  }
  if (!is.null(group)) {
    stopifnot(length(group) == n)
    if (is.null(levels)) {
      levels <- if (is.factor(group)) base::levels(group) else unique(group)
    }
    levels <- unique(trimws(as.character(levels)))
    levels <- levels[!is.na(levels) & nzchar(levels)]
    group <- trimws(as.character(group))
    if (length(levels)) {
      layer$scatterGroups <- list(label = group_label, levels = as.list(levels))
    }
  }
  if (!is.null(z) || !is.null(group)) {
    layer$data <- lapply(seq_len(n), function(i) {
      point <- layer$data[[i]]
      if (!is.null(z) && is.finite(z[[i]])) point$z <- z[[i]]
      if (!is.null(group) && !is.na(group[[i]]) && nzchar(group[[i]])) {
        point$zGroup <- group[[i]]
      }
      point
    })
  }
  layer
}

# The All layer already owns highlight copies of these SVG marks when the
# reader opens a subset. Counting the copies as data breaks point navigation.
scatter_original_marks <- function(selector) {
  paste0(selector, ":not([data-maidr-owned])")
}

# Keep each named layer usable in readers that predate zGroup. The All
# layer and its subsets share axes and group metadata. Newer readers
# recognise views = FALSE and do not expand these layers a second time.
point_group_layers <- function(result, groups, present, indices = seq_along(groups)) {
  result$type <- "point"
  result$name <- "All"
  result$scatterGroups$views <- FALSE
  result$data <- lapply(result$data, function(point) {
    point$color <- NULL
    point
  })

  # Both ggplot2 and Base R draw one grob. The export can leave gaps
  # in its mark numbers where Base R skipped missing coordinates.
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
      ids <- paste0("#", container, "\\.", indices[at])
      list(paste(scatter_original_marks(ids), collapse = ", "))
    }
    layer
  })
  list(multi_layer = TRUE, layers = c(list(result), layers))
}
