# A chart is measured with the font it is exported in.
#
# maidr lays a chart out before it exports it, and the layout is measured on
# the current device: Base R places margins and labels from the widths of
# their text. The export draws on svglite. Laid out on pdf(NULL), text was
# measured with Helvetica's metrics and drawn with svglite's font, which
# agreed only while svglite's "sans" measured as Helvetica does; svglite
# 2.3.0 picks the system's "sans" (DejaVu Sans on most Linux systems), and
# Base R text moved by a pixel or two from where R draws it. These compare
# a width measured where maidr lays a chart out with the same width on the
# export's device, so they hold whatever font svglite picks.

export_width <- function(string) {
  maidr:::open_svg_device(7, 5)
  on.exit(grDevices::dev.off(), add = TRUE)
  graphics::plot.new()
  graphics::strwidth(string, units = "inches")
}

label <- "A label of some length, 0123456789"

test_that("a Base R chart is recorded on a page that measures text as the export does", {
  testthat::skip_if_not_installed("svglite")

  measured <- NULL
  maidr:::base_r_recorded_drawing(
    function() {
      graphics::plot.new()
      measured <<- graphics::strwidth(label, units = "inches")
    },
    c(width = 7, height = 5)
  )

  testthat::expect_identical(measured, export_width(label))
})

test_that("a drawing grabbed off-screen is measured as the export measures it", {
  testthat::skip_if_not_installed("svglite")

  measured <- NULL
  grid::grid.grabExpr(
    {
      graphics::plot.new()
      measured <<- graphics::strwidth(label, units = "inches")
    },
    width = 7, height = 5, warn = 0,
    device = maidr:::open_measuring_device
  )

  testthat::expect_identical(measured, export_width(label))
})

test_that("the measuring page leaves the device that was current", {
  testthat::skip_if_not_installed("svglite")

  grDevices::pdf(NULL)
  before <- grDevices::dev.cur()
  on.exit(grDevices::dev.off(before), add = TRUE)

  device <- maidr:::open_measuring_device(4, 3)
  testthat::expect_identical(grDevices::dev.size("in"), c(4, 3))
  grDevices::dev.off(device)
  grDevices::dev.set(before)

  testthat::expect_identical(grDevices::dev.cur(), before)
})
