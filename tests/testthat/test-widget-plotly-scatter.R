skip_if_not_installed("plotly")

# Two groups share both coordinates. A match on x and y alone cannot
# distinguish the measurements, and the order of traces differs from the rows.
plotly_scatter_data <- function() {
  data.frame(
    x = c(1, 1, 2, 2), y = c(5, 5, 6, 6), hp = c(40, 100, 70, 30),
    site = factor(c("B", "A", "B", "A"), levels = c("A", "B")),
    code = c("w", "x", "y", "z")
  )
}

test_that("raw size values follow grouped Plotly markers through missing coordinates", {
  d <- plotly_scatter_data()
  d$x[2] <- NA
  w <- plotly::plot_ly(
    d, x = ~x, y = ~y, color = ~site, size = ~hp, customdata = ~code,
    type = "scatter", mode = "markers"
  )
  result <- suppressWarnings(widget_plotly_scatter(w, list()))
  scatter <- result$scatter
  expect_identical(scatter$zLabel, "hp")
  expect_identical(scatter$groupLabel, "site")
  expect_identical(scatter$levels, list("A", "B"))
  expect_null(names(scatter$traces))
  expect_equal(scatter$traces[[1]], list(z = list(30), group = list("A")))
  expect_equal(scatter$traces[[2]], list(z = list(40, 70), group = list("B", "B")))
  expect_null(result$widget$x$attrs[[1]]$ids)
  expect_null(result$widget$x$data[[1]]$ids)
  expect_equal(as.character(result$widget$x$data[[2]]$customdata), c("w", "y"))
})

test_that("explicit source vectors override mappings without replacing author IDs", {
  d <- plotly_scatter_data()
  w <- plotly::plot_ly(
    d, x = ~x, y = ~y, split = ~site, ids = ~code,
    type = "scatter", mode = "markers"
  )
  request <- list(
    z = c(0, NA, 2, 3), group = c("u", "v", "v", "u"),
    zLabel = "Depth", groupLabel = "Team"
  )
  result <- widget_plotly_scatter(w, request)
  expect_identical(result$scatter$zLabel, "Depth")
  expect_identical(result$scatter$groupLabel, "Team")
  expect_null(result$scatter[["z"]])
  expect_null(result$scatter[["group"]])
  expect_equal(result$scatter$traces[[1]], list(z = list(NA_real_, 3), group = list("v", "u")))
  expect_equal(result$scatter$traces[[2]], list(z = list(0, 2), group = list("u", "v")))
  expect_equal(as.character(result$widget$x$data[[1]]$ids), c("x", "z"))
  expect_identical(result$widget$x$attrs[[1]]$ids, w$x$attrs[[1]]$ids)
  expect_error(widget_plotly_scatter(w, list(z = 1:2)), "original Plotly scatter row")
})

test_that("continuous colour and symbol retain trace indexes including a colour bar", {
  w <- plotly::plot_ly(
    plotly_scatter_data(), x = ~x, y = ~y, color = ~hp, symbol = ~site,
    type = "scatter", mode = "markers", visible = "legendonly"
  )
  result <- widget_plotly_scatter(w, list())
  expect_identical(result$scatter$zLabel, "hp")
  expect_equal(result$scatter$traces[[1]]$z, list(100, 30))
  expect_equal(result$scatter$traces[[2]]$group, list("B", "B"))
  expect_length(result$scatter$traces, length(result$widget$x$data))
  expect_identical(result$widget$x$data[[1]]$visible, "legendonly")
  if (length(result$widget$x$data) == 3L) expect_null(result$scatter$traces[[3]])
})

test_that("ggplotly checks the ordered coordinates within each named group", {
  d <- plotly_scatter_data()
  w <- plotly::ggplotly(
    ggplot2::ggplot(d, ggplot2::aes(x, y, colour = site, size = hp)) +
      ggplot2::geom_point()
  )
  result <- widget_plotly_scatter(w, list())
  expect_identical(result$scatter$groupLabel, "site")
  expect_equal(result$scatter$traces[[1]]$z, list(100, 30))
  expect_equal(result$scatter$traces[[2]]$z, list(40, 70))
  w$x$data[[1]]$x <- rev(w$x$data[[1]]$x)
  expect_identical(widget_plotly_scatter(w, list())$scatter, list())
  expect_error(widget_plotly_scatter(w, list(z = d$hp)), "Cannot align")
})

test_that("unrelated traces stay untouched and ambiguous vectors are declined", {
  w <- plotly::plot_ly(x = 1:2, y = 3:4, type = "scatter", mode = "markers")
  w <- plotly::add_markers(w, x = 3:4, y = 1:2)
  expect_identical(widget_plotly_scatter(w, list())$scatter, list())
  expect_error(widget_plotly_scatter(w, list(z = 1:4)), "Cannot align")
  w <- plotly::plotly_build(plotly::plot_ly(
    plotly_scatter_data(), x = ~x, y = ~y, type = "scatter", mode = "markers"
  ))
  w$x$data[[1]]$x <- rev(w$x$data[[1]]$x)
  expect_error(widget_plotly_scatter(w, list(z = 1:4)), "Cannot align")
})

test_that("traces sharing one name are left to the ordinary reader", {
  # A name is how a trace is matched to its group. Two traces called the
  # same thing cannot be told apart, so no rows are guessed for either.
  d <- transform(plotly_scatter_data(), x = 1:4, y = 5:8)
  w <- plotly::plot_ly(type = "scatter", mode = "markers")
  w <- plotly::add_markers(w, data = d[1:2, ], x = ~x, y = ~y, name = "same")
  w <- plotly::add_markers(w, data = d[3:4, ], x = ~x, y = ~y, name = "same")
  expect_identical(widget_plotly_scatter(w, list())$scatter, list())
  expect_error(
    widget_plotly_scatter(w, list(z = d$hp, group = as.character(d$site))),
    "Cannot align"
  )

  w <- plotly::plot_ly(
    d, x = ~x, y = ~y, color = ~site, name = "same",
    type = "scatter", mode = "markers"
  )
  expect_identical(suppressWarnings(widget_plotly_scatter(w, list()))$scatter, list())
})

test_that("an already built scatter can omit a missing coordinate without shifting z", {
  d <- plotly_scatter_data()
  d$y[2] <- NA
  w <- plotly::plot_ly(d, x = ~x, y = ~y, type = "scatter", mode = "markers")
  w <- suppressWarnings(plotly::plotly_build(w))
  result <- widget_plotly_scatter(w, list(z = d$hp))
  expect_equal(result$scatter$traces[[1]]$z, list(40, 70, 30))
})

test_that("the render hook preserves author fields and evaluates Plotly expressions once", {
  d <- plotly_scatter_data()
  calls <- 0L
  observe <- function(x) {
    calls <<- calls + 1L
    x
  }
  w <- plotly::plot_ly(
    d, x = ~x, y = ~y, color = ~site, ids = ~code, customdata = ~hp,
    text = ~observe(code), type = "scatter", mode = "markers"
  )
  w <- maidr_htmlwidget(w, z = ~hp)
  expect_identical(maidr_htmlwidget(w), w)
  expect_identical(calls, 0L)

  folder <- tempfile()
  dir.create(folder)
  on.exit(unlink(folder, recursive = TRUE), add = TRUE)
  file <- file.path(folder, "scatter.html")
  htmlwidgets::saveWidget(w, file, selfcontained = FALSE)
  expect_identical(calls, 1L)
  doc <- xml2::read_html(file)
  json <- xml2::xml_find_first(doc, "//script[@type='application/json']")
  payload <- jsonlite::fromJSON(xml2::xml_text(json), simplifyVector = FALSE)
  expect_equal(payload$x$data[[1]]$ids, list("x", "z"))
  expect_equal(payload$x$data[[1]]$customdata, list(100, 30))
  scatter <- payload$jsHooks$render[[1]]$data$scatter
  expect_identical(scatter$zLabel, "hp")
  expect_equal(scatter$traces[[1]]$z, list(100, 30))
  expect_equal(scatter$traces[[2]]$group, list("B", "B"))
})

test_that("a non-scatter keeps Plotly's ordinary build and empty settings", {
  w <- plotly::plot_ly(plotly_scatter_data(), x = ~x, y = ~y, color = ~site, type = "bar")
  result <- widget_plotly_scatter(w, list())
  expect_identical(result$scatter, list())
  expect_identical(result$widget$x$data, plotly::plotly_build(w)$x$data)
})

test_that("a numeric code used as a factor leaves size available for depth", {
  d <- data.frame(x = c(2, 1, 1, 2), y = c(3, 2, 2, 1),
                  cyl = c(8, 4, 8, 4), hp = c(80, 40, 20, 60))
  w <- plotly::ggplotly(
    ggplot2::ggplot(d, ggplot2::aes(x, y, colour = factor(cyl), size = hp)) +
      ggplot2::geom_point()
  )
  s <- widget_plotly_scatter(w, list())$scatter
  expect_identical(s$levels, list("4", "8"))
  expect_identical(s$zLabel, "hp")
  expect_equal(s$traces[[1L]]$z, list(40, 60))
  expect_equal(s$traces[[2L]]$z, list(80, 20))
})
