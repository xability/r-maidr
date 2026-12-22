canvas_widget <- function(name, ...) {
  htmlwidgets::createWidget(name, list(...), package = name)
}

canvas_layer <- function(w) {
  hook <- w$jsHooks$render[[1]]
  hook$data$chart$subplots[[1]][[1]]$layers[[1]]
}

test_that("canvas widgets reject scatter mappings, even when already bound", {
  widgets <- list(
    canvas_widget("wordcloud2", word = "design", freq = 2),
    canvas_widget("visNetwork", nodes = data.frame(id = 1), edges = data.frame())
  )
  for (widget in widgets) {
    expect_error(maidr_htmlwidget(widget, z = 2), "Scatter mappings")
    expect_error(maidr_htmlwidget(widget, group = "A"), "Scatter mappings")
    bound <- maidr_htmlwidget(widget)
    expect_error(maidr_htmlwidget(bound, z_label = "Count"), "Scatter mappings")
    expect_error(maidr_htmlwidget(bound, group_label = "Field"), "Scatter mappings")
  }
})

test_that("wordcloud2 uses term weights, not shuffled canvas positions or font sizes", {
  cloud <- canvas_widget(
    "wordcloud2",
    word = c("design", "paper", "", NA, "missing", "zero"),
    freq = c(2, 34, 1, 3, NA, 0), weightFactor = 10, shuffle = TRUE
  )
  w <- maidr_htmlwidget(cloud)
  layer <- canvas_layer(w)
  expect_identical(layer$type, "word_cloud")
  expect_identical(layer$axes$y$label, "Weight")
  expect_identical(layer$data, list(list(x = "design", y = 2), list(x = "paper", y = 34)))
  expect_identical(w$x, cloud$x)
  expect_identical(maidr_htmlwidget(w), w)
  expect_error(maidr_htmlwidget(w, hover_mode = "click"), "drawn on a canvas")
  expect_error(maidr_htmlwidget(w, percentile_bands = list()), "only for an echarts4r")
  deps <- vapply(w$dependencies, function(d) d$name, character(1))
  expect_true("maidr" %in% deps)
  expect_false("maidr-wordcloud2" %in% deps)
})

test_that("undirected visNetwork keeps both traversals, edge weights and isolates", {
  graph <- canvas_widget(
    "visNetwork",
    main = list(text = "Co-citation"),
    nodes = data.frame(
      id = c("X", "Y", "Z", "hidden"), label = c("Author", "", "Author", ""),
      year_med = c(2018, NA, 2020, NA), community = c(1, 2, NA, 1),
      hidden = c(FALSE, FALSE, FALSE, TRUE)
    ),
    edges = data.frame(
      from = c("X", "Z", "Y", "Z"), to = c("Y", "hidden", "unknown", "X"),
      hidden = c(FALSE, FALSE, FALSE, TRUE), weight = c(8, 0, 0, 1), width = 88
    )
  )
  w <- maidr_htmlwidget(graph)
  hook <- w$jsHooks$render[[1]]
  expect_identical(hook$data$adapter, "visNetwork")
  expect_identical(hook$data$chart$title, "Co-citation")
  layer <- canvas_layer(w)
  expect_identical(layer$type, "directed_graph")
  expect_identical(layer$typeLabel, "Undirected network")
  nodes <- layer$data
  expect_length(nodes, 3)
  expect_identical(nodes[[1]]$attributes$year_med, "2018")
  expect_identical(nodes[[2]]$attributes$community, "2")
  expect_null(nodes[[3]]$attributes$community)
  expect_identical(nodes[[2]]$label, "Y")
  expect_identical(nodes[[1]]$inputs, list("Y"))
  expect_identical(nodes[[2]]$inputs, list("X"))
  expect_identical(nodes[[1]]$inputEdges, nodes[[2]]$inputEdges)
  expect_identical(nodes[[1]]$inputLabels, list("weight 8"))
  expect_identical(nodes[[3]]$inputs, list())
  expect_identical(w$x, graph$x)
})

test_that("historiograph arrows and per-edge overrides preserve citation direction", {
  graph <- canvas_widget(
    "visNetwork",
    nodes = list(
      list(id = 0L, GCS = 12, title_orig = "A paper<br>about accessible charts"),
      list(id = 1L), list(id = 2L)
    ),
    edges = list(
      list(from = 0L, to = 1L, label = "cites"),
      list(from = 2L, to = 1L, arrows = "from", value = 7)
    ),
    options = list(edges = list(arrows = list(to = list(enabled = TRUE))))
  )
  w <- maidr_htmlwidget(graph)
  nodes <- canvas_layer(w)$data
  expect_identical(nodes[[1]]$attributes$title_orig, "A paper about accessible charts")
  expect_null(nodes[[2]]$attributes$title_orig)
  expect_identical(nodes[[1]]$inputs, list())
  expect_identical(nodes[[2]]$inputs, list("0"))
  expect_identical(nodes[[2]]$inputLabels, list("cites"))
  expect_identical(nodes[[3]]$inputs, list("1"))
  expect_identical(nodes[[3]]$inputLabels, list("weight 7"))
  # A single predecessor must still be an array after htmlwidgets serializes it.
  payload <- jsonlite::toJSON(w$jsHooks$render[[1]]$data, auto_unbox = TRUE)
  expect_match(payload, '"inputs":["0"]', fixed = TRUE)
})

test_that("undirected networks open on degree and keep separate link details", {
  graph <- canvas_widget(
    "visNetwork", nodes = data.frame(id = 1:3, label = letters[1:3]),
    edges = data.frame(from = c(2, 2), to = c(1, 3), weight = c(4, 5))
  )
  hook <- maidr_htmlwidget(graph)$jsHooks$render[[1]]
  layers <- hook$data$chart$subplots[[1]][[1]]$layers
  expect_identical(layers[[1]]$type, "network")
  expect_identical(layers[[1]]$data, list(
    list(source = "a", target = "b"), list(source = "b", target = "c")
  ))
  expect_identical(layers[[2]]$type, "directed_graph")
  expect_identical(layers[[2]]$data[[1]]$inputLabels, list("weight 4"))
  graph$x$edges$weight <- NULL
  plain <- maidr_htmlwidget(graph)$jsHooks$render[[1]]
  expect_length(plain$data$chart$subplots[[1]][[1]]$layers, 1)
})

test_that("wordcloud2's debug hook cannot block MAIDR or the author's hook", {
  cloud <- canvas_widget("wordcloud2", word = "data", freq = 10)
  debug <- paste0("function(el,x){ console.log(123); if(!iii){ ",
                  "window.location.reload(); iii = False; } }")
  cloud <- htmlwidgets::onRender(cloud, debug)
  author <- "function(el,x){ el.title = 'Cloud'; }"
  cloud <- htmlwidgets::onRender(cloud, author)
  hooks <- maidr_htmlwidget(cloud)$jsHooks$render
  expect_length(hooks, 2)
  expect_identical(hooks[[1]]$code, author)
  expect_identical(hooks[[2]]$data$adapter, "wordcloud2")
})

test_that("Biblioshiny dendrograms use real merges and exclude layout vertices", {
  tree <- stats::hclust(stats::dist(cbind(position = c(alpha = 1, beta = 2, gamma = 8))))
  graph <- canvas_widget("visNetwork", nodes = data.frame(id = "layout"))
  attr(graph, "maidr_hclust") <- tree
  layer <- canvas_layer(maidr_htmlwidget(graph))
  expect_identical(layer$type, "tree")
  expect_length(layer$data, 5)
  labels <- vapply(layer$data, "[[", character(1), "x")
  expect_false("layout" %in% labels)
  expect_identical(labels[labels %in% tree$labels], tree$labels[tree$order])
  expect_match(labels[1], "height 7")
})

test_that("empty redraws drop the previous reading", {
  for (w in list(
    canvas_widget("wordcloud2", word = "unpaired", freq = numeric()),
    canvas_widget("visNetwork", nodes = data.frame(id = character())),
    canvas_widget("visNetwork", dot = "graph {a -- b}")
  )) {
    hook <- maidr_htmlwidget(w)$jsHooks$render[[1]]
    expect_null(hook$data$chart)
    expect_match(hook$code, "maidr:unbindchart", fixed = TRUE)
    expect_match(hook$code, "maidrLive.setData", fixed = TRUE)
  }
})

test_that("the canvas hook handles Shiny updates that bypass onRender", {
  hook <- maidr_htmlwidget(canvas_widget("wordcloud2", word = "term", freq = 2))$jsHooks$render[[1]]
  for (event in c("shiny:value", "shiny:error", "shiny:unbound")) {
    expect_match(hook$code, paste0(event, ".maidrCanvas"), fixed = TRUE)
  }
  expect_match(hook$code, "event.value.x != null", fixed = TRUE)
  expect_match(hook$code, "output.off('.maidrCanvas')", fixed = TRUE)
})
