#' Explore bibliometrix charts with MAIDR
#'
#' Open all the figures in a bibliometrix result together. Each figure has
#' a heading. Tab to a chart to explore it with the MAIDR keyboard commands.
#'
#' @param x An analysis from `bibliometrix::biblioAnalysis()`, a list of
#'   plots or results, or a single ggplot, igraph, bibliodendrogram or
#'   supported htmlwidget. A growth table from `KeywordGrowth()` or
#'   `sourceGrowth()` must have a numeric Year column first.
#' @param use_cdn Use the MAIDR script from the CDN as in [maidr_htmlwidget()].
#'   Defaults to the bundled script.
#' @details
#' For an analysis, bibliometrix draws its default plots on a temporary
#' device. For a custom ranking size, pass the plots returned by
#' `plot(analysis, k = 20, pause = FALSE)`. Missing plots are skipped.
#'
#' Pass a whole result from `networkPlot()`, `histPlot()`, `thematicMap()`,
#' `couplingMap()`, `conceptualStructure()` or `thematicEvolution()` to
#' include its networks, maps or tree. Thematic evolution uses the package's
#' default flows. To choose a threshold, pass the resulting plot instead.
#' Author production, trend topics, dominance, Lotka and Bradford plots and
#' reference publication year spectroscopy use the values in the plot data.
#' Growth and life cycle plots are reconstructed from their result tables.
#' Some plots have no mark selectors, so keyboard exploration works without
#' a visual outline. For an individual widget, [maidr_htmlwidget()] keeps
#' its original widget class.
#' @return A browsable HTML object. Print it to view the charts or save
#'   the page and its dependencies with [htmltools::save_html()].
#' @examples
#' \dontrun{
#' data(scientometrics, package = "bibliometrixData")
#' analysis <- bibliometrix::biblioAnalysis(scientometrics)
#' maidr_bibliometrix(analysis)
#' authors <- bibliometrix::authorProdOverTime(scientometrics, graph = FALSE)
#' topics <- bibliometrix::fieldByYear(scientometrics, graph = FALSE)
#' page <- maidr_bibliometrix(list(authors, topics))
#' htmltools::save_html(page, "figures.html")
#' }
#' @export
maidr_bibliometrix <- function(x, use_cdn = FALSE) {
  if (!is.logical(use_cdn) || length(use_cdn) != 1L || is.na(use_cdn)) {
    stop("`use_cdn` must be TRUE or FALSE.", call. = FALSE)
  }
  force(x)
  # plot.bibliometrix prints the figures before returning them. Keep those
  # side effects off the user's device and out of the interactive viewer.
  old <- options(maidr.ggplot2 = FALSE, maidr.base_r = FALSE)
  on.exit(options(old), add = TRUE)
  device <- open_measuring_device()
  on.exit(grDevices::dev.off(device), add = TRUE)

  charts <- biblio_charts(x, use_cdn)
  if (!length(charts)) {
    stop("No supported bibliometrix charts found in `x`.", call. = FALSE)
  }
  page <- htmltools::tagList(charts)
  deps <- c(maidr_html_dependencies(use_cdn), list(maidr_knitr_dependency()))
  htmltools::browsable(htmltools::attachDependencies(page, deps))
}

# Always return a list of sections. Stop at plot objects and data frames,
# which are themselves lists. Do not traverse fitted models, plot internals,
# network export copies, alternate Shiny copies or unplotted source tables.
biblio_charts <- function(x, use_cdn, heading = "Bibliometric chart", period = NULL) {
  with_period <- function(title) {
    if (is.null(period)) title else paste(title, period)
  }
  section <- function(title, chart) {
    list(htmltools::tags$section(htmltools::tags$h2(title), chart))
  }
  if (inherits(x, "htmlwidget")) {
    # The page already loads MAIDR, which detects Plotly on its own. A
    # generic scatter hook would use marker diameters before the core can
    # read the term and its contribution. Keep any user-supplied hook.
    if (inherits(x, "plotly")) return(section(heading, x))
    return(section(heading, maidr_htmlwidget(x, use_cdn)))
  }
  if (inherits(x, "ggplot")) {
    title <- x$labels$title
    title <- with_period(if (is_band_text(title)) title else heading)
    layers <- biblio_plot_layers(x)
    if (length(layers)) {
      svg <- biblio_svg(x, layers, title)
    } else {
      # The logo in plot.bibliometrix is an annotation_custom raster.
      # It alone would trigger the static-image fallback for all five plots.
      x$layers <- Filter(function(layer) {
        !(inherits(layer$geom, "GeomCustomAnn") &&
          inherits(layer$geom_params$grob, "rastergrob"))
      }, x$layers)
      svg <- create_maidr_html(x, shiny = TRUE, use_cdn = use_cdn)
      if (!grepl("maidr-data=", svg, fixed = TRUE)) return(section(title, svg))
    }
    return(section(title, biblio_inline(svg, title)))
  }
  if (inherits(x, "bibliodendrogram")) {
    tree <- stats::as.hclust(x$dend)
    title <- "Conceptual structure dendrogram"
    if (length(x$line) == 1L && is.finite(x$line)) {
      title <- paste(title, "cut at", pheatmap_tree_height(x$line))
    }
    nodes <- pheatmap_tree_nodes(tree, labels(x$dend))
    layer <- list(type = "tree", axes = build_axes("Cluster"), data = nodes)
    draw <- function() {
      graphics::plot(x$dend)
      if (length(x$line)) graphics::abline(h = x$line, lty = 2)
    }
    return(section(title, biblio_inline(biblio_svg(draw, list(layer), title), title)))
  }
  history <- is.list(x) && !inherits(x, "igraph") &&
    inherits(x[["net"]], "igraph") && "graph.data" %in% names(x)
  if (history || inherits(x, "igraph")) {
    graph <- if (history) x$net else x
    if (!requireNamespace("igraph", quietly = TRUE)) {
      stop("Install igraph to explore a network.", call. = FALSE)
    }
    if (!igraph::vcount(graph)) return(list())
    title <- igraph::graph_attr(graph, "main")
    # networkPlot() uses "Plot" when the caller supplies no title.
    if (!is_band_text(title) || title == "Plot") title <- heading
    if (history) title <- "Historical Direct Citation Network"
    title <- with_period(title)
    draw <- if (history && inherits(x$g, "ggplot")) x$g else function() graphics::plot(graph)
    layers <- visnetwork_layers(biblio_network(graph, if (history) x$graph.data))
    return(section(title, biblio_inline(biblio_svg(draw, layers, title), title)))
  }
  if (inherits(x, "bibliometrix") ||
      (is.list(x) && all(c("TM", "Nodes", "Edges") %in% names(x)))) {
    if (!requireNamespace("bibliometrix", quietly = TRUE)) {
      stop("Install bibliometrix to draw the analysis plots.", call. = FALSE)
    }
    if (inherits(x, "bibliometrix")) {
      x <- graphics::plot(x, pause = FALSE)
    } else {
      # The same terms may recur. Name both the map and the network by
      # period, in the same order plotThematicLayers uses for the planes.
      periods <- sort(unique(x$Nodes$group))
      views <- list("Thematic layers" = bibliometrix::plotThematicLayers(x))
      if (nrow(x$Edges) > 0L) {
        flow <- bibliometrix::plotThematicEvolution(x$Nodes, x$Edges)
        views <- c(list("Thematic evolution" = flow), views)
      }
      by_period <- lapply(seq_along(x$TM), function(i) {
        biblio_charts(x$TM[[i]], use_cdn, period = periods[i])
      })
      return(c(biblio_charts(views, use_cdn), unlist(by_period, recursive = FALSE)))
    }
  }
  if (is.data.frame(x)) {
    if (!identical(names(x)[1], "Year") || ncol(x) < 2L || !nrow(x) ||
        !all(vapply(x, is.numeric, logical(1)))) return(list())
    return(biblio_charts(biblio_growth(x), use_cdn))
  }
  if (!is.list(x) || is.object(x)) return(list())
  if (all(c("complete_curve", "data", "parameters_real_years", "residuals") %in% names(x))) {
    x <- biblio_life_cycle(x)
  }

  # A result and a user-defined group of results are both ordinary lists.
  # A name like "map" can occur at either level. Only skip alternate
  # renderings when the corresponding original plot is present.
  fields <- c(
    graph = "Network", map = "Thematic map", g = "Productivity", net = "Network",
    spectroscopy = "Reference publication year spectroscopy",
    graph_terms = "Conceptual structure", graph_dendogram = "Dendrogram",
    graph_documents_Contrib = "Top contributing documents",
    graph_documents_TC = "Most cited documents", subgraphs = "Cluster networks"
  )
  if (inherits(x[["graph"]], c("ggplot", "igraph"))) {
    x <- x[!names(x) %in% c("graph_pajek", "graph_shiny")]
  }
  if (inherits(x[["g"]], "ggplot")) x <- x[names(x) != "g_shiny"]
  # rpysTable starts with Year and numeric columns, just like a growth
  # table. These are the source values for the spectroscopy plot above.
  if (inherits(x[["spectroscopy"]], "ggplot")) x <- x[names(x) != "rpysTable"]
  result <- lapply(seq_along(x), function(i) {
    name <- names(x)[i]
    if (!is_band_text(name)) name <- heading
    if (name %in% names(fields)) name <- fields[[name]]
    biblio_charts(x[[i]], use_cdn, name, period)
  })
  unlist(result, recursive = FALSE, use.names = FALSE)
}

# The same SVG exporter as show(), with a layer reading chart-specific
# semantics (e.g. a thematic map's untransformed frequencies).
biblio_svg <- function(plot, layers, title) {
  if (grDevices::dev.cur() == 1L) {
    device <- open_measuring_device()
    on.exit(grDevices::dev.off(device))
  }
  for (i in seq_along(layers)) layers[[i]]$id <- i
  panel <- list(id = paste0("maidr-subplot-", generate_unique_id()), layers = layers)
  figure <- list(
    id = paste0("maidr-plot-", generate_unique_id()), title = title,
    subplots = list(list(panel))
  )
  figure <- with_hover_mode(figure, resolve_hover_mode())
  svg <- create_enhanced_svg(ggplotify::as.grob(plot), figure)
  paste(svg, collapse = "\n")
}

# Share the page's script, prefix every figure's ids, and hand the SVG to
# the inline binding so auto-detection of Plotly on the same page stays on.
biblio_inline <- function(svg, title) {
  doc <- inline_prefix_svg_document(svg, inline_id_prefix())
  xml2::xml_attr(doc, "role") <- "img"
  xml2::xml_attr(doc, "aria-label") <- title
  xml2::xml_attr(doc, "class") <- "maidr-knitr-svg"
  xml2::xml_attr(doc, "data-maidr-knitr") <- xml2::xml_attr(doc, "maidr-data")
  xml2::xml_attr(doc, "maidr-data") <- NULL
  htmltools::tags$div(class = "maidr-knitr", htmltools::HTML(inline_svg_markup(doc)))
}

biblio_network <- function(graph, papers = NULL) {
  # Numeric ids are local to the graph. In particular, histPlot's vertex
  # attribute named id is display text and may be shared by many articles.
  ids <- seq_len(igraph::vcount(graph))
  nodes <- data.frame(id = ids, label = igraph::vertex_attr(graph, "name") %||% ids)
  nodes$cluster <- igraph::vertex_attr(graph, "community")
  nodes$deg <- igraph::vertex_attr(graph, "deg")
  nodes$years <- igraph::vertex_attr(graph, "years")
  nodes$title_orig <- igraph::vertex_attr(graph, "title")
  if (is.data.frame(papers) && "Label" %in% names(papers)) {
    at <- match(nodes$label, papers$Label)
    for (field in intersect(c("LCS", "GCS", "DOI"), names(papers))) {
      nodes[[field]] <- papers[[field]][at]
    }
  }
  ends <- igraph::as_edgelist(graph, names = FALSE)
  edges <- data.frame(from = ends[, 1], to = ends[, 2])
  edges$weight <- igraph::edge_attr(graph, "weight")
  arrows <- if (igraph::is_directed(graph)) "to"
  visnetwork_layer(nodes, edges, arrows)
}
