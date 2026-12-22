# Read the data the R widgets hand to the canvas. A canvas has no individual
# DOM elements to use as selectors, and pixel positions carry no data here.
canvas_widget_schema <- function(adapter, widget) {
  x <- widget$x
  tree <- attr(widget, "maidr_hclust", exact = TRUE)
  if (adapter == "wordcloud2") {
    layer <- wordcloud2_layer(x)
  } else if (inherits(tree, "hclust")) {
    # Biblioshiny draws a dendrogram with visNetwork. Its bend points
    # and cut line are extra nodes and edges in the drawing. Walk the
    # original merges that dend2vis() received, in drawn leaf order.
    labels <- tree$labels %||% as.character(seq_along(tree$order))
    layer <- list(
      id = "0", type = "tree", axes = build_axes("Cluster"),
      data = pheatmap_tree_nodes(tree, labels[tree$order])
    )
  } else {
    layer <- visnetwork_layer(x$nodes, x$edges, x$options$edges$arrows)
  }
  if (!length(layer$data)) {
    return(NULL)
  }
  chart <- list(subplots = list(list(list(layers = visnetwork_layers(layer)))))
  if (layer$type == "tree") chart$title <- "Conceptual structure dendrogram"
  if (is.list(x$main) && is_band_text(x$main$text)) {
    chart$title <- trimws(gsub("<[^>]+>", " ", x$main$text))
  }
  chart
}

# The native network view gives a node's degree, components and centrality.
# It derives all nodes from link endpoints, so it would silently lose
# isolates and collapse nodes sharing a label. Retain the node-based view
# for these charts and for exploring edge weights and node attributes.
visnetwork_layers <- function(layer) {
  if (!identical(layer$typeLabel, "Undirected network")) return(list(layer))
  nodes <- layer$data
  labels <- vapply(nodes, "[[", character(1), "label")
  sizes <- vapply(nodes, function(node) length(node$inputs), integer(1))
  if (anyDuplicated(labels) || any(sizes == 0L)) return(list(layer))

  ids <- vapply(nodes, "[[", character(1), "id")
  from <- match(unlist(lapply(nodes, "[[", "inputs")), ids)
  to <- rep(seq_along(nodes), sizes)
  links <- lapply(which(from < to), function(i) {
    list(source = labels[[from[i]]], target = labels[[to[i]]])
  })
  network <- list(id = "0", type = "network", axes = build_axes("Node"), data = links)
  details <- vapply(nodes, function(node) {
    length(node$attributes) > 0 || any(nzchar(unlist(node$inputLabels)))
  }, logical(1))
  if (!any(details)) return(list(network))
  layer$id <- "1"
  layer$name <- "Node details and two-way links"
  list(network, layer)
}

wordcloud2_layer <- function(x) {
  words <- as.character(x$word)
  weights <- x$freq
  if (!is.numeric(weights) || length(words) != length(weights)) {
    return(NULL)
  }
  keep <- which(!is.na(words) & nzchar(trimws(words)) & is.finite(weights) & weights > 0)
  if (!length(keep)) {
    return(NULL)
  }
  list(
    id = "0", type = "word_cloud", axes = build_axes("Term", "Weight"),
    data = lapply(keep, function(i) list(x = words[[i]], y = weights[[i]]))
  )
}

# visNetwork accepts data frames or lists of named rows. Keep a missing
# entry in place, including when just one edge overrides the default arrows.
visnetwork_column <- function(rows, key) {
  if (is.data.frame(rows)) {
    if (key %in% names(rows)) return(as.character(rows[[key]]))
    return(rep(NA_character_, nrow(rows)))
  }
  vapply(rows, function(row) {
    value <- row[[key]]
    if (length(value) == 1L && is.atomic(value)) as.character(value) else NA_character_
  }, character(1), USE.NAMES = FALSE)
}

# An arrow can be specified as "to", "from", "to, from", etc., or as
# nested options, e.g. arrows = list(to = list(enabled = TRUE)).
visnetwork_direction <- function(arrows) {
  enabled <- function(end) {
    if (is.list(arrows)) {
      value <- arrows[[end]]
      return(if (is.list(value)) !identical(value$enabled, FALSE) else isTRUE(value))
    }
    any(grepl(end, as.character(arrows), ignore.case = TRUE))
  }
  as.integer(enabled("to") || enabled("middle")) - as.integer(enabled("from"))
}

# A network can have isolates, identically labelled nodes, edge weights
# and arrows on just some links. directed_graph carries all four. The
# two traversals of an undirected link share one drawn edge (inputEdges).
visnetwork_layer <- function(nodes, edges, arrows = NULL) {
  column <- function(key) visnetwork_column(nodes, key)
  ids <- column("id")
  visible <- which(!is.na(ids) & nzchar(ids) & !column("hidden") %in% "TRUE")
  if (!length(visible) || anyDuplicated(ids[visible])) {
    return(NULL)
  }
  labels <- column("label")
  blank <- is.na(labels) | !nzchar(trimws(labels))
  labels[blank] <- ids[blank]

  edge <- function(key) visnetwork_column(edges, key)
  from <- match(edge("from"), ids[visible])
  to <- match(edge("to"), ids[visible])
  keep <- which(!is.na(from) & !is.na(to) & from != to & !edge("hidden") %in% "TRUE")
  direction <- rep(visnetwork_direction(arrows), length(from))
  overrides <- if (is.data.frame(edges)) edges[["arrows"]] else lapply(edges, "[[", "arrows")
  for (i in seq_along(overrides)) {
    value <- overrides[[i]]
    if (is.list(value) || (length(value) && !is.na(value[[1]]))) {
      direction[i] <- visnetwork_direction(value)
    }
  }

  # Index each incoming edge once, including parallel
  # edges. Keep the actual weight separate from width, a display setting.
  forward <- keep[direction[keep] >= 0L]
  reverse <- keep[direction[keep] <= 0L]
  links <- c(forward, reverse)
  source <- c(from[forward], to[reverse])
  target <- c(to[forward], from[reverse])
  incoming <- split(seq_along(links), factor(target, levels = seq_along(visible)))
  text <- edge("label")
  weight <- edge("weight")
  missing <- is.na(weight)
  weight[missing] <- edge("value")[missing]
  weighted <- !is.na(weight) & nzchar(weight)
  named <- !is.na(text) & nzchar(text)
  text[weighted] <- paste0(
    ifelse(named[weighted], paste0(text[weighted], ", "), ""), "weight ", weight[weighted]
  )
  text[is.na(text)] <- ""

  # The source networks also contain layout, style and HTML tooltip
  # columns. Only carry scalar data attributes the reader can use.
  fields <- c(
    "group", "cluster", "community", "value", "deg", "degree", "year", "year_med", "years",
    "freq", "GCS", "LCS", "DOI", "title_orig", "primary_section", "connections"
  )
  if (is.data.frame(nodes)) fields <- intersect(fields, names(nodes))
  attributes <- lapply(stats::setNames(fields, fields), column)
  # hist2vis splits each paper title over two lines for the hover tooltip.
  if ("title_orig" %in% fields) {
    attributes$title_orig <- gsub(
      "[[:space:]]*<br[[:space:]]*/?>[[:space:]]*", " ", attributes$title_orig,
      ignore.case = TRUE
    )
  }
  data <- lapply(seq_along(visible), function(i) {
    row <- visible[i]
    slots <- incoming[[i]]
    node <- list(
      id = ids[[row]], label = labels[[row]],
      inputs = as.list(ids[visible[source[slots]]]),
      inputEdges = as.list(links[slots]),
      inputLabels = as.list(text[links[slots]])
    )
    values <- lapply(attributes, "[[", row)
    values <- Filter(function(x) !is.na(x) && nzchar(x), values)
    if (length(values)) node$attributes <- values
    node
  })
  list(
    id = "0", type = "directed_graph",
    typeLabel = if (any(direction[keep] != 0L)) "Network" else "Undirected network",
    axes = build_axes("Node"), data = data
  )
}
