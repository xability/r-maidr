# The stm package draws its charts from inside its own namespace, so maidr
# runs copies of its functions whose graphics calls are recorded (R/stm.R).
# What stm fits slowly -- searchK(), selectModel(), multiSTM(),
# permutationTest() -- is stood in for by an object of the shape its plot
# function reads.

skip_if_not_installed("stm")

stm_data <- function(name) {
  env <- new.env()
  utils::data(list = name, package = "stm", envir = env)
  env[[name]]
}

fit <- stm_data("gadarianFit")
gadarian <- stm_data("gadarian")

values <- function(layer, key, data = layer$data) {
  vapply(data, function(point) point[[key]], if (is.character(data[[1]][[key]])) "" else 1)
}

# Every panel's layers, for a chart of several.
stm_panels <- function(draw) {
  grDevices::pdf(NULL)
  device_id <- grDevices::dev.cur()
  on.exit({
    clear_base_r_device(device_id)
    grDevices::dev.off()
  })
  clear_base_r_device(device_id)
  draw()
  schema <- maidr:::BaseRPlotOrchestrator$new(device_id)$generate_maidr_data()
  # A cell of the grid no plot was drawn in has no layers.
  panels <- lapply(unlist(schema$subplots, recursive = FALSE), `[[`, "layers")
  panels[lengths(panels) > 0L]
}

stm_effect <- local({
  held <- NULL
  function() {
    if (is.null(held)) {
      set.seed(1)
      held <<- stm::estimateEffect(1:3 ~ treatment + pid_rep, fit, gadarian, nsims = 3)
    }
    held
  }
})

test_that("a model's topic proportions are read as bars", {
  layers <- base_r_layers(function() plot(fit, main = "Topics"))

  expect_length(layers, 1L)
  expect_identical(layers[[1]]$type, "bar")
  expect_identical(layers[[1]]$orientation, "horz")
  expect_identical(layers[[1]]$title, "Topics")
  expect_equal(sort(values(layers[[1]], "x")), sort(colMeans(fit$theta)))
  expect_match(values(layers[[1]], "y"), "^Topic [123]: ")
  expect_match(layers[[1]]$selectors[[3]], "lines-3\\\\.1 polyline$")
})

test_that("a topic's ranked words are read by rank", {
  layer <- base_r_layers(function() plot(fit, type = "labels", n = 4))[[1]]
  words <- stm::labelTopics(fit, n = 4)$prob

  expect_identical(layer$type, "point")
  expect_identical(values(layer, "label"), as.vector(t(words)))
  expect_equal(values(layer, "x"), rep(1:4, 3))
  expect_identical(values(layer, "yLabel"), rep(paste("Topic", 1:3), each = 4))

  custom <- base_r_layers(function() {
    plot(fit, type = "labels", topics = 1:2, custom.labels = c("work, pay", "border"))
  })[[1]]
  expect_identical(values(custom, "label"), c("work, pay", "border"))
})

test_that("perspectives place each word on the side of the topic using it more", {
  layer <- base_r_layers(function() {
    plot(fit, type = "perspectives", topics = c(1, 2), n = 20)
  })[[1]]
  logbeta <- fit$beta$logbeta[[1]]
  at <- match(values(layer, "label"), fit$vocab)
  difference <- exp(logbeta[2, at]) - exp(logbeta[1, at])

  expect_identical(layer$type, "point")
  expect_equal(values(layer, "x"), difference / max(abs(difference)))
  side <- values(layer, "zGroup")
  expect_true(all(side[values(layer, "x") > 0.1] == "Topic 2"))
  expect_true(all(side[values(layer, "x") < -0.1] == "Topic 1"))
  expect_length(layer$selectors, 1L)
})

test_that("a topic's histogram has its median beside it", {
  panels <- stm_panels(function() plot(fit, type = "hist"))

  expect_length(panels, 3L)
  layers <- panels[[2]]
  expect_identical(vapply(layers, `[[`, "", "type"), c("hist", "line"))
  expect_match(layers[[1]]$title, "^Topic 2: ")
  expect_identical(layers[[1]]$axes$x$label, "Document-Topic Proportion")
  expect_equal(sum(values(layers[[1]], "y")), nrow(fit$theta))
  expect_identical(layers[[2]]$name, "Median")
  expect_equal(
    values(NULL, "x", layers[[2]]$data[[1]]), rep(stats::median(fit$theta[, 2]), 2)
  )
})

test_that("point estimates are read with their intervals", {
  effect <- stm_effect()
  drawn <- NULL
  layer <- base_r_layers(function() {
    drawn <<- plot(effect, "treatment", method = "pointestimate")
  })[[1]]

  expect_identical(layer$type, "error_bar")
  expect_identical(layer$orientation, "horz")
  expect_length(layer$data, 6L)
  # Read from the bottom of the page up: the last level's topics first, where
  # stm returns each topic's levels together.
  means <- do.call(cbind, drawn$means)
  expect_equal(rev(values(layer, "y")), as.vector(t(means)), ignore_attr = TRUE)
  low <- vapply(drawn$cis, function(ci) ci[1, ], numeric(2))
  expect_equal(rev(values(layer, "yMin")), as.vector(t(low)), ignore_attr = TRUE)
  expect_length(unique(values(layer, "x")), 6L)
  expect_length(unique(unlist(layer$selectors)), 6L)
})

test_that("estimates stm leaves unlabelled are still told apart", {
  layer <- base_r_layers(function() {
    plot(stm_effect(), "treatment", method = "pointestimate", verbose.labels = FALSE)
  })[[1]]
  expect_length(unique(values(layer, "x")), 6L)
  expect_false(any(grepl("NA", values(layer, "x"))))
})

test_that("a difference is a forest plot against zero", {
  layer <- base_r_layers(function() {
    plot(
      stm_effect(), "treatment",
      method = "difference", cov.value1 = 1, cov.value2 = 0,
      labeltype = "custom", custom.labels = c("One", "Two", "Three"), xlab = "Effect"
    )
  })[[1]]
  expect_identical(layer$type, "forest")
  expect_identical(layer$forestOptions, list(nullValue = 0))
  expect_identical(values(layer, "x"), c("Three", "Two", "One"))
  expect_identical(layer$axes$x$label, "Effect")
  # The first line drawn is the one at zero.
  expect_false(any(grepl("lines-1\\\\.1", unlist(layer$selectors))))
})

test_that("a continuous effect is a line per topic with its interval", {
  layer <- base_r_layers(function() {
    plot(stm_effect(), "pid_rep", method = "continuous", topics = 1:2)
  })[[1]]
  expect_identical(layer$type, "line")
  expect_length(layer$data, 2L)
  expect_identical(layer$data[[2]][[1]]$z, "Topic 2")
  expect_true(all(vapply(layer$data[[1]], function(p) p$yMin <= p$y && p$y <= p$yMax, NA)))
  expect_length(layer$selectors, 2L)
})

test_that("curves drawn with add = TRUE are a layer of their own", {
  set.seed(1)
  effect <- stm::estimateEffect(1 ~ treatment * pid_rep, fit, gadarian, nsims = 3)
  curve_at <- function(value, ...) {
    plot(
      effect, "pid_rep",
      method = "continuous", moderator = "treatment", moderator.value = value,
      printlegend = FALSE, ...
    )
  }
  layers <- base_r_layers(function() {
    curve_at(1, ylim = c(0, 1))
    curve_at(0, add = TRUE, linecol = "blue")
    abline(h = 0.3)
  })
  expect_identical(vapply(layers, `[[`, "", "type"), rep("line", 3))
  expect_identical(layers[[1]]$data[[1]][[1]]$z, "Topic 1, treatment = 1")
  expect_identical(layers[[2]]$data[[1]][[1]]$z, "Topic 1, treatment = 0")
  expect_identical(layers[[2]]$name, "Topic 1, treatment = 0")
  expect_match(layers[[2]]$selectors[[1]], "lines-4")
})

test_that("plotTopicLoess() is read as a continuous effect is", {
  local_mocked_bindings(
    thetaPosterior = function(model, nsims, type) {
      lapply(seq_len(nrow(model$theta)), function(i) model$theta[i, , drop = FALSE])
    },
    .package = "stm"
  )
  layer <- base_r_layers(function() {
    suppressWarnings(plotTopicLoess(fit, topics = 1:2, covariate = gadarian$pid_rep))
  })[[1]]
  expect_identical(layer$type, "line")
  expect_identical(
    vapply(layer$data, function(line) line[[1]]$z, ""), c("Topic 1", "Topic 2")
  )
})

test_that("searchK() panels are a line each", {
  search <- structure(
    list(results = data.frame(
      K = 3:5, heldout = c(-6, -5.5, -5.7), residual = c(2, 1.8, 1.7),
      semcoh = c(-90, -100, -95), lbound = c(-900, -880, -870)
    )),
    class = "searchK"
  )
  panels <- stm_panels(function() plot(search))
  expect_identical(lengths(panels), rep(1L, 4))
  expect_identical(panels[[1]][[1]]$title, "Held-Out Likelihood")
  expect_equal(values(NULL, "y", panels[[2]][[1]]$data[[1]]), c(2, 1.8, 1.7))

  # searchK() itself keeps them in list columns.
  search$results[] <- lapply(search$results, as.list)
  expect_equal(stm_panels(function() plot(search)), panels)
})

test_that("plotRemoved() sets each count beside the total", {
  documents <- lapply(1:6, function(i) matrix(c(seq_len(i), rep(1, i)), 2, byrow = TRUE))
  panels <- stm_panels(function() plotRemoved(documents, lower.thresh = 1:4))
  expect_length(panels, 3L)
  expect_identical(panels[[1]][[2]]$name, "Total number of documents")
  expect_equal(values(NULL, "y", panels[[1]][[2]]$data[[1]]), c(6, 6))
  expect_equal(values(NULL, "y", panels[[2]][[1]]$data[[1]]), 1:4)
  expect_length(panels[[1]][[2]]$selectors, 1L)
})

test_that("topicCorr() is an undirected network", {
  layer <- base_r_layers(function() plot(stm::topicCorr(fit, cutoff = -1)))[[1]]
  expect_identical(layer$type, "directed_graph")
  expect_identical(layer$typeLabel, "Undirected network")
  expect_identical(values(layer, "label"), paste("Topic", 1:3))
  expect_length(layer$data[[1]]$inputs, 2L)
  expect_match(layer$selectors[[3]], "circle:nth-of-type\\(3\\)$")

  alone <- base_r_layers(function() plot(stm::topicCorr(fit, cutoff = 0.99)))[[1]]
  expect_length(alone$data, 3L)
  expect_length(alone$data[[1]]$inputs, 0L)
})

test_that("a permutation test names the observed model", {
  run <- function(at) list(c(at - 0.1, at, at + 0.1), c(at - 0.2, at, at + 0.2))
  test <- structure(
    list(ref = run(0.3), permute = list(run(0.01), run(-0.02), run(0.05))),
    class = "STMpermute"
  )
  layer <- base_r_layers(function() plot(test, topic = 1, xlab = "Effect"))[[1]]
  expect_identical(layer$type, "forest")
  expect_identical(values(layer, "x"), c(paste("Permutation", 1:3), "Observed treatment"))
  expect_equal(values(layer, "y"), c(0.01, -0.02, 0.05, 0.3))
  expect_equal(values(layer, "yMax"), c(0.11, 0.08, 0.15, 0.4))
  expect_length(unique(unlist(layer$selectors)), 4L)
})

test_that("multiSTM() charts are read, one per plot", {
  set.seed(1)
  runs <- function(from, to) matrix(stats::runif(24, from, to), 8)
  diagnostic <- structure(
    list(
      N = 8, K = 3, glob.max = 1, lb = stats::rnorm(8), mass.threshold = 0.75,
      wmat = runs(4, 10), tmat = runs(2, 9), lmat = runs(0, 2), L1mat = runs(0, 1),
      wmod = stats::runif(8), tmod = stats::runif(8), lmod = stats::runif(8),
      L1mod = stats::runif(8), semcoh = list(c(-90, -100, -95)),
      var.matrix = runs(-1, 1), confidence.ratings = stats::runif(8),
      cov.effects = list(list(parameters = rep(list(list(list(est = c(0, 0.5)))), 3))),
      reg.parameter.index = 2
    ),
    class = "MultimodDiagnostic"
  )
  types <- lapply(1:18, function(ind) {
    lapply(stm_panels(function() plot(diagnostic, ind = ind)), function(layers) {
      vapply(layers, `[[`, "", "type")
    })
  })
  expect_true(all(c("hist", "point", "line") %in% unlist(types)))
  expect_false("unknown" %in% unlist(types))
  expect_true(all(lengths(types) > 0L))

  effects <- stm_panels(function() plot(diagnostic, ind = 4))[[1]]
  expect_identical(vapply(effects[-1], `[[`, "", "name"), c("Zero", "Reference run"))
  expect_equal(effects[[3]]$data[[1]][[1]]$x, 0.5)

  expect_message(
    stm_panels(function() plot(diagnostic, ind = 1:2)), "2 pages.*choose it with `ind`"
  )
})

test_that("quotes are read in the order they are printed", {
  quotes <- c("the first of these", "a second, which is longer than it")
  layer <- base_r_layers(function() plotQuote(quotes, width = 10, main = "Said"))[[1]]
  expect_identical(layer$type, "point")
  expect_setequal(values(layer, "label"), quotes)
  first <- Filter(function(point) point$x == 1, layer$data)[[1]]
  expect_identical(first$label, quotes[[1]])
  expect_identical(first$xLabel, "Quote 1")
  expect_equal(first$y, 4)

  thoughts <- structure(
    list(index = list(1:2, 1:2), docs = list(quotes, rev(quotes))),
    class = "findThoughts"
  )
  expect_message(stm_panels(function() plot(thoughts)), "2 pages")
  expect_length(stm_panels(function() {
    par(mfrow = c(1, 2))
    plot(thoughts)
  }), 2L)
})

test_that("selected models are read topic by topic, with each average", {
  models <- structure(
    list(
      runout = list(fit, fit), semcoh = list(c(-90, -80, -85), c(-70, -75, -95)),
      exclusivity = list(c(8, 9, 7), c(9.5, 8.5, 9))
    ),
    class = "selectModel"
  )
  layers <- base_r_layers(function() plotModels(models))
  expect_length(layers, 2L)
  expect_identical(values(layers[[1]], "zGroup"), rep(c("Model 1", "Model 2"), each = 3))
  expect_equal(values(layers[[1]], "x"), unlist(models$semcoh))
  expect_equal(values(layers[[2]], "x"), c(-85, -80))
  expect_identical(values(layers[[2]], "label"), c("Model 1", "Model 2"))
})

test_that("topicQuality() names each topic", {
  documents <- lapply(1:30, function(i) rbind(((i * 7 + 0:9 * 11) %% 215) + 1, 1))
  utils::capture.output(layer <- base_r_layers(function() topicQuality(fit, documents))[[1]])
  expect_identical(layer$type, "point")
  expect_identical(values(layer, "label"), paste("Topic", 1:3))
  expect_equal(values(layer, "x"), stm::semanticCoherence(fit, documents))
})

test_that("topicLasso() is a dot per term", {
  skip_if_not_installed("glmnet")
  outcome <- data.frame(y = fit$theta[, 1] * 5 - fit$theta[, 2] * 3)
  utils::capture.output(layer <- suppressWarnings(
    base_r_layers(function() topicLasso(y ~ 1, outcome, fit))
  )[[1]])
  expect_identical(layer$type, "dot")
  expect_identical(layer$orientation, "horz")
  expect_identical(layer$axes$x$label, "Effect on Outcome")
  expect_match(values(layer, "y"), "^Topic ")
  expect_false(is.unsorted(values(layer, "x")))
})

test_that("cloud() is stm's for a model and lattice's for a formula", {
  skip_if_not_installed("wordcloud")
  layer <- base_r_layers(function() cloud(fit, topic = 1, max.words = 5))[[1]]
  expect_identical(layer$type, "word_cloud")

  skip_if_not_installed("lattice")
  threshold <- 5
  chart <- cloud(
    Sepal.Length ~ Sepal.Width * Petal.Length,
    data = iris, groups = Species, subset = Sepal.Length > threshold
  )
  expect_s3_class(chart, "trellis")
  expect_identical(sum(lengths(chart$panel.args.common$z)), sum(iris$Sepal.Length > 5))
})

test_that("a drawing returns what stm returns, and draws the same with maidr off", {
  effect <- stm_effect()
  draw <- function() {
    set.seed(3)
    plot(effect, "treatment", method = "pointestimate")
  }
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  device_id <- grDevices::dev.cur()
  recorded <- withVisible(draw())
  clear_base_r_device(device_id)

  old <- options(maidr.base_r = FALSE)
  on.exit(options(old), add = TRUE)
  untouched <- withVisible(draw())
  expect_equal(recorded, untouched)
  expect_false(maidr:::has_device_calls(device_id))
})

test_that("stm itself is left as it is", {
  before <- environment(stm::plotQuote)
  base_r_layers(function() plotQuote("one"))
  expect_identical(environment(stm::plotQuote), before)
  expect_identical(before, asNamespace("stm"))
})

test_that("charts of stm share a page with others", {
  panels <- stm_panels(function() {
    par(mfrow = c(1, 2))
    plot(fit, main = "Topics")
    barplot(c(a = 1, b = 2), main = "Bars")
  })
  expect_identical(
    vapply(panels, function(layers) layers[[1]]$title, ""), c("Topics", "Bars")
  )
  expect_match(panels[[1]][[1]]$selectors[[1]], "graphics-plot-1-lines")
})

test_that("every function stm exports to draw with has a copy in maidr", {
  skip_if_not_installed("codetools")
  ns <- asNamespace("stm")
  functions <- Filter(is.function, mget(ls(ns), envir = ns))
  called <- lapply(functions, function(f) {
    # `wordcloud::wordcloud()` and `igraph::plot.igraph()` are called by name.
    qualified <- intersect(c("wordcloud", "plot.igraph"), all.names(body(f)))
    c(codetools::findGlobals(f, merge = FALSE)$functions, qualified)
  })
  # Each draws what the others are called on: through graphics, or a function
  # of stm's that is.
  drawing <- c(ls(asNamespace("graphics")), "wordcloud", "plot.igraph")
  drawing <- setdiff(drawing, names(functions))
  repeat {
    more <- names(functions)[vapply(called, function(f) any(f %in% drawing), NA)]
    if (all(more %in% drawing)) break
    drawing <- union(drawing, more)
  }
  exported <- intersect(getNamespaceExports("stm"), drawing)
  expect_setequal(
    setdiff(exported, maidr:::STM_PLOT_METHODS), maidr:::STM_FUNCTIONS
  )
})
