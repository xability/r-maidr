# An svglite page that measures text as maidr's own page does.
#
# The tests that hold maidr's drawing of a Base R chart to R's own draw R's
# with svglite. maidr lays a Base R chart out on pdf(), which measures text
# as Helvetica, and exports it on an svglite page given the families svglite
# measured with up to 2.2.2 (`svg_system_fonts()`): Arial for "sans", found
# as Liberation Sans on Linux, of Helvetica's widths. svglite 2.3.0 measures
# "sans" as the system's own, DejaVu Sans on Ubuntu, which is wider, and R's
# drawing on a plain svglite page then placed what it lays out by the width
# of its text elsewhere than pdf() does: a dotchart()'s labels 0.96 px to the
# right, a centred legend's labels 0.57 px to 3.9 px. Where a string's width
# is drawn is the font's business, not maidr's; R's drawing is held to
# maidr's with both measuring in the same fonts.
reference_svglite <- function(file, width = 7, height = 5, ...) {
  svglite::svglite(
    file,
    width = width, height = height,
    system_fonts = maidr:::svg_system_fonts(), ...
  )
}
