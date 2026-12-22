# rENA draws with plotly and marks no trace, so these build the traces as
# rENA writes them (ena.plot.network(), ena.plot.points(), ena.plot.group()
# and ena.plot.trajectory() in rENA 0.3.1 and 0.4.17) and check what is read.

ena_test_codes <- data.frame(
  x = c(-1, 1, 0), y = c(0, 0, 1), label = c("Data", "Design", "Client"),
  stringsAsFactors = FALSE
)

# Connections as rENA draws them: `weight * 5` wide, a positive weight in the
# first colour and a negative one in the second, widest first.
ena_test_network <- function(p, weights, colours = c("#386CB0", "#F0027F")) {
  codes <- ena_test_codes
  p <- plotly::add_trace(
    p, type = "scatter", mode = "markers+text", x = codes$x, y = codes$y,
    text = paste0(codes$label, " "), hoverinfo = "none",
    marker = list(color = "#000000", size = c(8, 10, 6))
  )
  pairs <- utils::combn(nrow(codes), 2)
  for (i in order(-abs(weights))) {
    ends <- pairs[, i]
    p <- plotly::add_trace(
      p, type = "scatter", mode = "lines", x = codes$x[ends], y = codes$y[ends],
      line = list(name = "test", color = colours[(weights[i] < 0) + 1L],
                  width = abs(weights[i]) * 5, dash = "line"),
      showlegend = FALSE
    )
  }
  p
}

ena_test_point <- function(p, x, y, colour = "red", symbol = "circle", name = NULL,
                           legend = "Points", text = NULL, error = NULL) {
  args <- list(
    p, type = "scatter", mode = "markers+text", x = x, y = y, name = name,
    text = text, marker = list(symbol = symbol, color = colour, size = 5),
    legendgroup = legend, hoverinfo = "x+y+name"
  )
  if (!is.null(error)) {
    args$error_x <- list(visible = TRUE, type = "data", array = error[1])
    args$error_y <- list(visible = TRUE, type = "data", array = error[2])
  }
  do.call(plotly::add_trace, args)
}

ena_test_box <- function(p, x, y, colour, name = "Conf. Int.") {
  plotly::add_trace(
    p, type = "scatter", mode = "lines",
    x = c(x[1], x[2], x[2], x[1], x[1]), y = c(y[1], y[1], y[2], y[2], y[1]),
    line = list(width = 1, color = colour, dash = "dash"), name = name
  )
}

ena_test_base <- function(title = "Test network") {
  p <- plotly::plot_ly(mode = "markers", type = "scatter")
  plotly::layout(p, title = title, xaxis = list(title = ""), yaxis = list(title = ""))
}

ena_test_chart <- function(widget) {
  hooks <- widget$jsHooks$render
  hooks[[length(hooks)]]$data$chart
}

ena_test_layers <- function(widget) {
  layers <- ena_test_chart(widget)$subplots[[1]][[1]]$layers
  stats::setNames(layers, vapply(layers, "[[", character(1), "name"))
}

test_that("a network is read as codes joined by weighted connections", {
  skip_if_not_installed("plotly")
  widget <- maidr_ena(ena_test_network(ena_test_base(), c(0.4, 0.1, 0.2)))
  expect_s3_class(widget, "plotly")
  expect_true("maidr" %in% vapply(widget$dependencies, "[[", character(1), "name"))
  expect_identical(ena_test_chart(widget)$title, "Test network")

  layers <- ena_test_layers(widget)
  network <- layers$Network
  expect_identical(network$type, "network")
  expect_identical(network$axes$z$label, "Connection weight")
  links <- do.call(rbind, lapply(network$data, as.data.frame))
  # In drawing order, which is the order of the lines the selectors name.
  expect_identical(links$source, c("Data", "Design", "Data"))
  expect_identical(links$target, c("Design", "Client", "Client"))
  expect_equal(links$weight, c(0.4, 0.2, 0.1))
  expect_identical(network$marks, list(kind = "line", traces = list(2L, 3L, 4L)))

  codes <- layers$Codes
  expect_identical(codes$type, "point")
  expect_identical(vapply(codes$data, "[[", character(1), "label"), c("Data", "Design", "Client"))
  expect_equal(vapply(codes$data, "[[", numeric(1), "z"), c(0.5, 0.6, 0.3))
  expect_identical(codes$axes$z$label, "Total connection weight")
  expect_identical(codes$axes$x$label, "Dimension 1")
  expect_identical(codes$marks, list(kind = "point", traces = list(1L)))
})

test_that("a subtraction is signed by colour and named after the means drawn in those colours", {
  skip_if_not_installed("plotly")
  p <- ena_test_base()
  p <- ena_test_point(p, -0.2, 0.1, "red", "square", name = "First", legend = NULL)
  p <- ena_test_box(p, c(-0.3, -0.1), c(0, 0.2), "red")
  p <- ena_test_point(p, 0.3, 0, "blue", "square", name = "Second", legend = NULL,
                      error = c(0.05, 0.1))
  p <- ena_test_box(p, c(0, 0.6), c(-0.4, 0.4), "blue", "Outlier Int.")
  p <- ena_test_network(p, c(0.4, -0.1, 0.2), colours = c("blue", "red"))
  layers <- ena_test_layers(maidr_ena(p))

  # The lines in the second group's colour are the positive weights of
  # ena.plot.network(), so they are negative once the first group is first.
  expect_identical(layers$Network$axes$z$label, "Connection weight, First minus Second")
  expect_equal(vapply(layers$Network$data, "[[", numeric(1), "weight"), c(-0.4, -0.2, 0.1))

  means <- vapply(layers$Means$data, "[[", character(1), "label")
  expect_identical(means, c(
    "First; confidence interval: Dimension 1 -0.3 to -0.1, Dimension 2 0 to 0.2",
    paste0(
      "Second; confidence interval: Dimension 1 0.25 to 0.35, Dimension 2 -0.1 to 0.1; ",
      "outlier interval: Dimension 1 0 to 0.6, Dimension 2 -0.4 to 0.4"
    )
  ))
  expect_identical(layers$Means$marks$traces, list(1L, 3L))
})

test_that("two colours no mean names are read as the colours themselves", {
  skip_if_not_installed("plotly")
  layers <- ena_test_layers(maidr_ena(ena_test_network(ena_test_base(), c(0.4, -0.1, 0.2))))
  expect_identical(layers$Network$axes$z$label, "Connection weight, blue lines minus pink lines")
  expect_equal(vapply(layers$Network$data, "[[", numeric(1), "weight"), c(0.4, 0.2, -0.1))
})

test_that("units keep their names and are grouped by mean, legend group or colour", {
  skip_if_not_installed("plotly")
  p <- ena_test_base()
  p <- ena_test_point(p, 0.1, 0.2, "red", name = "Ana")
  p <- ena_test_point(p, 0.3, 0.1, "blue", text = "Ben")
  p <- ena_test_point(p, 0.2, 0.2, "red", "square", name = "First", legend = NULL)
  units <- ena_test_layers(maidr_ena(p))$Units
  expect_identical(units$data, list(
    list(x = 0.1, y = 0.2, label = "Ana", zGroup = "First"),
    list(x = 0.3, y = 0.1, label = "Ben", zGroup = "blue points")
  ))
  expect_identical(units$axes$z$label, "Group")

  p <- ena_test_base()
  p <- ena_test_point(p, 0.1, 0.2, "red", legend = "Condition FirstGame")
  p <- ena_test_point(p, 0.2, 0.2, "red", "square", legend = NULL)
  layers <- ena_test_layers(maidr_ena(p))
  expect_identical(layers$Units$data[[1]]$zGroup, "Condition FirstGame")
  expect_identical(layers$Means$data[[1]]$label, "Mean of Condition FirstGame")

  one <- ena_test_layers(maidr_ena(ena_test_point(ena_test_base(), 0.1, 0.2)))$Units
  expect_identical(one$data, list(list(x = 0.1, y = 0.2)))
  expect_null(one$axes$z)
})

test_that("trajectories are lines through their points in order", {
  skip_if_not_installed("plotly")
  p <- plotly::add_trace(
    ena_test_base(), type = "scatter", mode = "lines+markers", name = "Team A",
    x = c(0.3, 0.1, 0.2), y = c(0, 0.2, 0.1), hoverinfo = "x+y"
  )
  p <- plotly::add_trace(
    p, type = "scatter", mode = "lines+markers", x = c(0, 0.1), y = c(0, 0.1), hoverinfo = "x+y"
  )
  layer <- ena_test_layers(maidr_ena(p))$Trajectories
  expect_identical(layer$type, "line")
  expect_length(layer$data, 2L)
  expect_identical(layer$data[[1]][[2]], list(x = 0.1, y = 0.2, z = "Team A"))
  expect_identical(layer$data[[2]][[1]]$z, "Trajectory 2")
  expect_identical(layer$marks, list(kind = "line", traces = list(1L, 2L)))
})

test_that("an earlier maidr.js lists the weights in a layer of their own", {
  skip_if_not_installed("plotly")
  built <- plotly::plotly_build(ena_test_network(ena_test_base(), c(0.4, 0.1, 0.2)))
  layers <- ena_chart(built$x, weights = FALSE)$subplots[[1]][[1]]$layers
  expect_identical(
    vapply(layers, "[[", character(1), "name"), c("Codes", "Network", "Connection weights")
  )
  details <- layers[[3]]
  expect_identical(details$type, "directed_graph")
  expect_identical(details$data[[1]]$inputLabels, list("weight 0.4", "weight 0.1"))
  expect_identical(vapply(layers, "[[", character(1), "id"), c("0", "1", "2"))
  expect_identical(ena_reads_weights(FALSE),
                   !maidr_is_older_than_bundled(MAIDR_VERSION, ENA_LINK_WEIGHTS_VERSION))
})

test_that("a list or a model becomes a page, and input that is no ENA plot is refused", {
  skip_if_not_installed("plotly")
  net <- ena_test_network(ena_test_base("One"), c(0.4, 0.1, 0.2))
  page <- maidr_ena(list(first = net, plots = NULL, list(net)))
  html <- htmltools::renderTags(page)
  expect_identical(lengths(regmatches(html$html, gregexpr("<h2>One</h2>", html$html))), 2L)
  expect_true("maidr" %in% vapply(html$dependencies, "[[", character(1), "name"))

  model <- structure(list(plots = list(net, NULL)), class = c("ena.set", "list"))
  expect_length(ena_plots(model), 1L)

  expect_error(maidr_ena(list(1, "a")), "No ENA plots")
  expect_error(maidr_ena(ena_test_base()), "No ENA network")
  expect_error(maidr_ena(plotly::plot_ly(x = c("a", "b"), y = 1:2, type = "bar")), "No ENA network")
  expect_error(maidr_ena(net, use_cdn = NA), "use_cdn")
  again <- maidr_ena(net)
  expect_identical(maidr_ena(again), again)
})

ena_test_set <- function() {
  data("RS.data", package = "rENA", envir = environment())
  codes <- c("Data", "Technical.Constraints", "Performance.Parameters",
             "Client.and.Consultant.Requests", "Design.Reasoning", "Collaboration")
  accum <- rENA::ena.accumulate.data(
    units = RS.data[, c("Condition", "UserName")],
    conversation = RS.data[, c("Condition", "GroupName")],
    codes = RS.data[, codes], window.size.back = 4
  )
  suppressWarnings(rENA::ena.make.set(accum))
}

test_that("an rENA plot is read with the weights it was given", {
  skip_if_not_installed("rENA")
  skip_if_not_installed("plotly")
  set <- ena_test_set()
  first <- set$meta.data$Condition == "FirstGame"
  weights <- as.matrix(set$line.weights)
  difference <- colMeans(weights[first, ]) - colMeans(weights[!first, ])
  points <- as.matrix(set$points)

  plot <- rENA::ena.plot(set, title = "First and second game")
  plot <- rENA::ena.plot.points(plot, points = points[first, ][1:3, ], colors = "red")
  plot <- rENA::ena.plot.group(plot, points[first, ], labels = "FirstGame", colors = "red",
                               confidence.interval = "box")
  plot <- rENA::ena.plot.group(plot, points[!first, ], labels = "SecondGame", colors = "blue",
                               confidence.interval = "crosshairs", outlier.interval = "box")
  plot <- rENA::ena.plot.network(plot, network = difference, colors = c("red", "blue"))
  widget <- maidr_ena(plot)
  layers <- ena_test_layers(widget)
  expect_identical(ena_test_chart(widget)$title, "First and second game")
  expect_true(all(c("Units", "Means", "Codes", "Network") %in% names(layers)))

  network <- layers$Network
  expect_identical(network$axes$z$label, "Connection weight, FirstGame minus SecondGame")
  read <- vapply(network$data, function(link) {
    key <- c(paste(link$source, "&", link$target), paste(link$target, "&", link$source))
    difference[[intersect(key, names(difference))]]
  }, numeric(1))
  expect_equal(vapply(network$data, "[[", numeric(1), "weight"), read, tolerance = 1e-5)
  expect_length(network$data, 15L)

  expect_match(layers$Codes$axes$x$label, "^SVD1 \\([0-9.]+% of variance\\)$")
  expect_setequal(
    vapply(layers$Codes$data, "[[", character(1), "label"), as.character(set$rotation$nodes$code)
  )
  expect_length(layers$Units$data, 3L)
  expect_identical(unique(vapply(layers$Units$data, "[[", character(1), "zGroup")), "FirstGame")
  means <- vapply(layers$Means$data, "[[", character(1), "label")
  expect_match(means[1], "^FirstGame; confidence interval: SVD1 .* to .*, SVD2 .* to .*$")
  expect_match(means[2], "^SecondGame; confidence interval: .*; outlier interval: ")

  # The bare widget reads the same network without the model's names.
  bare <- ena_test_layers(maidr_ena(plot$plot))
  expect_identical(bare$Network$data, network$data)
  expect_identical(bare$Codes$axes$x$label, "Dimension 1")
})

test_that("the plots of an rENA model open on one page", {
  skip_if_not_installed("rENA")
  skip_if_not_installed("plotly")
  set <- ena_test_set()
  first <- set$meta.data$Condition == "FirstGame"
  weights <- as.matrix(set$line.weights)
  one <- rENA::ena.plot.network(rENA::ena.plot(set, title = "FirstGame"),
                                network = colMeans(weights[first, ]))
  two <- rENA::ena.plot.network(rENA::ena.plot(set, title = "SecondGame"),
                                network = colMeans(weights[!first, ]), layers = "edges")
  set$plots <- list(one, two)
  html <- htmltools::renderTags(maidr_ena(set))$html
  expect_match(html, "<h2>FirstGame</h2>", fixed = TRUE)
  expect_match(html, "<h2>SecondGame</h2>", fixed = TRUE)
  # Drawn without its codes, a network still names them from the model.
  edges <- ena_test_layers(maidr_ena(two))
  expect_identical(setdiff(names(edges), "Connection weights"), "Network")
  expect_true(all(vapply(edges$Network$data, "[[", character(1), "source") %in%
                    as.character(set$rotation$nodes$code)))
})

ena_test_qeviz <- function(graph, model = NULL) {
  model <- model %||% list(
    directed = FALSE, id_col = "ENA_UNIT", node_id_col = "code",
    x_col = "SVD1", y_col = "SVD2",
    nodes = list(data = list(
      list(code = "Data", SVD1 = 1, SVD2 = 0),
      list(code = "Design.Reasoning", SVD1 = -1, SVD2 = 0.5),
      list(code = "Collaboration", SVD1 = 0, SVD2 = -1)
    )),
    networks = list(data = list(list(
      name = "network 1", Data.Design.Reasoning = 0.4,
      Data.Collaboration = -0.1, Design.Reasoning.Collaboration = 0
    ))),
    points = list(data = list(
      list(ENA_UNIT = "FirstGame::steven z", SVD1 = 0.2, SVD2 = 0.1)
    )),
    pointsets = list(data = list(
      list(set = "points 1", id = "1", SVD1 = 0.2, SVD2 = 0.1),
      list(set = "points 1", id = "2", SVD1 = 0.3, SVD2 = 0.4),
      list(set = "other", id = "1", SVD1 = 9, SVD2 = 9)
    )),
    groups = list(data = list(
      list(group = "FirstGame", SVD1 = 0.25, SVD2 = 0.25, SVD1.low = 0.1,
           SVD1.high = 0.4, SVD2.low = 0.2, SVD2.high = 0.3, intervals = "box"),
      list(group = "SecondGame", SVD1 = 5, SVD2 = 5, intervals = "none")
    ))
  )
  htmlwidgets::createWidget(
    "qeviz",
    list(model = as.character(jsonlite::toJSON(model, auto_unbox = TRUE, null = "null")),
         graph = graph)
  )
}

test_that("a qeviz plot is read from the model it carries", {
  widget <- ena_test_qeviz(paste0(
    "<qe-graph plot-title=\"First minus second\">",
    "<qe-nodes></qe-nodes><qe-means groups=\"FirstGame\" confidence></qe-means>",
    "<qe-points set=\"points 1\"></qe-points>",
    "<qe-edges network=\"network 1\" colors=\"#4477AA,#EE6677\"></qe-edges>",
    "</qe-graph>"
  ))
  out <- maidr_ena(widget)
  expect_s3_class(out, "qeviz")
  expect_identical(attr(out, "maidr_ena_title"), "First minus second")
  layers <- ena_test_layers(out)
  expect_setequal(setdiff(names(layers), "Connection weights"),
                  c("Network", "Codes", "Means", "Units"))

  # A code may hold a dot, and a weight of 0 is no connection.
  expect_identical(layers$Network$data, list(
    list(source = "Data", target = "Design.Reasoning", weight = 0.4),
    list(source = "Data", target = "Collaboration", weight = -0.1)
  ))
  expect_identical(layers$Network$axes$z$label,
                   "Connection weight, blue lines minus red lines")
  expect_identical(layers$Codes$data[[1]],
                   list(x = 1, y = 0, label = "Data", z = 0.5))
  # Only what the graph draws is read: one mean and one set of points.
  expect_identical(layers$Means$data, list(list(
    x = 0.25, y = 0.25,
    label = "FirstGame; confidence interval: SVD1 0.1 to 0.4, SVD2 0.2 to 0.3"
  )))
  expect_identical(layers$Units$data, list(
    list(x = 0.2, y = 0.1, label = "FirstGame::steven z"),
    list(x = 0.3, y = 0.4)
  ))
  # qeviz draws in a shadow root, so no layer names marks.
  for (layer in layers) expect_null(layer$selectors)
  expect_identical(maidr_ena(out), out)
})

test_that("a qeviz plot with nothing to read is refused", {
  expect_error(maidr_ena(ena_test_qeviz("<qe-graph><qe-axes></qe-axes></qe-graph>")),
               "No ENA network")
  expect_error(maidr_ena(ena_test_qeviz("<qe-graph><qe-nodes></qe-nodes></qe-graph>",
                                        list(directed = TRUE))),
               "No ENA network")
})
