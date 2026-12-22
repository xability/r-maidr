# maidr_ldavis() draws the views of an LDAvis browser from its JSON.

ldavis_json <- function() {
  jsonlite::toJSON(list(
    mdsDat = data.frame(x = c(0.1, -0.2), y = c(0.3, 0), topics = 1:2, Freq = c(60, 40)),
    tinfo = data.frame(
      Term = c("a", "b", "c", "a", "b", "c", "b", "c"),
      Category = c("Default", "Default", rep("Topic1", 3), "Topic1", "Topic2", "Topic2"),
      logprob = c(2, 1, -1, -2, -3, -9, -1, -2),
      loglift = c(2, 1, 0.1, 0.2, 0.9, -9, 0.1, 0.4),
      Freq = c(9, 8, 5, 6, 2, 1, 6, 3), Total = c(9, 8, 7, 9, 8, 7, 8, 7)
    )[-6, ],
    R = 2, plot.opts = list(xlab = "PC1", ylab = "PC2"), topic.order = 2:1
  ), dataframe = "columns", auto_unbox = TRUE)
}

ldavis_figures <- function(page) {
  html <- xml2::read_html(as.character(page), options = "HUGE")
  charts <- xml2::xml_find_all(html, "//*[@data-maidr-knitr]")
  figures <- lapply(xml2::xml_attr(charts, "data-maidr-knitr"), jsonlite::fromJSON, FALSE)
  list(
    headings = xml2::xml_text(xml2::xml_find_all(html, "//h2")),
    layers = lapply(figures, function(figure) figure$subplots[[1]][[1]]$layers[[1]])
  )
}

test_that("the browser's map and terms are charts on one page", {
  devices <- grDevices::dev.list()
  page <- ldavis_figures(maidr_ldavis(ldavis_json()))
  expect_identical(grDevices::dev.list(), devices)

  expect_identical(page$headings, c(
    "Intertopic distance map", "Most salient terms",
    "Most relevant terms for topic 1 (topic 2 of the model)",
    "Most relevant terms for topic 2 (topic 1 of the model)"
  ))
  map <- page$layers[[1]]
  expect_identical(map$type, "point")
  expect_identical(map$data[[1]]$label, "Topic 1 (topic 2 of the model)")
  expect_equal(map$data[[1]]$z, 60)

  terms <- page$layers[[3]]
  expect_identical(terms$type, "dodged_bar")
  # The two most probable terms, the first on top.
  expect_identical(vapply(terms$data[[1]], `[[`, "", "y"), c("a", "c"))
  expect_equal(vapply(terms$data[[1]], `[[`, 1, "x"), c(9, 7))
  expect_equal(vapply(terms$data[[2]], `[[`, 1, "x"), c(6, 5))
})

test_that("lambda and topics choose the terms", {
  page <- ldavis_figures(maidr_ldavis(ldavis_json(), topics = 1, lambda = 0))
  expect_length(page$layers, 3L)
  expect_identical(vapply(page$layers[[3]]$data[[1]], `[[`, "", "y"), c("a", "b"))
})

test_that("anything else is refused", {
  expect_error(maidr_ldavis("{}"), "toLDAvisJson")
  expect_error(maidr_ldavis(ldavis_json(), topics = 3), "among 1 to 2")
  expect_error(maidr_ldavis(ldavis_json(), lambda = 2), "from 0 to 1")
  expect_error(maidr_ldavis(ldavis_json(), use_cdn = NA), "TRUE or FALSE")
})

test_that("a real browser's JSON is read", {
  skip_if_not_installed("stm")
  skip_if_not_installed("LDAvis")
  env <- new.env()
  utils::data("gadarianFit", package = "stm", envir = env)
  fit <- env$gadarianFit
  documents <- rep(list(rbind(1:5, 1L)), nrow(fit$theta))
  page <- ldavis_figures(maidr_ldavis(stm::toLDAvisJson(fit, documents, R = 5), topics = 1))
  expect_length(page$layers[[1]]$data, 3L)
  expect_length(page$layers[[3]]$data[[1]], 5L)
})
