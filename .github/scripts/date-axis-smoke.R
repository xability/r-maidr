#!/usr/bin/env Rscript
# Render the charts the date-axis smoke test reads, as offline documents.
#
# A date or date-time axis can be read as a number, as an ISO string in UTC,
# or a day early west of Greenwich, while the chart draws the right tick:
# that is what the 2026-12-05 audit found in maidr's adapters and in
# py-maidr's Plotly path (#448). The tests here read the payload; none of
# them reads what the page announces in a browser whose clock is in another
# zone. This writes the charts that check needs.
#
# Line, point, bar, area, dodged bar, stacked bar and candlestick layers,
# each over:
#
# * `Date`, several days, `scale_x_date()`;
# * `POSIXct` in UTC, several hours of one day, `scale_x_datetime()`;
# * `POSIXct` in America/New_York across the start of daylight saving time
#   (2026-03-08), where the hour after 01:00 is 03:00;
# * `POSIXct` in Asia/Kolkata, whose offset is a half hour;
# * `POSIXct` in UTC drawn under `scale_x_datetime(timezone = "Asia/Tokyo")`;
# * `Date`, and `POSIXct` in America/New_York, with a break at every point
#   and a label that writes the date and time in full, so the announcement
#   can be compared with the tick text the page draws.
#
# Beside each `<name>.html` goes `<name>.json`: for every point its y, the
# date or date-time it stands for written in the zone the axis is drawn in,
# and the label of the tick drawn at it, when one is. The zone is the
# scale's: its `timezone`, else the data's `tzone` -- which is how ggplot2
# draws the ticks. Every y differs, so a reading pairs one x with one y.
#
#     Rscript .github/scripts/date-axis-smoke.R <out-dir>

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1) {
  stop("usage: date-axis-smoke.R <out-dir>", call. = FALSE)
}
out <- args[1]
dir.create(out, showWarnings = FALSE, recursive = TRUE)

suppressPackageStartupMessages({
  library(maidr)
  library(ggplot2)
})
options(maidr.auto_show = FALSE)

ys <- c(3, 7, 4, 9, 5, 8)

hours <- function(start, tz) {
  as.POSIXct(start, tz = tz) + 3600 * (0:5)
}

scenarios <- list(
  list(
    name = "date",
    x = as.Date("2026-01-01") + 0:5,
    scale = scale_x_date()
  ),
  list(
    name = "datetime-utc",
    x = hours("2026-01-15 00:00:00", "UTC"),
    scale = scale_x_datetime()
  ),
  list(
    name = "datetime-new-york-dst",
    x = hours("2026-03-08 00:00:00", "America/New_York"),
    scale = scale_x_datetime()
  ),
  list(
    name = "datetime-kolkata",
    x = hours("2026-01-15 09:00:00", "Asia/Kolkata"),
    scale = scale_x_datetime()
  ),
  list(
    name = "datetime-utc-drawn-in-tokyo",
    x = hours("2026-01-15 00:00:00", "UTC"),
    scale = scale_x_datetime(timezone = "Asia/Tokyo")
  ),
  list(
    name = "date-full-ticks",
    x = as.Date("2026-01-01") + 0:5,
    scale = scale_x_date(breaks = as.Date("2026-01-01") + 0:5, date_labels = "%Y-%m-%d")
  ),
  list(
    name = "datetime-new-york-full-ticks",
    x = hours("2026-03-08 00:00:00", "America/New_York"),
    scale = scale_x_datetime(
      breaks = hours("2026-03-08 00:00:00", "America/New_York"),
      date_labels = "%Y-%m-%d %H:%M",
      timezone = "America/New_York"
    )
  )
)

# Each builds its chart from the frame of one scenario. The dodged and
# stacked bars draw two groups with the same heights, so whichever group
# the keyboard walks, each x has one y; a stacked group's values are read
# per segment. A candlestick closes at y: maidr.js reads a candle's close
# first ("close value is 3, trend is bull") (#456).
geoms <- list(
  line = function(frame, width) ggplot(frame, aes(x, y)) + geom_line(),
  point = function(frame, width) ggplot(frame, aes(x, y)) + geom_point(),
  bar = function(frame, width) ggplot(frame, aes(x, y)) + geom_col(width = width),
  area = function(frame, width) ggplot(frame, aes(x, y)) + geom_area(),
  dodged = function(frame, width) {
    ggplot(two_groups(frame), aes(x, y, fill = g)) +
      geom_col(position = "dodge", width = width)
  },
  stacked = function(frame, width) {
    ggplot(two_groups(frame), aes(x, y, fill = g)) +
      geom_col(position = "stack", width = width)
  },
  candlestick = function(frame, width) {
    frame$open <- frame$y - 0.2
    frame$high <- frame$y + 0.4
    frame$low <- frame$y - 0.4
    frame$close <- frame$y
    ggplot(frame, aes(x = x, open = open, high = high, low = low, close = close)) +
      tidyquant::geom_candlestick()
  }
)

two_groups <- function(frame) {
  rbind(
    transform(frame, g = "a"),
    transform(frame, g = "b")
  )
}

# The zone ggplot2 draws a date-time axis in: the scale's own `timezone`
# when the chart sets one; else the zone the data carries, which a default
# scale (whose `timezone` is NULL) draws in; else UTC. A date has none.
drawn_zone <- function(scale, x) {
  if (inherits(x, "Date")) {
    return(NULL)
  }
  tz <- scale$timezone
  if (is.null(tz) || !nzchar(tz)) {
    tz <- attr(x, "tzone")
  }
  if (is.null(tz) || !nzchar(tz[[1]])) "UTC" else tz[[1]]
}

expected_text <- function(x, tz) {
  if (inherits(x, "Date")) {
    return(format(x, "%Y-%m-%d"))
  }
  format(x, "%Y-%m-%d %H:%M:%S", tz = tz)
}

written <- 0L
for (scenario in scenarios) {
  frame <- data.frame(x = scenario$x, y = ys)
  width <- if (inherits(scenario$x, "Date")) 0.8 else 0.8 * 3600
  for (geom in names(geoms)) {
    plot <- geoms[[geom]](frame, width) + scenario$scale +
      labs(x = "when", y = "value")
    name <- paste0(scenario$name, "-", geom)

    built <- ggplot_build(plot)
    tz <- drawn_zone(built$layout$panel_scales_x[[1]], scenario$x)
    params <- built$layout$panel_params[[1]]$x
    # A break outside the limits is not drawn: ggplot2 gives it as NA, but
    # still labels it.
    breaks <- params$get_breaks()
    labels <- as.character(params$get_labels())
    labels[is.na(breaks)] <- NA_character_
    at <- as.numeric(scenario$x)
    tick <- vapply(at, function(value) {
      hit <- which(!is.na(breaks) & abs(breaks - value) < 1e-6)
      if (length(hit)) labels[[hit[[1]]]] else NA_character_
    }, character(1))

    sidecar <- list(
      name = name,
      geom = geom,
      zone = if (is.null(tz)) "date" else tz,
      # Ticks written as the payload writes a date or date-time: the
      # announcement has to contain them as they stand.
      full_ticks = grepl("full-ticks", scenario$name),
      ticks = labels[!is.na(labels) & nzchar(labels)],
      points = lapply(seq_along(at), function(i) {
        list(
          y = ys[[i]],
          x = expected_text(scenario$x[i], tz),
          tick = if (is.na(tick[[i]])) NULL else tick[[i]]
        )
      })
    )

    save_html(plot, file.path(out, paste0(name, ".html")), use_cdn = FALSE)
    jsonlite::write_json(
      sidecar,
      file.path(out, paste0(name, ".json")),
      auto_unbox = TRUE,
      pretty = TRUE,
      null = "null"
    )
    written <- written + 1L
  }
}

cat(written, "documents written to", out, "\n")
