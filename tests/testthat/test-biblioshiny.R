test_that("PRISMA keeps both sources, criteria, zero exclusions and the final cohort", {
  p <- list(
    db_name = "WoS", query = "visualization", n_total = 18,
    other_source = "Manual search", n_other = 2,
    steps = data.frame(
      phase = c("Screening", "Eligibility"), criterion = c("Language", "Year"),
      values = c("Korean", ""), n_remaining = c(17, 17), n_excluded = c(3, 0)
    ),
    n_included = 17
  )
  nodes <- maidr:::biblioshiny_prisma(p)$data
  expect_null(names(nodes))
  expect_equal(nodes[[1]]$attributes$Query, "visualization")
  expect_equal(nodes[[3]]$inputs, list("db", "other"))
  expect_equal(nodes[[3]]$attributes$Records, 20)
  expect_equal(nodes[[4]]$attributes$Filter, "Korean")
  expect_equal(nodes[[6]]$attributes$Phase, "Eligibility")
  expect_equal(nodes[[7]]$inputs, list("remaining1"))
  expect_equal(nodes[[7]]$attributes$Records, 0)
  expect_equal(nodes[[8]]$inputs, list("remaining2"))
  expect_equal(nodes[[8]]$attributes$Records, 17)

  p$steps <- data.frame()
  p$n_other <- 0
  p$n_included <- 18
  short <- maidr:::biblioshiny_prisma(p)$data
  expect_length(short, 3L)
  expect_equal(short[[3]]$inputs, list("total"))
})

test_that("only matching Biblioshiny renderers are decorated", {
  code <- quote({
    output$refMatch_variantsPlot <- renderPlot(draw())
    output$wordcloud <- wordcloud2::renderWordcloud2(cloud())
    output$unrelated <- renderPlot(draw())
    output$prismaPlotOutput <- renderUI(draw())
    output$save <- downloadHandler(content = function(path) draw())
  })
  result <- maidr:::biblioshiny_outputs(code)
  expect_true(result$cloud)
  expect_equal(result$static, "refMatch_variantsPlot")
  expect_identical(result$body[[2]][[3]], quote(.maidr_static(draw())))
  expect_identical(result$body[[3]][[3]], quote(.maidr_cloud(cloud())))
  for (i in 4:6) expect_identical(result$body[[i]], code[[i]])
  expect_error(maidr_biblioshiny(use_cdn = NA), "must be TRUE or FALSE")
})

test_that("Biblioshiny checks the version and files before starting the app", {
  directory <- tempfile()
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  check <- maidr:::biblioshiny_directory
  expect_error(check(""), "5.6.0 or later", fixed = TRUE)
  expect_error(check(directory, numeric_version("5.6.0")), "two-file")
  file.create(file.path(directory, c("ui.R", "server.R")))
  expect_error(check(directory, numeric_version("5.5.9")), "5.6.0 or later", fixed = TRUE)
  expect_identical(check(directory, numeric_version("5.6.0")), directory)
})

test_that("an installed Biblioshiny server still exposes the expected chart outputs", {
  skip_on_cran()
  skip_if_not_installed("bibliometrix", "5.6.0")
  path <- system.file("biblioshiny", "server.R", package = "bibliometrix")
  # Parsing alone avoids the app's automatic installation of extra packages.
  statements <- parse(path, keep.source = FALSE)
  server <- Filter(function(s) {
    is.call(s) && identical(s[[1]], quote(`<-`)) && identical(s[[2]], quote(server))
  }, as.list(statements))
  expect_length(server, 1)
  decorated <- maidr:::biblioshiny_outputs(server[[1]][[3]][[3]])
  expect_setequal(decorated$static, c("refMatch_clusterSizePlot",
                                     "refMatch_variantsPlot", "prismaPlotOutput"))
  names <- all.names(decorated$body)
  expect_true(all(c(".maidr_cloud", "renderVisNetwork", "renderPlotly") %in% names))
})

test_that("the widget wrapper evaluates a reactive once per render in the server scope", {
  # Same calling convention as renderVisNetwork() and renderWordcloud2().
  render <- function(expr, env = parent.frame(), quoted = FALSE) {
    f <- shiny::installExprFunction(substitute(expr), "f", env, quoted = TRUE)
    f
  }
  wrapped <- maidr:::biblioshiny_renderer(render, FALSE)
  hits <- 0
  draw <- wrapped({
    hits <<- hits + 1
    if (hits == 1L) return(NULL)
    htmlwidgets::createWidget("wordcloud2", list(word = "design", freq = hits),
                              package = "wordcloud2")
  })
  expect_equal(hits, 0)
  expect_null(draw())
  widget <- draw()
  expect_equal(hits, 2)
  expect_equal(widget$jsHooks$render[[1]]$data$adapter, "wordcloud2")
  expect_equal(widget$x$freq, 2)
})

test_that("each Biblioshiny session gets a private scratch directory", {
  session <- shiny::MockShinySession$new()
  on.exit(session$close())
  path <- shiny::withReactiveDomain(session, maidr:::biblioshiny_workdir())
  expect_true(dir.exists(path))
  # On Windows dirname() converts backslashes even when tempdir() mixes both.
  expect_identical(normalizePath(dirname(path)), normalizePath(tempdir()))
  unlink(path, recursive = TRUE)
  again <- shiny::withReactiveDomain(session, maidr:::biblioshiny_workdir())
  expect_identical(again, path)
  expect_true(dir.exists(path))
  session$close()
  expect_false(dir.exists(path))
})

test_that("map frequencies follow the drawn positions without changing marker sizes", {
  points <- data.frame(rcentrality = c(1, 2), rdensity = c(1.5, 1.5), freq = c(53, 12))
  plot <- list(data = points)
  convert <- function(g, ...) list(x = list(data = list(
    list(mode = "markers", x = c(1, 2), y = c(1.5, 1.5), marker = list(size = c(171, 57)),
         text = c("Libraries", "Data")),
    list(mode = "lines", x = c(1, 2), y = c(1.5, 1.5))
  )))
  render <- maidr:::biblioshiny_plotly(convert)
  output <- render(plot)$x$data
  expect_identical(output[[1]]$text, c("Cluster frequency: 53<br>Libraries",
                                      "Cluster frequency: 12<br>Data"))
  expect_identical(output[[1]]$marker, convert(plot)$x$data[[1]]$marker)
  expect_identical(output[[2]], convert(plot)$x$data[[2]])
  names(plot$data)[2] <- "rimpact"
  expect_identical(render(plot)$x$data, output)
  plot$data <- plot$data[2:1, ]
  expect_identical(render(plot), convert(plot))
})

test_that("reference matching pairs each citation with its own variant count", {
  prefix <- strrep("A", 40)
  d <- data.frame(CR_canonical = c(paste0(prefix, " 2020"), "Lee", paste0(prefix, " 2021")),
                  n_variants = c(4, 1, 2))
  plot <- ggplot2::ggplot(d, ggplot2::aes(
    x = reorder(substr(CR_canonical, 1, 40), n_variants), y = n_variants
  )) + ggplot2::geom_col() + ggplot2::coord_flip() +
    ggplot2::labs(x = "", y = "Number of Variants")
  bars <- maidr:::biblioshiny_reference_bars(plot)
  svg <- maidr:::create_maidr_html(bars, shiny = TRUE, use_cdn = FALSE)
  doc <- xml2::read_html(svg)
  payload <- xml2::xml_attr(xml2::xml_find_first(doc, "//*[@maidr-data]"), "maidr-data")
  layer <- jsonlite::fromJSON(payload, simplifyVector = FALSE)$subplots[[1]][[1]]$layers[[1]]
  expect_equal(layer$orientation, "horz")
  expect_equal(layer$axes$y$label, "Reference")
  expect_equal(vapply(layer$data, `[[`, numeric(1), "x"), c(1, 2, 4))
  expect_equal(vapply(layer$data, `[[`, character(1), "y"), d$CR_canonical[c(2, 3, 1)])
  expect_true(inherits(plot$coordinates, "CoordFlip"))
  ordinary <- ggplot2::ggplot(data.frame(x = 1)) + ggplot2::coord_flip()
  expect_identical(maidr:::biblioshiny_reference_bars(ordinary), ordinary)
})
