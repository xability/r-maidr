# The fonts maidr's svglite page measures text with
#
# Up to 2.2.2 svglite measured R's "sans", "serif" and "mono" as Arial,
# Times and Courier, each found as the closest family installed (Liberation
# Sans, Serif and Mono on a Linux with them). svglite 2.3.0 measures them as
# the system's own generic families instead, DejaVu Sans, Serif and Sans
# Mono on Ubuntu. maidr's SVG names Helvetica and Arial for "sans", and a
# Base R chart is laid out on pdf(), which measures text as Helvetica, so
# maidr's page keeps the families svglite measured with up to 2.2.2
# (`svg_system_fonts()`).

skip_if_not_installed("svglite")
skip_if_not_installed("systemfonts")

closest_family <- function(name) systemfonts::font_info(name)$family[1]

# The family svglite writes for text in `fontfamily` on maidr's page.
page_family <- function(fontfamily) {
  svg <- maidr:::open_svg_device(2, 1)
  grid::grid.text("x", gp = grid::gpar(fontfamily = fontfamily))
  grDevices::dev.off()
  page <- paste(svg(), collapse = "\n")
  written <- regmatches(page, regexpr('font-family: "[^"]*"', page))
  sub('font-family: "([^"]*)"', "\\1", written)
}

# How wide `string` is, in inches, in 12-point "sans" on a page `open` opens.
width_on <- function(open, string) {
  open()
  on.exit(grDevices::dev.off(), add = TRUE)
  grid::grid.newpage()
  grid::pushViewport(grid::viewport(gp = grid::gpar(fontfamily = "sans", fontsize = 12)))
  grid::convertWidth(grid::stringWidth(string), "in", valueOnly = TRUE)
}

test_that("maidr's page measures sans, serif and mono as svglite did up to 2.2.2", {
  wanted <- c(
    sans = "Arial",
    serif = if (.Platform$OS.type == "windows") "Times New Roman" else "Times",
    mono = "Courier"
  )
  checked <- 0L
  for (generic in names(wanted)) {
    family <- closest_family(wanted[[generic]])
    # svglite would warn on a family that is not installed as named, and
    # maidr leaves that one to svglite.
    if (!identical(closest_family(family), family)) {
      next
    }
    testthat::expect_identical(page_family(generic), family, label = generic)
    checked <- checked + 1L
  }
  testthat::skip_if(checked == 0L, "no family resolves to itself here")
})

test_that("text is as wide on maidr's page as on the pdf() a Base R chart is laid out on", {
  # Only where an Arial of Helvetica's widths is installed: elsewhere
  # svglite has never measured "sans" as pdf() does.
  testthat::skip_if_not(
    closest_family("Arial") %in% c("Arial", "Liberation Sans", "Arimo"),
    "no font of Arial's widths is installed"
  )
  pdf_page <- function() grDevices::pdf(NULL, width = 7, height = 5)
  maidr_page <- function() invisible(maidr:::open_svg_device(7, 5))
  # A dotchart()'s labels and a legend's, which R places by their width:
  # with DejaVu Sans, svglite 2.3.0's "sans" on Ubuntu, "b" is 0.94 px
  # wider at 12 px and "4 cyl" 3.8 px.
  for (string in c("b", "4 cyl", "alpha", "qa")) {
    testthat::expect_lt(
      abs(width_on(maidr_page, string) - width_on(pdf_page, string)) * 72,
      0.5,
      label = string
    )
  }
})

test_that("a family that is not installed as named is left to svglite", {
  testthat::local_mocked_bindings(
    font_info = function(family = "", ...) {
      found <- switch(family,
        Arial = "Liberation Sans",
        "Liberation Sans" = "Liberation Sans",
        Times = "Nimbus Roman",
        "Nimbus Roman" = "Nimbus Roman No9 L",
        stop("no fonts")
      )
      data.frame(family = found)
    },
    .package = "systemfonts"
  )
  # Courier fails to resolve and Times resolves to a family that does not
  # resolve to itself: neither is given to svglite.
  testthat::expect_identical(
    maidr:::svg_system_fonts(),
    list(sans = "Liberation Sans")
  )
})
