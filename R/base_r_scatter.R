# Numeric colour codes are palette indices. Only the alpha component
# measures opacity. A colour's RGB value is never a distance.
scatter_rgba <- function(col) {
  if (!length(col) || !is.atomic(col) || is.expression(col)) return(NULL)
  if (is.factor(col)) col <- as.integer(col)
  tryCatch(grDevices::col2rgb(col, alpha = TRUE), error = function(e) NULL)
}

# Resolve a key only if its entries identify points unambiguously. A single
# legend can use a shared outline and different fills, or identical colours
# and different symbols. Varying opacity need not change the group.
base_scatter_key <- function(args, styles) {
  labels <- args[["legend"]] %||% args[["y"]]
  if (!is.character(labels) && !is.factor(labels) && !is.numeric(labels)) return(NULL)
  labels <- trimws(as.character(labels))
  n <- length(labels)
  if (n < 2L || anyNA(labels) || any(!nzchar(labels))) return(NULL)

  paint <- function(col) {
    rgba <- scatter_rgba(col)
    if (!is.null(rgba)) {
      grDevices::rgb(rgba[1, ], rgba[2, ], rgba[3, ], maxColorValue = 255)
    }
  }
  key <- list(col = args[["col"]], bg = args[["pt.bg"]] %||% args[["fill"]],
              pch = args[["pch"]])
  drawn <- named <- NULL
  for (field in names(key)) {
    values <- key[[field]]
    if (!length(values) || !is.atomic(values) || is.expression(values)) next
    convert <- if (field == "pch") as.character else paint
    entries <- convert(rep_len(values, n))
    marks <- convert(styles[[field]])
    if (length(unique(entries)) < 2L || !length(marks)) next
    drawn <- paste(drawn, marks)
    named <- paste(named, entries)
  }
  if (is.null(named) || anyDuplicated(named)) return(NULL)
  at <- match(drawn, named)
  if (anyNA(at)) return(NULL)

  # Matching captions do not turn two distinct keys into a single group.
  labels <- make.unique(labels, sep = " ")
  title <- args[["title"]]
  list(
    group = factor(labels[at], levels = labels),
    label = if (is.character(title) && length(title) == 1L) title
  )
}

base_scatter_groups <- function(layer_info, styles, rows, n) {
  for (call in layer_info[["group"]]$low_calls) {
    if (identical(call$function_name, "legend") && !isTRUE(call$overlay)) {
      key <- base_scatter_key(call$args, styles)
      if (!is.null(key)) return(key)
    }
  }
  # Colours written as `km$cluster` name the clusters they stand for.
  clusters <- base_scatter_clusters(layer_info$plot_call, styles, rows, n)
  if (!is.null(clusters)) return(clusters)
  # A factor or a named palette such as colours[species] already carries
  # names. Never infer categories from arbitrary unlabelled paint values.
  args <- layer_info$plot_call$args
  for (field in c("col", "bg", "pch")) {
    values <- args[[field]]
    if (!is.atomic(values) || is.expression(values) || length(values) != n ||
        is.null(styles[[field]])) next
    if (is.factor(values)) return(list(group = values[rows]))
    labels <- names(values)
    if (!is.null(labels) && !anyNA(labels) && all(nzchar(labels)) &&
        length(unique(labels)) > 1L) {
      pairs <- unique(data.frame(label = labels, value = unname(values)))
      if (!anyDuplicated(pairs$label) && !anyDuplicated(pairs$value)) {
        return(list(group = factor(labels[rows], levels = unique(labels))))
      }
    }
  }
  NULL
}

base_scatter_layer <- function(layer, layer_info, gt) {
  call <- layer_info$plot_call
  n <- length(layer$data)
  if (!n || !isTRUE(call$function_name %in% c("plot", "points"))) return(layer)

  styles <- base_scatter_styles(layer_info, gt, layer$selectors, n)
  drawn <- vapply(layer$data, function(p) is.finite(p$x) && is.finite(p$y), logical(1))
  if (!is.null(styles$pch)) drawn <- drawn & !is.na(styles$pch)
  rows <- which(drawn)
  layer$data <- layer$data[rows]
  styles <- lapply(styles, function(values) values[rows])

  # The explicit channels are kept on the call, never in its replayed
  # arguments. For a relative size cue, report the actual plotted size,
  # not the original measurement that might have been rescaled to draw it.
  mapping <- call$maidr_scatter
  z <- mapping$z[rows]
  z_label <- mapping$z_label
  if (is.null(z)) {
    size <- styles$cex
    if (is.numeric(size) && length(unique(size[is.finite(size)])) > 1L) {
      z <- size
      z_label <- "Point size"
    } else {
      for (field in c("col", "bg")) {
        colours <- styles[[field]]
        if (length(unique(colours[!is.na(colours)])) < 2L) next
        rgba <- scatter_rgba(colours)
        if (is.null(rgba)) next
        alpha <- unname(rgba[4, ] / 255)
        alpha[is.na(colours)] <- NA_real_
        if (length(unique(alpha[is.finite(alpha)])) > 1L) {
          z <- alpha
          z_label <- "Opacity"
          break
        }
      }
    }
  }

  group <- mapping$group[rows]
  group_label <- mapping$group_label
  if (is.null(group)) {
    key <- base_scatter_groups(layer_info, styles, rows, n)
    group <- key$group
    group_label <- group_label %||% key$label
  }
  layer <- scatter_channels(layer, z, z_label, group, group_label)
  if (!is.null(group)) {
    groups <- trimws(as.character(group))
    present <- unlist(layer$scatterGroups$levels, use.names = FALSE)
    present <- present[present %in% groups]
    if (!anyNA(groups) && all(nzchar(groups)) &&
        length(present) > 1L && length(present) <= 256L) {
      return(point_group_layers(layer, groups, present, rows))
    }
  }
  layer
}
