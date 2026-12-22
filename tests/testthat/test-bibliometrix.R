biblio_read <- function(page) {
  doc <- xml2::read_html(htmltools::renderTags(page)$html)
  charts <- xml2::xml_find_all(doc, "//*[@data-maidr-knitr]")
  lapply(xml2::xml_attr(charts, "data-maidr-knitr"), function(json) {
    jsonlite::fromJSON(json, simplifyVector = FALSE)
  })
}

test_that("bibliometric Plotly maps keep their tooltips and any explicit scatter mapping", {
  skip_if_not_installed("plotly")
  chart <- plotly::plot_ly(
    x = c(1, 2), y = c(2, 1), type = "scatter", mode = "markers",
    marker = list(size = c(20, 15)),
    text = c("alpha Contribute: 0.3", "beta Contribute: 0")
  )
  chart <- plotly::layout(chart, xaxis = list(title = "Dim 1"), yaxis = list(title = "Dim 2"))
  dependencies <- function(widget) {
    page <- htmltools::renderTags(maidr_bibliometrix(widget))
    vapply(page$dependencies, function(d) d$name, character(1))
  }
  deps <- dependencies(chart)
  expect_true("maidr" %in% deps)
  expect_false("maidr-widget-scatter" %in% deps)
  mapped <- maidr_htmlwidget(chart, z = c(0.3, 0), z_label = "Contribution")
  expect_true("maidr-widget-scatter" %in% dependencies(mapped))
})

test_that("a bibliometrix list keeps its views, ignores absent plots and scopes the SVG ids", {
  x <- data.frame(AU = c("A & B", "C"), Freq = c(10, 2))
  p <- ggplot2::ggplot(x, ggplot2::aes(AU, Freq)) +
    ggplot2::geom_col() + ggplot2::coord_flip() +
    ggplot2::annotation_custom(grid::rasterGrob(matrix("black", 1, 1))) +
    ggplot2::labs(title = "Most productive authors")
  device <- grDevices::dev.cur()
  old <- getOption("maidr.ggplot2")
  charts <- biblio_read(maidr_bibliometrix(list(
    MostProdAuthors = p, MostProdCountries = NA,
    region = list(graph = p, graph_shiny = p, table = x)
  )))
  expect_length(charts, 2L)
  expect_false(identical(charts[[1]]$id, charts[[2]]$id))
  expect_equal(charts[[1]]$subplots[[1]][[1]]$layers[[1]]$type, "bar")
  expect_equal(charts[[1]]$title, "Most productive authors")
  expect_identical(grDevices::dev.cur(), device)
  expect_identical(getOption("maidr.ggplot2"), old)
  expect_error(maidr_bibliometrix(list(graph = NA)), "No supported")
  expect_error(maidr_bibliometrix(p, use_cdn = NA), "use_cdn")
})

test_that("trend topics retain each term's frequency, median and quartiles in chart order", {
  d <- data.frame(
    item = factor(c("X", "Y"), levels = c("Y", "X")), freq = c(20, 12),
    year_q1 = c(2001, 2000), year_med = c(2003, 2002), year_q3 = c(2012, 2004)
  )
  layers <- biblio_plot_layers(ggplot2::ggplot(d) + ggplot2::geom_point())
  expect_equal(layers[[1]]$data[[1]], list(x = 2003, y = 2L, z = 20, yLabel = "X"))
  expect_equal(layers[[2]]$data$points[[1]][[1]], list(x = "Y", start = 2000, end = 2004))
  authors <- data.frame(Author = factor("Smith"), year = 2012, freq = 4, TCpY = 5.5)
  p <- ggplot2::ggplot(authors) + ggplot2::geom_point()
  point <- biblio_plot_layers(p)[[1]]$data[[1]]
  expect_identical(point$label, "Citations per year 5.5")
  expect_identical(point$yLabel, "Smith")
  expect_equal(point$z, 4)
})

test_that("map layers read identities and original frequencies before the size transform", {
  map <- data.frame(rcentrality = 5, rdensity = 2, name_full = "A & B", freq = 100)
  p <- ggplot2::ggplot(map, ggplot2::aes(rcentrality, rdensity, size = log(freq))) +
    ggplot2::geom_point()
  chart <- biblio_read(maidr_bibliometrix(list(map = p, clusters = map)))[[1]]
  layer <- chart$subplots[[1]][[1]]$layers[[1]]
  expect_equal(layer$data[[1]], list(x = 5, y = 2, label = "A & B", z = 100))
  expect_identical(layer$axes$y$label, "Density")
  terms <- data.frame(Dim1 = 1:2, Dim2 = 2:3, clust = c(1, 1), label = c("science", ""))
  p <- ggplot2::ggplot(terms) + ggplot2::geom_point()
  points <- biblio_plot_layers(p)[[1]]$data
  expect_identical(points[[1]]$label, "science")
  expect_identical(points[[2]]$label, "Cluster centre")
  expect_identical(points[[1]]$zGroup, "1")
})

test_that("nested groups keep siblings and custom bars use the mapped values", {
  d <- data.frame(Author = c("A", "B"), year = c(2012, 2013), freq = 4, TCpY = 5.5, TC = 25:26)
  bars <- ggplot2::ggplot(d, ggplot2::aes(Author, TC)) + ggplot2::geom_col()
  expect_null(biblio_plot_layers(bars))
  charts <- biblio_read(maidr_bibliometrix(list(
    map = list(map = bars), authors = list(graph = bars, graph_shiny = bars)
  )))
  expect_length(charts, 2L)
  layer <- charts[[2]]$subplots[[1]][[1]]$layers[[1]]
  expect_identical(layer$type, "bar")
  expect_equal(layer$data[[1]]$y, 25)
})

test_that("RPYS source values are not shown again as a growth chart", {
  d <- data.frame(Year = 2001:2003, Citations = 2:4, diffMedian = -1:1)
  p <- ggplot2::ggplot(d, ggplot2::aes(Year, Citations)) + ggplot2::geom_line()
  result <- list(spectroscopy = p, rpysTable = d)
  charts <- biblio_read(maidr_bibliometrix(list(result, data.frame(Year = 1:3, Topic = 4:6))))
  expect_length(charts, 2L)
  expect_length(charts[[1]]$subplots[[1]][[1]]$layers[[1]]$data, 2L)
  expect_identical(charts[[2]]$title, "Growth over time")
})

test_that("a bibliodendrogram exposes every leaf and its path in the drawn order", {
  d <- stats::as.dendrogram(stats::hclust(stats::dist(USArrests[1:4, ])))
  tree <- structure(list(dend = d, line = 2), class = "bibliodendrogram")
  chart <- biblio_read(maidr_bibliometrix(list(graph_dendogram = tree)))[[1]]
  layer <- chart$subplots[[1]][[1]]$layers[[1]]
  expect_identical(layer$type, "tree")
  expect_length(layer$data, 7L)
  names <- vapply(layer$data, function(n) n$x, character(1))
  expect_equal(names[names %in% labels(d)], labels(d))
  expect_identical(layer$data[[2]]$path, list(names[1]))
  expect_match(chart$title, "cut at 2")
})

test_that("igraph vertices, citation direction, isolates and weights survive conversion", {
  skip_if_not_installed("igraph")
  g <- igraph::make_empty_graph(n = 3, directed = TRUE)
  g <- igraph::add_edges(g, c(1, 2), weight = 7)
  g <- igraph::set_vertex_attr(g, "name", value = c("a", "b", "c"))
  g <- igraph::set_vertex_attr(g, "years", value = c(2021, 2019, 2020))
  layer <- biblio_network(g)
  expect_identical(layer$data[[1]]$inputs, list())
  expect_identical(layer$data[[2]]$inputs, list("1"))
  expect_identical(layer$data[[2]]$inputLabels, list("weight 7"))
  expect_identical(layer$data[[2]]$attributes$years, "2019")
  expect_identical(layer$data[[3]]$label, "c")
  expect_identical(layer$data[[3]]$inputs, list())
  both <- biblio_network(igraph::as_undirected(g))
  expect_identical(both$data[[1]]$inputs, list("2"))
  expect_identical(both$data[[2]]$inputs, list("1"))
})

test_that("thematic layers distinguish periods and retain only displayed links", {
  pts <- data.frame(
    x = c(-1, 1), y = c(0, 1), X = 11:12, Y = 13:14, freq = 2:3,
    group = c("Early", "Late"), quadrant = c("Niche", "Motor"), name = "Data"
  )
  links <- data.frame(lab_from = "Data--Early", lab_to = "Data--Late", weight = 0.25)
  p <- ggplot2::ggplot() + ggplot2::geom_point(data = pts) +
    ggplot2::geom_segment(data = links)
  layers <- biblio_plot_layers(p)
  expect_identical(layers[[1]]$title, "Early")
  expect_identical(layers[[1]]$data[[1]]$x, -1)
  expect_identical(layers[[2]]$title, "Late")
  expect_identical(layers[[3]]$type, "sankey")
  expect_identical(layers[[3]]$data[[1]]$target, "Data--Late")
  expect_equal(layers[[3]]$data[[1]]$value, 0.25)
})

test_that("a real Bradford result yields one observed and one fitted series", {
  skip_on_cran()
  skip_if_not_installed("bibliometrix", minimum_version = "5.6.0")
  records <- data.frame(SO = rep(LETTERS[1:6], 6:1))
  result <- bibliometrix::bradford(records)
  charts <- biblio_read(maidr_bibliometrix(result))
  expect_length(charts, 1L)
  layer <- charts[[1]]$subplots[[1]][[1]]$layers[[1]]
  expect_identical(layer$type, "line")
  expect_length(layer$data, 2L)
  expect_equal(layer$data[[1]][[1]]$y, 6)
  expect_identical(layer$data[[2]][[1]]$z, "Theoretical")
})
