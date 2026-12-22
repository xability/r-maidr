# These tests exercise the payload as htmlwidgets writes it. The browser
# checks follow the resulting points through the live region and group views.
widget_scatter_payload <- function(widget) {
  hook <- tail(widget$jsHooks$render, 1L)[[1L]]
  jsonlite::fromJSON(htmlwidgets:::toJSON(hook$data), simplifyVector = FALSE)$scatter
}

widget_scatter_stub <- function(series) {
  htmlwidgets::createWidget(
    "highchart", x = list(hc_opts = list(series = series)), package = "highcharter"
  )
}

test_that("the scatter bridge is bundled, idempotent and version gated", {
  w <- widget_scatter_stub(list(list(type = "scatter", data = list(c(1, 2)))))
  attached <- maidr_htmlwidget(w, z = 0, group = "North")
  expect_identical(maidr_htmlwidget(attached), attached)
  deps <- Filter(function(dep) dep$name == "maidr-widget-scatter", attached$dependencies)
  expect_length(deps, 1L)
  for (script in deps[[1]]$script) {
    expect_true(file.exists(system.file(deps[[1]]$src$file, script, package = "maidr")))
  }
  mapping <- widget_scatter_payload(attached)
  expect_equal(mapping$traces[[1]]$z, list(0))
  expect_identical(mapping$traces[[1]]$group, list("North"))

  withr::local_options(maidr.cdn_version = "5.1.0")
  expect_warning(old <- maidr_htmlwidget(w, use_cdn = TRUE, z = 0), "5.2.0")
  expect_null(widget_scatter_payload(old))
  expect_false(any(vapply(old$dependencies, function(dep) {
    dep$name == "maidr-widget-scatter"
  }, logical(1))))
})

test_that("each series gets its own point columns with gaps kept in place", {
  series <- list(
    list(type = "line", data = list(1, 2)),
    list(type = "bubble", data = list(
      list(x = 1, y = 3, hp = 0, team = "red"),
      list(x = 1, y = 3, hp = NA_real_, team = NA_character_)
    )),
    list(type = "scatter", data = list(list(x = 1, y = 3, hp = 40, team = "blue")))
  )
  w <- widget_scatter_stub(series)
  result <- maidr_htmlwidget(w, z = ~hp, group = ~team, group_label = "Crew")
  expect_identical(result$x, w$x)
  s <- widget_scatter_payload(result)
  expect_length(s$traces, 3L)
  expect_null(s$traces[[1L]])
  expect_equal(s$traces[[2L]]$z, list(0, NULL))
  expect_identical(s$traces[[2L]]$group, list("red", NULL))
  expect_equal(s$traces[[3L]]$z, list(40))
  expect_identical(s$zLabel, "hp")
  expect_identical(s$groupLabel, "Crew")
  expect_error(maidr_htmlwidget(w, z = 1:3), "multiple series")
  expect_error(maidr_htmlwidget(w, z = ~other), "other")
  expect_error(maidr_htmlwidget(w, z = ~log(hp)), "single column")
})

test_that("a categorical z keeps its factor order and invalid mappings fail early", {
  w <- widget_scatter_stub(list(list(type = "scatter", data = list(3, 4, 5))))
  team <- factor(c("Blue", "Red", "Blue"), levels = c("Red", "Blue"))
  s <- widget_scatter_payload(maidr_htmlwidget(w, z = team, z_label = "Team"))
  expect_identical(s$levels, list("Red", "Blue"))
  expect_identical(s$traces[[1L]]$group, as.list(as.character(team)))
  expect_identical(s$groupLabel, "Team")
  expect_null(s$traces[[1L]][["z"]])
  codes <- widget_scatter_payload(maidr_htmlwidget(w, group = c(6, 4, 8)))
  expect_identical(codes$levels, list("4", "6", "8"))
  expect_error(maidr_htmlwidget(w, z = 1), "per source")
  expect_error(maidr_htmlwidget(w, z = team, group = team), "one category")
  expect_error(maidr_htmlwidget(w, z = 1:3, group = "A"), "per scatter row")
  expect_error(maidr_htmlwidget(w, z_label = " "), "nonempty string")
  expect_error(maidr_htmlwidget(w, z = matrix(1:3)), "numeric vector")
  expect_error(maidr_htmlwidget(w, group = list(1)), "vector of categories")
  bar <- widget_scatter_stub(list(list(type = "bar", data = list(3, 4))))
  expect_error(maidr_htmlwidget(bar, z = 1:2), "No scatter")
})

test_that("echarts4r column mappings follow its sort even for coincident points", {
  skip_if_not_installed("echarts4r")
  d <- data.frame(x = c(3, 1, 1, 2), y = c(5, 5, 5, 1), hp = c(2, 0, 9, 10),
                  team = factor(c("B", "A", "B", "A")))
  chart <- echarts4r::e_scatter(echarts4r::e_charts(d, x), y)
  result <- maidr_htmlwidget(chart, z = ~hp, group = ~team)
  s <- widget_scatter_payload(result)
  expect_identical(result$x$renderer, "svg")
  expect_equal(s$traces[[1L]]$z, list(0, 9, 10, 2))
  expect_identical(s$traces[[1L]]$group, list("A", "B", "A", "B"))
  expect_error(maidr_htmlwidget(chart, group = ~missing), "missing")
})

test_that("highcharter source columns stay in their own bubble series", {
  skip_if_not_installed("highcharter")
  d <- data.frame(x = 1:4, y = 4:1, hp = c(30, 40, 50, 60), team = c("B", "A", "B", "A"))
  chart <- highcharter::hchart(d, "bubble", highcharter::hcaes(x = x, y = y, z = hp, group = team))
  s <- widget_scatter_payload(maidr_htmlwidget(chart, z = ~hp, z_label = "Power"))
  expect_identical(s$zLabel, "Power")
  for (i in seq_along(chart$x$hc_opts$series)) {
    series <- chart$x$hc_opts$series[[i]]
    expect_equal(unlist(s$traces[[i]]$z), d$hp[d$team == series$name])
  }
})
