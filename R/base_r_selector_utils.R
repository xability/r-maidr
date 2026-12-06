#' Utility functions for robust selector generation in Base R plots
#'
#' These functions provide a robust way to find grob elements and generate
#' CSS selectors, independent of panel structure or hardcoded values.
#'
#' @noRd
NULL

#' Find grob by element type pattern
#'
#' Searches recursively through a grob tree to find a grob whose name matches
#' the pattern: `graphics-plot-<number>-<element_type>-<number>`
#'
#' @param grob The grob tree to search (typically from ggplotify::as.grob())
#' @param element_type The element type to search for (e.g., "rect", "lines", "points")
#' @param plot_index Optional plot index to match (for multipanel layouts)
#' @return The name of the first matching grob, or NULL if not found
find_graphics_plot_grob <- function(grob, element_type, plot_index = NULL) {
  # Pattern: graphics-plot-<number>-<element_type>-<number>
  if (!is.null(plot_index)) {
    # Match specific plot index for multipanel layouts
    pattern <- paste0("^graphics-plot-", plot_index, "-", element_type, "-[0-9]+$")
  } else {
    # Match any plot index
    pattern <- paste0("^graphics-plot-[0-9]+-", element_type, "-[0-9]+$")
  }

  search_recursive <- function(g) {
    if (!is.null(g$name)) {
      name <- as.character(g$name)
      if (grepl(pattern, name)) {
        return(name)
      }
    }

    # Search in gList (list of grobs)
    if (inherits(g, "gList")) {
      for (i in seq_along(g)) {
        result <- search_recursive(g[[i]])
        if (!is.null(result)) {
          return(result)
        }
      }
    }

    # Search in gTree children
    if (inherits(g, "gTree") && !is.null(g$children)) {
      for (i in seq_along(g$children)) {
        result <- search_recursive(g$children[[i]])
        if (!is.null(result)) {
          return(result)
        }
      }
    }

    # Search in grobs field (alternative storage used by some grobs)
    if (!is.null(g$grobs)) {
      for (i in seq_along(g$grobs)) {
        result <- search_recursive(g$grobs[[i]])
        if (!is.null(result)) {
          return(result)
        }
      }
    }

    NULL
  }

  search_recursive(grob)
}

#' Generate robust CSS selector from grob name
#'
#' Creates a CSS selector that targets SVG elements by their ID pattern,
#' without relying on panel structure or hardcoded values.
#'
#' @param grob_name The name of the grob (e.g., "graphics-plot-1-rect-1")
#' @param svg_element The SVG element type to target (e.g., "rect", "polyline")
#' @return A robust CSS selector string, or NULL if grob_name is invalid
generate_robust_css_selector <- function(grob_name, svg_element) {
  if (is.null(grob_name) || length(grob_name) == 0 || grob_name == "") {
    return(NULL)
  }

  svg_id <- paste0(grob_name, ".1")

  # Escape dots for CSS selector syntax
  escaped_id <- gsub("\\.", "\\\\.", svg_id)

  # This matches any element whose ID starts with the pattern
  paste0(svg_element, "[id^='", escaped_id, "']")
}

#' Generate robust selector for any element type
#'
#' Creates a robust CSS selector that works regardless of panel structure.
#' This is the main function that layer processors should use.
#'
#' @param grob The grob tree to analyze
#' @param element_type The element type to search for (e.g., "rect", "lines")
#' @param svg_element The SVG element to target (e.g., "rect", "polyline")
#' @param plot_index Optional plot index for multipanel layouts
#' @param max_elements Optional limit on number of elements to target
#' @return A robust CSS selector string, or NULL if element not found
generate_robust_selector <- function(
    grob,
    element_type,
    svg_element,
    plot_index = NULL,
    max_elements = NULL) {
  container_name <- find_graphics_plot_grob(grob, element_type, plot_index = plot_index)

  if (!is.null(container_name)) {
    base_selector <- generate_robust_css_selector(container_name, svg_element)

    # If max_elements is specified, limit the selector to target only that many elements
    if (!is.null(max_elements) && max_elements > 0) {
      # Use nth-child to limit to first N elements
      return(paste0(base_selector, ":nth-child(-n+", max_elements, ")"))
    }

    return(base_selector)
  }

  return(NULL)
}

#' Every grob of one plot drawn by a given element type
#'
#' `find_graphics_plot_grob()` answers with the first match, which is what a
#' chart drawing its whole layer into one grob wants. A chart drawing one grob
#' per datum -- a pie's wedges, a mosaic's tiles -- needs all of them, in the
#' order gridGraphics numbered them.
#'
#' Sorted by the trailing grob number rather than by tree order or
#' lexicographically: `density =` shading interleaves a segments grob between
#' a pie's wedges so tree order is not contiguous, and a lexicographic sort
#' would put `-polygon-10` before `-polygon-2`.
#'
#' @param grob The grob tree to search
#' @param element_type The element type, e.g. `"polygon"`
#' @param plot_index The plot (panel) index to match
#' @return Character vector of grob names, ascending by grob number
#' @keywords internal
find_graphics_plot_grobs <- function(grob, element_type, plot_index) {
  pattern <- paste0("^graphics-plot-", plot_index, "-", element_type, "-[0-9]+$")

  collect <- function(g) {
    names <- character(0)
    if (!is.null(g$name) && grepl(pattern, as.character(g$name))) {
      names <- c(names, as.character(g$name))
    }
    if (inherits(g, "gList")) {
      for (i in seq_along(g)) names <- c(names, collect(g[[i]]))
    }
    if (inherits(g, "gTree") && !is.null(g$children)) {
      for (i in seq_along(g$children)) names <- c(names, collect(g$children[[i]]))
    }
    if (!is.null(g$grobs)) {
      for (i in seq_along(g$grobs)) names <- c(names, collect(g$grobs[[i]]))
    }
    names
  }

  names <- collect(grob)
  names[order(suppressWarnings(as.integer(sub(".*-([0-9]+)$", "\\1", names))))]
}

#' The grobs of one plot that a call drew through its points
#'
#' gridGraphics numbers a plot's grobs of one element type in the order they
#' are drawn, whichever call drew them: `plot(x, y, type = "l")`, each
#' `lines()` and each smoother drawn with `lines()` share
#' `graphics-plot-<n>-lines-<k>`. A grob's number therefore does not say which
#' call drew it, and the first `lines` grob of a plot is whichever curve came
#' first. Its points do say: a `lines` grob holds the coordinates its call
#' drew, in native units, which are the data's own, or their `log10()` on a
#' logarithmic axis.
#'
#' @param grob The grob tree to search
#' @param element_type The element type, e.g. `"lines"`
#' @param plot_index The plot (panel) index to match
#' @param x,y The points the call drew
#' @return Character vector of the names of the grobs drawn through exactly
#'   those points, ascending by grob number; empty when there is none
#' @keywords internal
#' @noRd
graphics_plot_grobs_through <- function(grob, element_type, plot_index, x, y) {
  pattern <- paste0("^graphics-plot-", plot_index, "-", element_type, "-[0-9]+$")

  collect <- function(g) {
    names <- character(0)
    if (!is.null(g$name) && grepl(pattern, as.character(g$name)) &&
          grob_drawn_through(g, x, y)) {
      names <- c(names, as.character(g$name))
    }
    if (inherits(g, "gList")) {
      for (i in seq_along(g)) names <- c(names, collect(g[[i]]))
    }
    if (inherits(g, "gTree") && !is.null(g$children)) {
      for (i in seq_along(g$children)) names <- c(names, collect(g$children[[i]]))
    }
    if (!is.null(g$grobs)) {
      for (i in seq_along(g$grobs)) names <- c(names, collect(g$grobs[[i]]))
    }
    names
  }

  names <- collect(grob)
  names[order(suppressWarnings(as.integer(sub(".*-([0-9]+)$", "\\1", names))))]
}

#' Whether a grob is drawn through exactly the given points
#'
#' Each axis is compared in full, point for point and in order, with the
#' data's values and, where they are all positive, with their `log10()`, as
#' gridGraphics places a point on a logarithmic axis. A missing value matches
#' only a missing value.
#'
#' @param drawn A grob with `x` and `y`
#' @param x,y The points
#' @return `TRUE` or `FALSE`
#' @keywords internal
#' @noRd
grob_drawn_through <- function(drawn, x, y) {
  on_axis <- function(position, values) {
    position <- suppressWarnings(as.numeric(position))
    values <- suppressWarnings(as.numeric(values))
    if (length(values) == 0L || length(position) != length(values)) {
      return(FALSE)
    }
    if (isTRUE(all.equal(position, values, check.attributes = FALSE))) {
      return(TRUE)
    }
    finite <- values[is.finite(values)]
    length(finite) > 0L && all(finite > 0) &&
      isTRUE(all.equal(position, suppressWarnings(log10(values)), check.attributes = FALSE))
  }
  on_axis(drawn$x, x) && on_axis(drawn$y, y)
}

#' The frame round a Base R panel, as a selector
#'
#' `box()`, which `plot()` and `boxplot()` draw by default, outlines the plot
#' region, and gridGraphics names it `graphics-plot-<n>-box-<k>`. Named as a
#' subplot's own `selector`, it is what the frontend outlines in the lobby of
#' a figure of several panels, as lattice's panel borders are. A panel with
#' no frame of its own was outlined round the one element holding all of its
#' marks, where there was one: a bar chart's bars are one grob, but a box
#' plot's boxes, whiskers and outliers are several, and nothing on the page
#' held them and no other panel's marks, so its panel had no outline.
#'
#' @param page The page's drawing ([base_r_drawing_grob()])
#' @param plot_number The panel's plot number on the page, which names its
#'   grobs
#' @return A selector for the group of the first frame drawn, or NULL where
#'   the panel drew none
#' @keywords internal
base_r_panel_frame <- function(page, plot_number) {
  if (is.null(page) || length(plot_number) != 1L || is.na(plot_number)) {
    return(NULL)
  }
  frames <- find_graphics_plot_grobs(page, "box", plot_number)
  if (length(frames) == 0L) {
    return(NULL)
  }
  paste0("g#", frames[[1]], "\\.1")
}

#' Address one grob that a chart draws a datum into as a polygon
#'
#' A pie's wedges and a mosaic's tiles are each their own grob, so each needs
#' its own selector -- unlike a `barplot()`, whose bars all live inside one
#' rect grob. gridSVG appends `.1` to the grob name and wraps the shape in a
#' group of that id, and the `.` has to be escaped for CSS.
#'
#' @param grob_name A grob name, as `find_graphics_plot_grobs()` returns it
#' @return A CSS selector for that grob's polygon
#' @keywords internal
polygon_cell_selector <- function(grob_name) {
  escaped <- gsub("\\.", "\\\\.", paste0(grob_name, ".1"))
  paste0("#", escaped, " polygon")
}

#' The line an `abline()` call drew, as its layer reads it
#'
#' `h` and `v` are read from the call, as `extract_abline_data()` reads them,
#' and in the same order: a call giving `h` is read as its horizontal line
#' whatever else it gives. A line given by `a` and `b`, or by a fitted model,
#' is read from the two endpoints the layer holds, so a `qqline()`, whose
#' coefficients come from its sample, is read the same way.
#'
#' @param layer_info Layer information with the recorded call
#' @param series The layer's series, from its processor's `extract_data()`
#' @return `list(kind = "h" or "v", at = )`, `list(kind = "ab", a = , b = )`,
#'   or NULL when the line cannot be read
#' @keywords internal
#' @noRd
abline_drawn_line <- function(layer_info, series) {
  args <- layer_info$plot_call$args
  if (!is.null(args[["h"]])) {
    return(list(kind = "h", at = args[["h"]]))
  }
  if (!is.null(args[["v"]])) {
    return(list(kind = "v", at = args[["v"]]))
  }
  if (length(series) != 1L || length(series[[1]]) != 2L) {
    return(NULL)
  }
  coordinate <- function(axis) {
    vapply(series[[1]], function(point) {
      value <- suppressWarnings(as.numeric(point[[axis]]))
      if (length(value) == 1L) value else NA_real_
    }, numeric(1))
  }
  x <- coordinate("x")
  y <- coordinate("y")
  if (!all(is.finite(c(x, y))) || x[[1]] == x[[2]]) {
    return(NULL)
  }
  b <- (y[[2]] - y[[1]]) / (x[[2]] - x[[1]])
  list(kind = "ab", a = y[[1]] - b * x[[1]], b = b)
}

#' The `abline()` grobs of one plot that draw a given line
#'
#' gridGraphics names what `abline()` draws after the kind of line --
#' `graphics-plot-<n>-abline-ab-<k>` for a line given by `a` and `b`,
#' `-abline-h-<k>` and `-abline-v-<k>` for `h` and `v` -- and numbers each
#' kind in the order it is drawn, so neither says which call drew a grob.
#' What the grob holds does, in native units, which are the data's own, or
#' their `log10()` on a logarithmic axis. An `a`, `b` line is a lines grob
#' across the plot's x range, at `a + b * x`; on a logarithmic axis with
#' `untf = TRUE` it is the curve through the line's own points. An `h` or
#' `v` line is one segments grob holding every value the call gave, its
#' `y0` or `x0` at those values.
#'
#' @param grob The grob tree to search
#' @param plot_index The plot (panel) index to match
#' @param line The line, from `abline_drawn_line()`
#' @return Character vector of the names of the grobs drawing that line,
#'   ascending by grob number; empty when there is none
#' @keywords internal
#' @noRd
abline_grobs_drawn_by <- function(grob, plot_index, line) {
  if (is.null(line) || !isTRUE(line$kind %in% c("ab", "h", "v"))) {
    return(character(0))
  }
  pattern <- paste0("^graphics-plot-", plot_index, "-abline-", line$kind, "-[0-9]+$")

  numbers <- function(values) suppressWarnings(as.numeric(values))
  at <- function(position, values) {
    position <- numbers(position)
    values <- numbers(values)
    if (length(values) == 0L || length(position) != length(values) || anyNA(values)) {
      return(FALSE)
    }
    if (isTRUE(all.equal(position, values, check.attributes = FALSE))) {
      return(TRUE)
    }
    all(values > 0) && isTRUE(all.equal(position, log10(values), check.attributes = FALSE))
  }
  through <- function(drawn) {
    x <- numbers(drawn$x)
    y <- numbers(drawn$y)
    if (length(x) < 2L || length(x) != length(y) || !all(is.finite(x))) {
      return(FALSE)
    }
    same <- function(expected) {
      isTRUE(all.equal(y, suppressWarnings(expected), check.attributes = FALSE))
    }
    data_x <- 10^x
    same(line$a + line$b * x) ||
      same(log10(line$a + line$b * x)) ||
      same(line$a + line$b * data_x) ||
      same(log10(line$a + line$b * data_x))
  }
  drew <- switch(line$kind,
    ab = through,
    h = function(drawn) at(drawn$y0, line$at),
    v = function(drawn) at(drawn$x0, line$at)
  )

  collect <- function(g) {
    names <- character(0)
    if (!is.null(g$name) && grepl(pattern, as.character(g$name)) && isTRUE(drew(g))) {
      names <- c(names, as.character(g$name))
    }
    if (inherits(g, "gList")) {
      for (i in seq_along(g)) names <- c(names, collect(g[[i]]))
    }
    if (inherits(g, "gTree") && !is.null(g$children)) {
      for (i in seq_along(g$children)) names <- c(names, collect(g$children[[i]]))
    }
    if (!is.null(g$grobs)) {
      for (i in seq_along(g$grobs)) names <- c(names, collect(g$grobs[[i]]))
    }
    names
  }

  names <- collect(grob)
  names[order(suppressWarnings(as.integer(sub(".*-([0-9]+)$", "\\1", names))))]
}
