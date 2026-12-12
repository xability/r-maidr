write_page <- function(dir, head) {
  dir.create(file.path(dir, "lib"), showWarnings = FALSE)
  page <- file.path(dir, "index.html")
  writeLines(paste0("<html><head>", head, "</head><body></body></html>"), page)
  page
}

test_that("local scripts and stylesheets are inlined", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  writeLines("var a = 1;", file.path(dir, "lib", "a.js"))
  writeLines("p { color: red; }", file.path(dir, "lib", "a.css"))
  page <- write_page(
    dir,
    '<script src="lib/a.js"></script><link rel="stylesheet" href="lib/a.css">'
  )

  html <- maidr:::maidr_inline_local_assets(page)

  expect_match(html, "<script>var a = 1;</script>", fixed = TRUE)
  expect_match(html, "<style>p { color: red; }</style>", fixed = TRUE)
  expect_false(grepl("lib/a", html, fixed = TRUE))
})

test_that("only stylesheet links are inlined", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  writeLines("not css", file.path(dir, "lib", "icon.png"))
  page <- write_page(dir, '<link rel="icon" href="lib/icon.png">')

  html <- maidr:::maidr_inline_local_assets(page)

  expect_match(html, '<link rel="icon" href="lib/icon.png">', fixed = TRUE)
  expect_false(grepl("<style>", html, fixed = TRUE))
})

test_that("remote URLs, absolute paths and missing files are left alone", {
  dir <- withr::local_tempdir()
  head <- paste0(
    '<script src="https://cdn.example/x.js"></script>',
    '<script src="//cdn.example/y.js"></script>',
    '<script src="/abs/z.js"></script>',
    '<script src="lib/missing.js"></script>'
  )
  page <- write_page(dir, head)

  html <- maidr:::maidr_inline_local_assets(page)

  expect_match(html, head, fixed = TRUE)
})

test_that("a closing tag inside an inlined body cannot end it early", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  writeLines('var s = "</script>";', file.path(dir, "lib", "a.js"))
  writeLines("a::after { content: '</style>'; }", file.path(dir, "lib", "a.css"))
  page <- write_page(
    dir,
    '<script src="lib/a.js"></script><link rel="stylesheet" href="lib/a.css">'
  )

  html <- maidr:::maidr_inline_local_assets(page)

  expect_equal(lengths(regmatches(html, gregexpr("</script>", html, fixed = TRUE))), 1L)
  expect_equal(lengths(regmatches(html, gregexpr("</style>", html, fixed = TRUE))), 1L)
})

test_that("every occurrence of a tag is inlined", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  writeLines("var a = 1;", file.path(dir, "lib", "a.js"))
  tag <- '<script src="lib/a.js"></script>'
  page <- write_page(dir, paste0(tag, tag))

  html <- maidr:::maidr_inline_local_assets(page)

  expect_equal(lengths(regmatches(html, gregexpr("var a = 1;", html, fixed = TRUE))), 2L)
  expect_false(grepl("lib/a.js", html, fixed = TRUE))
})

test_that("single-quoted attributes are left as they are", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  writeLines("var a = 1;", file.path(dir, "lib", "a.js"))
  head <- "<script src='lib/a.js'></script>"
  page <- write_page(dir, head)

  html <- maidr:::maidr_inline_local_assets(page)

  expect_match(html, head, fixed = TRUE)
})

test_that("text that is inlined is not searched for tags again", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  writeLines("not css", file.path(dir, "lib", "b.css"))
  link <- '<link rel="stylesheet" href="lib/b.css">'
  writeLines(paste0("var t = '", link, "';"), file.path(dir, "lib", "a.js"))
  page <- write_page(dir, paste0('<script src="lib/a.js"></script>', link))

  html <- maidr:::maidr_inline_local_assets(page)

  # The link in the page is inlined; the one inside the script is just text.
  expect_match(html, paste0("<script>var t = '", link, "';</script>"), fixed = TRUE)
  expect_match(html, "<style>not css</style>", fixed = TRUE)
  expect_equal(lengths(regmatches(html, gregexpr("not css", html, fixed = TRUE))), 1L)
})

test_that("inlined assets keep the order of the page", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  for (name in c("a", "b", "c")) {
    writeLines(paste0("var ", name, " = 1;"), file.path(dir, "lib", paste0(name, ".js")))
  }
  scripts <- paste0('<script src="lib/', c("c", "a", "b"), '.js"></script>', collapse = "")
  page <- write_page(dir, paste0(scripts, "<title>t</title>"))

  html <- maidr:::maidr_inline_local_assets(page)

  ordered <- paste0(
    "<script>var c = 1;</script>",
    "<script>var a = 1;</script>",
    "<script>var b = 1;</script>",
    "<title>t</title>"
  )
  expect_match(html, ordered, fixed = TRUE)
})

test_that("replacement text is inserted literally", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  writeLines("var r = '$1 \\1 \\\\';", file.path(dir, "lib", "a.js"))
  page <- write_page(dir, '<script src="lib/a.js"></script>')

  html <- maidr:::maidr_inline_local_assets(page)

  expect_match(html, "var r = '$1 \\1 \\\\';", fixed = TRUE)
})

test_that("maidr_webr_display() calls options(maidr.webr_display)", {
  got <- NULL
  withr::local_options(maidr.webr_display = function(html) got <<- html)

  maidr:::maidr_webr_display("<p>hi</p>")

  expect_equal(got, "<p>hi</p>")
})

test_that("maidr_webr_display() falls back to a file and says where", {
  withr::local_options(maidr.webr_display = NULL)
  skip_if(identical(R.version$os, "emscripten"))

  expect_message(file <- maidr:::maidr_webr_display("<p>hi</p>"), "Running under webR")

  expect_true(file.exists(file))
  expect_equal(readLines(file, warn = FALSE), "<p>hi</p>")
})

test_that("display_html() takes the webR path when is_webr() is TRUE", {
  seen <- FALSE
  testthat::local_mocked_bindings(
    is_webr = function() TRUE,
    display_html_webr = function(html_doc) seen <<- TRUE,
    .package = "maidr"
  )

  maidr:::display_html(htmltools::tags$p("x"))

  expect_true(seen)
})

test_that("display_html_file() takes the webR path when is_webr() is TRUE", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "lib"))
  writeLines("var a = 1;", file.path(dir, "lib", "a.js"))
  page <- write_page(dir, '<script src="lib/a.js"></script>')
  shown <- NULL
  testthat::local_mocked_bindings(
    is_webr = function() TRUE,
    maidr_webr_display = function(html) shown <<- html,
    .package = "maidr"
  )

  maidr:::display_html_file(page)

  expect_match(shown, "<script>var a = 1;</script>", fixed = TRUE)
})

test_that("is_webr() is FALSE on a native build", {
  skip_if(identical(R.version$os, "emscripten"))
  expect_false(maidr:::is_webr())
})

test_that("under webR, xml2 is loaded before systemfonts can be (#380)", {
  loaded <- NULL
  load <- function(name) loaded <<- c(loaded, name)
  testthat::local_mocked_bindings(is_webr = function() TRUE, .package = "maidr")

  expect_true(maidr:::maidr_webr_load_xml2_first(loaded = c("base", "grid"), load = load))
  expect_equal(loaded, "xml2")

  # Already loaded: nothing to do.
  loaded <- NULL
  maidr:::maidr_webr_load_xml2_first(loaded = c("xml2", "systemfonts"), load = load)
  expect_null(loaded)

  # Too late: said, and nothing loaded.
  expect_warning(
    ok <- maidr:::maidr_webr_load_xml2_first(loaded = "systemfonts", load = load),
    "systemfonts was loaded before xml2"
  )
  expect_false(ok)
  expect_null(loaded)
})

test_that("a native build leaves xml2 to load when it is needed", {
  loaded <- NULL
  testthat::local_mocked_bindings(is_webr = function() FALSE, .package = "maidr")

  maidr:::maidr_webr_load_xml2_first(loaded = "base", load = function(name) loaded <<- name)

  expect_null(loaded)
})

# Loaded after systemfonts, xml2 parses with systemfonts' libxml2 and the wasm
# aborts, so show() and save_html() finish the SVG without it there.
test_that("under webR, a chart's SVG is finished without xml2 (#388)", {
  testthat::local_mocked_bindings(
    is_webr = function() TRUE,
    finish_svg_xml2 = function(...) stop("xml2 path used"),
    add_maidr_data_to_svg = function(...) stop("xml2 path used"),
    .package = "maidr"
  )
  withr::local_options(maidr.fallback_enabled = FALSE)
  file <- withr::local_tempfile(fileext = ".html")
  rows <- data.frame(x = c("a", "b"), y = c(1, 2))

  maidr::save_html(ggplot2::ggplot(rows, ggplot2::aes(x, y)) + ggplot2::geom_col(), file)

  html <- paste(readLines(file, warn = FALSE), collapse = "\n")
  expect_match(html, "<svg[^>]* maidr-data=\"\\{")
})

test_that("in webR, maidr has xml2 loaded and reads a chart's SVG once svglite has drawn", {
  skip_if_not(identical(R.version$os, "emscripten"), "needs webR (emscripten)")
  expect_true(isNamespaceLoaded("xml2"))

  # What crashed webR's wasm: xml2 parsing svglite's SVG with systemfonts'
  # libxml2 (#380).
  svg <- svglite::svgstring(width = 3, height = 2)
  grid::grid.text("x")
  grDevices::dev.off()
  doc <- xml2::read_xml(paste(svg(), collapse = "\n"))
  expect_equal(xml2::xml_name(doc), "svg")
})

test_that("in webR, a chart's SVG is finished to the bytes webR's xml2 writes", {
  skip_if_not(identical(R.version$os, "emscripten"), "needs webR (emscripten)")
  # Only safe with xml2's own libxml2: see the test above.
  skip_if_not(isNamespaceLoaded("xml2"))
  got <- NULL
  finish <- maidr:::finish_svg
  testthat::local_mocked_bindings(
    finish_svg = function(svg_content, maidr_data, candlestick = FALSE) {
      got <<- list(svg_content, maidr_data, candlestick)
      finish(svg_content, maidr_data, candlestick = candlestick)
    },
    .package = "maidr"
  )
  rows <- data.frame(x = c("a", "b & <c>", "\u00e9"), y = c(3, 5, 2))
  file <- withr::local_tempfile(fileext = ".html")

  maidr::save_html(ggplot2::ggplot(rows, ggplot2::aes(x, y)) + ggplot2::geom_col(), file)

  expect_identical(
    maidr:::finish_svg_markup(got[[1]], got[[2]], got[[3]]),
    maidr:::finish_svg_xml2(got[[1]], got[[2]], got[[3]])
  )
})

test_that("the page script hands the document to maidrWebRShow or embeds it", {
  js <- maidr:::maidr_webr_show_js("<p>100% \"quoted\"</p>")

  expect_match(js, "globalThis.maidrWebRShow", fixed = TRUE)
  expect_match(js, "document.createElement('iframe')", fixed = TRUE)
  expect_match(js, "maidr-output", fixed = TRUE)
  expect_match(js, "f.srcdoc = html", fixed = TRUE)
  # The frame is sized to its content, not to itself.
  expect_match(js, "min-height: 0 !important", fixed = TRUE)
  expect_match(js, "new MutationObserver(later)", fixed = TRUE)
  expect_match(js, "width:100%;height:450px", fixed = TRUE)
  # The frame delegates what a page's own frame does, opened from disk too (#373).
  expect_match(
    js,
    "f.setAttribute('allow', \"bluetooth 'self' 'src'; serial 'self' 'src'; hid 'self' 'src'\");",
    fixed = TRUE
  )
  # The document travels as a JSON string, so nothing in it is code, and a
  # closing tag in it cannot end the script it sits in.
  expect_match(js, '"<p>100% \\"quoted\\"<\\/p>"', fixed = TRUE)
  # The frame listener script is passed as a string, without its <script> tags.
  expect_false(grepl("<script>", js, fixed = TRUE))
})

test_that("the fallback message says why the page could not show the chart", {
  skip_if(identical(R.version$os, "emscripten"))
  withr::local_options(maidr.webr_display = NULL)

  expect_message(
    maidr:::maidr_webr_display("<p>hi</p>"),
    "could not show the chart on the page \\(.+\\)"
  )
})

test_that("a document comes back as one string with its dependencies inlined", {
  dir <- withr::local_tempdir()
  writeLines("var dep = 1;", file.path(dir, "dep.js"))
  page <- htmltools::tagList(
    htmltools::htmlDependency("dep", "1.0", src = c(file = dir), script = "dep.js"),
    htmltools::tags$p("chart")
  )

  html <- maidr:::maidr_webr_document(page)

  expect_match(html, "<script>var dep = 1;</script>", fixed = TRUE)
  expect_match(html, "<p>chart</p>", fixed = TRUE)
  expect_false(grepl("src=\"lib/", html, fixed = TRUE))
  expect_length(list.files(tempdir(), pattern = "^maidr-webr-"), 0L)
})

test_that("the listener code is the listener script without its element", {
  code <- maidr:::maidr_iframe_host_script_code()

  expect_false(grepl("<script", code, fixed = TRUE))
  expect_equal(
    maidr:::maidr_iframe_host_script(),
    paste0("<script>", code, "</script>")
  )
})

test_that("the JavaScript sent to the page parses", {
  node <- Sys.which("node")
  skip_if(!nzchar(node), "node is not installed")
  dir <- withr::local_tempdir()

  check <- function(name, code) {
    file <- file.path(dir, name)
    writeLines(code, file, useBytes = TRUE)
    system2(node, c("--check", shQuote(file)), stdout = TRUE, stderr = TRUE)
  }

  expect_null(attr(check("show.js", maidr:::maidr_webr_show_js("<p>hi</p>")), "status"))
  expect_null(attr(check("host.js", maidr:::maidr_iframe_host_script_code()), "status"))
})

test_that("the script goes to the page's thread, and the page's answer is taken", {
  seen <- list()
  testthat::local_mocked_bindings(
    maidr_webr_eval_js = function() {
      function(code, await = FALSE) {
        seen <<- list(code = code, await = await)
        TRUE
      }
    },
    .package = "maidr"
  )
  withr::local_options(maidr.webr_display = NULL)

  result <- maidr:::maidr_webr_display("<p>hi</p>")

  expect_null(result)
  # Without `await = TRUE` the code runs in webR's worker, which has no page.
  expect_true(seen$await)
  expect_match(seen$code, "<p>hi<\\/p>", fixed = TRUE)
})

test_that("a script that could not run on the page falls back to a file and says why", {
  testthat::local_mocked_bindings(
    maidr_webr_eval_js = function() {
      function(code, await = FALSE) stop("window is not defined")
    },
    .package = "maidr"
  )
  withr::local_options(maidr.webr_display = NULL)

  expect_message(
    file <- maidr:::maidr_webr_display("<p>hi</p>"),
    "could not show the chart on the page \\(window is not defined\\)"
  )
  expect_equal(readLines(file, warn = FALSE), "<p>hi</p>")
})

test_that("a page that does not take the document gets the file fallback too", {
  testthat::local_mocked_bindings(
    maidr_webr_eval_js = function() function(code, await = FALSE) FALSE,
    .package = "maidr"
  )
  withr::local_options(maidr.webr_display = NULL)

  expect_message(
    file <- maidr:::maidr_webr_display("<p>hi</p>"),
    "the page did not take the document"
  )
  expect_true(file.exists(file))
})

widget_for <- function(package) {
  switch(
    package,
    plotly = plotly::plot_ly(x = c("Mon", "Tue"), y = c(20, 14), type = "bar"),
    highcharter = highcharter::hchart(
      data.frame(x = c("Mon", "Tue"), y = c(20, 14)), "column", highcharter::hcaes(x, y)
    ),
    echarts4r = echarts4r::e_bar(
      echarts4r::e_charts(data.frame(x = c("Mon", "Tue"), y = c(20, 14)), x), y
    )
  )
}

for (package in c("plotly", "highcharter", "echarts4r")) {
  local({
    package <- package
    test_that(paste0("under webR, show() makes a ", package, " widget accessible and shows it"), {
      skip_if_not_installed(package)
      shown <- NULL
      testthat::local_mocked_bindings(
        is_webr = function() TRUE,
        display_html_webr = function(html_doc) shown <<- html_doc,
        .package = "maidr"
      )

      result <- withVisible(maidr::show(widget_for(package)))

      expect_null(result$value)
      expect_false(result$visible)
      expect_s3_class(shown, "htmlwidget")
      bound <- vapply(shown$dependencies, function(dep) identical(dep$name, "maidr"), logical(1))
      expect_true(any(bound))
    })
  })
}

test_that("under webR, show() passes use_cdn on to a widget, and the default is the bundled copy", {
  skip_if_not_installed("plotly")
  shown <- NULL
  testthat::local_mocked_bindings(
    is_webr = function() TRUE,
    display_html_webr = function(html_doc) shown <<- html_doc,
    maidr_cdn_url = function() "https://cdn.example/maidr",
    .package = "maidr"
  )
  widget <- widget_for("plotly")
  maidr_dependency <- function(w) {
    Filter(function(dep) identical(dep$name, "maidr"), w$dependencies)[[1]]
  }

  maidr::show(widget, use_cdn = TRUE)
  expect_equal(maidr_dependency(shown)$src$href, "https://cdn.example/maidr")

  maidr::show(widget)
  expect_null(maidr_dependency(shown)$src$href)
  expect_equal(maidr_dependency(shown)$package, "maidr")

  expect_error(maidr::show(widget, use_cdn = "yes"), "`use_cdn` must be TRUE or FALSE")
})

test_that("under webR, show() refuses an htmlwidget maidr cannot read, and says so", {
  testthat::local_mocked_bindings(
    is_webr = function() TRUE,
    # The argument is read first, as the real function reads it, and it is the
    # refusal that stops it.
    display_html_webr = function(html_doc) force(html_doc),
    .package = "maidr"
  )
  widget <- htmlwidgets::createWidget("somethingelse", list())

  expect_error(maidr::show(widget), "cannot read a `somethingelse` htmlwidget")
})

test_that("under webR, show() hands any other object to methods::show()", {
  testthat::local_mocked_bindings(
    is_webr = function() TRUE,
    display_html_webr = function(html_doc) stop("not for this object"),
    .package = "maidr"
  )

  expect_output(maidr::show(1:3), "[1] 1 2 3", fixed = TRUE)
})
