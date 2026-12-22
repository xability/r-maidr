#' Read a ggplot2 scale's transformation
#'
#' ggplot2 3.5 renamed the accessor; the field it reads is the same one.
#' Returns NULL when the scale carries no transformation at all, which is
#' the case for a discrete scale.
#'
#' @param scale A panel scale from \code{built$layout$panel_scales_x} or
#'   \code{panel_scales_y}
#' @return The transformation object, or NULL
#' @keywords internal
scale_transformation <- function(scale) {
  if (is.null(scale)) {
    return(NULL)
  }
  transformation <- tryCatch(scale$get_transformation(), error = function(e) NULL)
  if (is.null(transformation)) {
    transformation <- tryCatch(scale$trans, error = function(e) NULL)
  }
  transformation
}

#' Whether a scale's transformation is a logarithm, of any base
#'
#' Asked of what it does rather than of its name, which spells the base
#' (`log-10`, `log-2`, `log-2.718282`). `log1p` and `pseudo_log` are not
#' logarithms near zero, and answer FALSE.
#'
#' @param transformation A transformation object, or NULL
#' @return TRUE or FALSE
#' @keywords internal
#' @noRd
is_log_transformation <- function(transformation) {
  if (is.null(transformation) || !is.function(transformation$inverse)) {
    return(FALSE)
  }
  back <- tryCatch(
    suppressWarnings(as.numeric(transformation$inverse(c(0, 1, 2)))),
    error = function(e) NULL
  )
  length(back) == 3L && all(is.finite(back)) && back[2] > 1 &&
    isTRUE(all.equal(back, c(1, back[2], back[2]^2)))
}

#' The transformation applied to one axis of a built plot
#'
#' @param built Built plot from \code{ggplot2::ggplot_build()}
#' @param axis \code{"x"} or \code{"y"}
#' @param panel_id Panel index for faceted plots, or NULL for the first
#' @return The transformation object, or NULL when there is none to undo
#' @keywords internal
panel_transformation <- function(built, axis = "x", panel_id = NULL) {
  if (is.null(built) || is.null(built$layout)) {
    return(NULL)
  }
  scales <- if (identical(axis, "y")) {
    built$layout$panel_scales_y
  } else {
    built$layout$panel_scales_x
  }
  if (is.null(scales) || length(scales) == 0) {
    return(NULL)
  }

  index <- 1L
  if (!is.null(panel_id)) {
    candidate <- suppressWarnings(as.integer(panel_id))
    # Free scales give one entry per panel; fixed scales give one for all,
    # and a panel id past the end there is not an error but the shared scale.
    if (!is.na(candidate) && candidate >= 1L && candidate <= length(scales)) {
      index <- candidate
    }
  }

  transformation <- scale_transformation(scales[[index]])
  if (is.null(transformation) || identical(transformation$name, "identity")) {
    return(NULL)
  }
  transformation
}

#' Whether a transformation adds
#'
#' A stack drawn under a transformation is drawn at the sum of its parts
#' only when the transformation adds: t(a) + t(b) = t(a + b), and t(0) = 0.
#' `identity` and `reverse` do; `log10` and `sqrt` do not. Checked on a few
#' values, so a custom transformation is judged by what it does.
#'
#' @param transformation A transformation object, or NULL for none
#' @return TRUE when the transformation adds, or cannot be evaluated on
#'   numbers (a date or time scale); FALSE otherwise
#' @noRd
transformation_adds <- function(transformation) {
  if (is.null(transformation) || !is.function(transformation$transform)) {
    return(TRUE)
  }
  probe <- c(0, 1, 2, 3, 5)
  t <- tryCatch(
    suppressWarnings(transformation$transform(probe)),
    error = function(e) NULL
  )
  if (!is.numeric(t) || length(t) != length(probe)) {
    return(TRUE)
  }
  if (any(!is.finite(t))) {
    return(FALSE)
  }
  scale <- max(abs(t), 1)
  close <- function(a, b) abs(a - b) <= 1e-9 * scale
  close(t[1], 0) && close(t[2] + t[3], t[4]) && close(t[3] + t[4], t[5])
}

#' Put built positions back into the space the reader sees
#'
#' ggplot2 applies a scale transformation \emph{before} the stat runs, so
#' \code{ggplot_build()}'s data is in transformed space. Read straight
#' through, a \code{scale_x_log10()} chart announces log10 coordinates under
#' the original axis label: a scatter of prices from $5.50 to $9,403 reads as
#' 0.744 to 3.973 under "Price (USD)" (#158).
#'
#' Nothing is missing from such a chart and nothing errors. The structure is
#' right, the point count is right, the label is right, and the numbers are
#' false -- with no signal a reader could catch, since "these look small" is
#' not checkable without the chart you cannot see.
#'
#' \code{coord_trans()} needs no special case and deliberately gets none. It
#' transforms at draw time, after the stat, so its built data is already in
#' data space \emph{and} its scale reports \code{identity} -- the same
#' comparison that skips an untransformed chart skips it too. Testing for
#' "is there a log axis" would have inverted it wrongly.
#'
#' Applied at the point a value is emitted rather than to the frame as a
#' whole, and that placement is load-bearing: \code{scale_*_reverse()}
#' negates, so a frame inverted before a sort would order rows opposite to
#' the way they were drawn, and selectors indexed by that order would land on
#' the wrong element. Ordering follows the drawn scale; only the announced
#' number is put back.
#'
#' @param values Positions read from the built data
#' @param built Built plot from \code{ggplot2::ggplot_build()}
#' @param axis \code{"x"} or \code{"y"}
#' @param panel_id Panel index for faceted plots, or NULL for the first
#' @return The values in data space, unchanged when there is nothing to undo
#' @keywords internal
untransform_positions <- function(values, built, axis = "x", panel_id = NULL) {
  if (!is.numeric(values) || length(values) == 0) {
    # A discrete position is an index into the scale's levels, not a
    # measurement, and has no transformation to undo.
    return(values)
  }
  transformation <- panel_transformation(built, axis, panel_id)
  if (is.null(transformation) || !is.function(transformation$inverse)) {
    return(values)
  }
  restored <- tryCatch(transformation$inverse(values), error = function(e) NULL)
  if (is.null(restored) || length(restored) != length(values)) {
    return(values)
  }
  restored
}

#' Put date-times into the time zone their axis is drawn in
#'
#' A `POSIXct` carries the zone it is written in, and ggplot2 draws a
#' date-time axis in the scale's: its `timezone`, else the data's own.
#' Written in the data's zone under `scale_x_datetime(timezone =
#' "Asia/Tokyo")`, a bar over UTC date-times read "2026-01-15 00:00:00"
#' beside the tick "09:00" it is drawn at (#448). The zone is read from the
#' scale's transformation, whose inverse builds its date-times in it, as a
#' line's x is recovered (`untransform_positions()`). The instants are
#' unchanged; only the zone they are written in is.
#'
#' @param values Values read from the data
#' @param built Built plot from \code{ggplot2::ggplot_build()}, or NULL
#' @param axis \code{"x"} or \code{"y"}
#' @param panel_id Panel index for faceted plots, or NULL for the first
#' @return `values`, with the axis's zone when they are `POSIXct` on a
#'   date-time axis, unchanged otherwise
#' @keywords internal
#' @noRd
in_axis_zone <- function(values, built, axis = "x", panel_id = NULL) {
  if (!inherits(values, "POSIXct") || is.null(built)) {
    return(values)
  }
  transformation <- panel_transformation(built, axis, panel_id)
  is_time <- !is.null(transformation) &&
    identical(transformation$name, "time") &&
    is.function(transformation$inverse)
  if (!is_time) {
    return(values)
  }
  zone <- tryCatch(attr(transformation$inverse(0), "tzone"), error = function(e) NULL)
  if (length(zone) == 0 || is.na(zone[[1]]) || !nzchar(zone[[1]])) {
    return(values)
  }
  attr(values, "tzone") <- zone[[1]]
  values
}

#' Dates and date-times as the text a reader hears, in their axis's zone
#'
#' A layer that reads its categories from the data column (a dodged or
#' stacked bar) turned a date-time into a level with `as.character()`, in
#' the data's zone and with midnight's time left off, so under
#' `scale_x_datetime(timezone = "Asia/Tokyo")` a dodged bar at the tick
#' "09:00" read "2026-01-15" beside a line reading "2026-01-15 09:00:00"
#' (#456). The values are put in the axis's zone (`in_axis_zone()`) and
#' written as a line writes them (`time_text()`). The text sorts in time
#' order, so a level order taken from it is the axis's.
#'
#' @param values Values read from the data
#' @param built Built plot from \code{ggplot2::ggplot_build()}, or NULL
#' @param axis \code{"x"} or \code{"y"}
#' @param panel_id Panel index for faceted plots, or NULL for the first
#' @return Character text for dates and date-times, `values` unchanged
#'   otherwise
#' @keywords internal
#' @noRd
axis_time_values <- function(values, built, axis = "x", panel_id = NULL) {
  if (inherits(values, "POSIXlt")) {
    values <- as.POSIXct(values)
  }
  if (!inherits(values, c("Date", "POSIXct"))) {
    return(values)
  }
  time_text(in_axis_zone(values, built, axis, panel_id))
}
