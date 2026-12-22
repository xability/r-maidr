#' Launch Biblioshiny with accessible charts
#'
#' Runs the dashboard shipped with the installed version of bibliometrix.
#' MAIDR follows Plotly charts as they are drawn and updated, reads the
#' networks and word clouds from their widgets, and makes the reference
#' matching plots and PRISMA flow diagram keyboard navigable.
#'
#' The integration targets the two-file app in bibliometrix 5.6. The app's
#' own startup checks may install missing dependencies in your R library.
#' While the app runs, the working directory is the installed app directory.
#' The launcher restores your working directory when the app stops.
#' The installed app files and the regular `bibliometrix::biblioshiny()`
#' entry point are unchanged. Use [maidr_bibliometrix()] for analysis
#' results outside the dashboard.
#'
#' @param host IP address to listen on. Defaults to this computer only.
#' @param port TCP port. If the default port 3838 is busy, use `NULL`
#'   to let Shiny choose a free port.
#' @param launch.browser Whether to open a browser, or a function taking
#'   the URL of the running application.
#' @param maxUploadSize Maximum upload size in megabytes.
#' @param max.rows Maximum number of records accepted by Biblioshiny.
#' @param use_cdn Load MAIDR from the CDN, as in [maidr_htmlwidget()].
#'   The default uses the bundled copy.
#' @return The value returned when the Shiny application stops.
#' @examples
#' \dontrun{
#' maidr_biblioshiny()
#' }
#' @export
maidr_biblioshiny <- function(host = getOption("shiny.host", "127.0.0.1"),
                              port = 3838, launch.browser = TRUE,
                              maxUploadSize = 500, max.rows = Inf,
                              use_cdn = FALSE) {
  if (!is.logical(use_cdn) || length(use_cdn) != 1L || is.na(use_cdn)) {
    stop("`use_cdn` must be TRUE or FALSE.", call. = FALSE)
  }
  directory <- biblioshiny_directory()

  # The original scripts source their helpers by relative path. As in
  # runApp(directory), keep that working directory until the app stops.
  old <- setwd(directory)
  on.exit(setwd(old), add = TRUE)
  # Biblioshiny sets this option in server.R using maxUploadSize.
  opts <- options("shiny.maxRequestSize")
  on.exit(options(opts), add = TRUE)
  app <- biblioshiny_app(use_cdn, maxUploadSize, max.rows)
  shiny::runApp(app, host = host, port = port, launch.browser = launch.browser)
}

biblioshiny_directory <- function(directory = system.file("biblioshiny", package = "bibliometrix"),
                                  version = utils::packageVersion("bibliometrix")) {
  if (!nzchar(directory) || version < "5.6.0" ||
      !all(file.exists(file.path(directory, c("ui.R", "server.R"))))) {
    stop("Install bibliometrix 5.6.0 or later with the two-file Biblioshiny app.",
         call. = FALSE)
  }
  directory
}

# Keep UI and server definitions separate, as Shiny does. The server's
# modules inherit renderVisNetwork from this environment, including
# renderers created in observers when readers change the year.
biblioshiny_app <- function(use_cdn, max_upload, max_rows) {
  ui_env <- new.env(parent = globalenv())
  server_env <- new.env(parent = globalenv())
  server <- source("server.R", local = server_env, encoding = "UTF-8")$value
  if (!is.function(server)) {
    stop("Unrecognized Biblioshiny server.", call. = FALSE)
  }
  # Biblioshiny 5.6 clears getWD() recursively at session startup.
  # Keep its reports and temporary files in a fresh session directory.
  server_env$getWD <- biblioshiny_workdir
  if (is.function(server_env$plot.ly)) {
    server_env$plot.ly <- biblioshiny_plotly(server_env$plot.ly)
  }
  renderer <- function(name) {
    draw <- get0(name, envir = server_env, mode = "function")
    if (is.null(draw)) {
      stop("This Biblioshiny installation is missing the ", name, " renderer.",
           call. = FALSE)
    }
    draw
  }
  server_env$renderVisNetwork <- biblioshiny_renderer(
    renderer("renderVisNetwork"), use_cdn
  )
  # visHclust adds elbow vertices and cut lines. Retain the hierarchy
  # before dend2vis adjusts branch lengths for the labels.
  dend <- server_env$dend2vis
  if (is.function(dend)) {
    server_env$dend2vis <- function(hc, ...) {
      widget <- dend(hc, ...)
      if (inherits(hc, "hclust")) attr(widget, "maidr_hclust") <- hc
      widget
    }
  }
  # The cloud uses a namespace-qualified call, so a local binding alone
  # cannot decorate it. Only change the renderer in the in-memory copy.
  server_env$.maidr_cloud <- biblioshiny_renderer(
    renderer("renderWordcloud2"), use_cdn
  )
  server_env$.maidr_static <- biblioshiny_static(use_cdn)
  decorated <- biblioshiny_outputs(body(server))
  if (!decorated$cloud || length(decorated$static) != 3L) {
    warning("Biblioshiny's chart outputs have changed. Some charts may lack MAIDR controls.",
            call. = FALSE)
  }
  body(server) <- decorated$body
  ui_env$plotOutput <- function(outputId, ...) {
    if (outputId %in% decorated$static) {
      return(shiny::uiOutput(outputId))
    }
    shiny::plotOutput(outputId, ...)
  }
  ui <- source("ui.R", local = ui_env, encoding = "UTF-8")$value
  # Load the core before the first reactive output. Its observer also
  # handles namespace-qualified renderPlotly calls and newly added tabs.
  ui <- htmltools::attachDependencies(
    ui, c(maidr_html_dependencies(use_cdn), list(htmltools::htmlDependency(
      "maidr-biblioshiny", "1.0.0", package = "maidr",
      src = "biblioshiny", script = "sparklines.js"
    ))), append = TRUE
  )
  paths <- shiny::shinyAppDir(getwd())$staticPaths
  app <- shiny::shinyApp(ui, server, onStart = function() {
    shiny::shinyOptions(maxUploadSize = max_upload, biblioshiny.max.rows = max_rows)
  })
  # Retain Biblioshiny's images, stylesheets and other www assets.
  app$staticPaths <- paths
  app
}

biblioshiny_workdir <- function() {
  session <- shiny::getDefaultReactiveDomain()
  path <- session$userData$maidr_biblioshiny_dir
  if (is.null(path)) {
    path <- tempfile("maidr-biblioshiny-")
    session$userData$maidr_biblioshiny_dir <- path
    session$onSessionEnded(function() unlink(path, recursive = TRUE))
  }
  if (!dir.exists(path)) dir.create(path, mode = "0700")
  path
}

# Only substitute direct output assignments with a matching renderer. A
# new plotOutput or a download calling the same drawing code remains intact.
biblioshiny_outputs <- function(code) {
  static <- character()
  cloud <- FALSE
  for (i in seq_along(code)[-1L]) {
    assignment <- code[[i]]
    if (!is.call(assignment) || !identical(assignment[[1]], quote(`<-`))) next
    lhs <- assignment[[2]]
    rhs <- assignment[[3]]
    if (!is.call(lhs) || !identical(lhs[[1]], quote(`$`)) ||
        !identical(lhs[[2]], quote(output)) || !is.call(rhs)) next

    id <- as.character(lhs[[3]])
    if (id == "wordcloud" && identical(rhs[[1]], quote(wordcloud2::renderWordcloud2))) {
      code[[i]][[3]][[1]] <- quote(.maidr_cloud)
      cloud <- TRUE
    }
    if (id %in% c("prismaPlotOutput", "refMatch_clusterSizePlot", "refMatch_variantsPlot") &&
        identical(rhs[[1]], quote(renderPlot))) {
      code[[i]][[3]][[1]] <- quote(.maidr_static)
      static <- c(static, id)
    }
  }
  list(body = code, static = static, cloud = cloud)
}

biblioshiny_renderer <- function(renderer, use_cdn) {
  force(renderer)
  function(expr, env = parent.frame(), quoted = FALSE) {
    if (!quoted) expr <- substitute(expr)
    draw <- shiny::installExprFunction(expr, "draw", env, quoted = TRUE)
    renderer({
      widget <- draw()
      if (inherits(widget, "htmlwidget")) maidr_htmlwidget(widget, use_cdn) else widget
    })
  }
}

# Biblioshiny 5.6 embeds reorder(substr(...)) inside coord_flip(). The bar
# reader needs a named category column to pair each reference with its count.
biblioshiny_reference_bars <- function(plot) {
  d <- plot$data
  if (!inherits(plot$coordinates, "CoordFlip") ||
      !all(c("CR_canonical", "n_variants") %in% names(d))) return(plot)
  labels <- substr(d$CR_canonical, 1L, 40L)
  # Two citations can share their first 40 characters. Keep them distinct.
  shared <- duplicated(labels) | duplicated(labels, fromLast = TRUE)
  labels[shared] <- as.character(d$CR_canonical[shared])
  d$reference <- stats::reorder(labels, d$n_variants)
  plot$data <- d[order(d$reference), , drop = FALSE]
  .data <- rlang::.data
  plot$mapping <- ggplot2::aes(x = .data$n_variants, y = .data$reference)
  plot$coordinates <- ggplot2::coord_cartesian()
  plot + ggplot2::labs(x = plot$labels$y, y = "Reference")
}

biblioshiny_static <- function(use_cdn) {
  function(expr) {
    scope <- new.env(parent = parent.frame())
    # Intercept only this reactive's call. The original draw function is
    # also used by the app's PNG download and spreadsheet report.
    scope$drawPrismaFlowDiagram <- function(...) {
      draw <- get("drawPrismaFlowDiagram", envir = parent.env(scope))
      params <- list(...)
      svg <- biblio_svg(grid::grid.grabExpr(do.call(draw, params)),
                        list(biblioshiny_prisma(params)), "PRISMA flow diagram")
      htmltools::HTML(create_maidr_iframe(svg, height = "750px", use_cdn = use_cdn))
    }
    draw <- shiny::installExprFunction(substitute(expr), "draw", scope, quoted = TRUE)
    shiny::renderUI({
      chart <- draw()
      if (inherits(chart, "ggplot")) {
        maidr_widget(biblioshiny_reference_bars(chart), use_cdn)
      } else chart
    })
  }
}

# Every step branches from the previous remaining count. A zero exclusion
# is a real observation, which a Sankey ribbon of width zero would hide.
biblioshiny_prisma <- function(p) {
  node <- function(id, label, count, inputs = list(), extra = list()) {
    list(id = id, label = label, inputs = inputs,
         attributes = c(list(Records = count), extra))
  }
  query <- if (nzchar(trimws(p$query))) list(Query = p$query) else list()
  nodes <- list(node("db", p$db_name, p$n_total, extra = query))
  total <- p$n_total
  sources <- list("db")
  if (nzchar(trimws(p$other_source)) && p$n_other > 0) {
    nodes$other <- node("other", p$other_source, p$n_other)
    total <- total + p$n_other
    sources <- c(sources, list("other"))
  }
  nodes$total <- node("total", "Total retrieved", total, sources)
  previous <- "total"
  for (i in seq_len(nrow(p$steps))) {
    step <- p$steps[i, ]
    current <- paste0("remaining", i)
    criteria <- if (nzchar(trimws(step$values))) list(Filter = step$values) else list()
    if (is_band_text(step$phase)) criteria$Phase <- step$phase
    nodes[[current]] <- node(current, paste("After", step$criterion),
                             step$n_remaining, list(previous), criteria)
    nodes[[length(nodes) + 1L]] <- node(paste0("excluded", i),
      paste("Excluded by", step$criterion), step$n_excluded, list(previous))
    previous <- current
  }
  nodes$included <- node("included", "Studies included", p$n_included, list(previous))
  list(type = "directed_graph", diagramType = "flowchart", data = unname(nodes),
       axes = list(x = list(label = "Screening stage")))
}
