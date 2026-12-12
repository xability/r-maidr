#' Common SVG and HTML utilities
#'
#' This file contains common utilities for SVG manipulation, maidr data
#' injection, and HTML generation that work for all plot types.
#'
#' @importFrom grid grid.newpage grid.draw
#' @importFrom stats setNames
#' @noRd
NULL

# Counter for unique ID generation
.maidr_id_counter <- new.env(parent = emptyenv())
.maidr_id_counter$value <- 0L

#' Generate a unique ID for MAIDR plots
#'
#' Creates a unique identifier combining timestamp and counter to ensure
#' uniqueness even when multiple plots are created within the same second.
#'
#' @return Character string with unique ID
#' @keywords internal
generate_unique_id <- function() {
  .maidr_id_counter$value <- .maidr_id_counter$value + 1L
  # Process ID (not sample.int) for cross-session uniqueness: drawing a
  # random number here would silently advance the user's RNG state and
  # break set.seed() reproducibility of their scripts.
  paste0(
    as.integer(Sys.time()) * 1000 + .maidr_id_counter$value,
    "-",
    Sys.getpid()
  )
}

#' Create enhanced SVG with maidr data
#'
#' The chart is drawn on an svglite page of the size [chart_canvas_size()]
#' gives, at 72 pixels to the inch: the SVG's `width`, `height` and `viewBox`
#' are that size.
#'
#' @param gt A gtable object
#' @param maidr_data The maidr-data structure
#' @param width,height The size to draw the chart at, in inches, or `NULL`
#'   for maidr's own. A chart with a candlestick layer is drawn at least
#'   12 x 6 in, which keeps quantmod `chartSeries()`'s title, its bracketed
#'   date range and its date labels inside the SVG (quantmod issue #129).
#' @return Character vector of SVG content
#' @keywords internal
create_enhanced_svg <- function(gt, maidr_data, width = NULL, height = NULL) {
  # Save current device
  current_dev <- grDevices::dev.cur()

  has_candlestick <- length(collect_candlestick_layers(maidr_data)) > 0L
  size <- chart_canvas_size(width, height, candlestick = has_candlestick)
  dev_width <- size[["width"]]
  dev_height <- size[["height"]]

  # Draw on the svglite page the SVG is exported from, so everything
  # measured below (the violin coordinates) is measured on the layout the
  # reader sees.
  svg_string <- open_svg_device(dev_width, dev_height)
  svg_dev <- grDevices::dev.cur()
  on.exit(
    {
      if (svg_dev %in% grDevices::dev.list()) grDevices::dev.off(svg_dev)
      if (current_dev > 1 && current_dev %in% grDevices::dev.list()) {
        grDevices::dev.set(current_dev)
      }
    },
    add = TRUE
  )

  # The repairs have to happen here rather than after drawing: the
  # export reads the grid display list, so only the tree that was actually
  # drawn is the one it exports.
  grid.newpage()
  if (has_candlestick) {
    gt <- clip_chartseries_panel_rects(gt)
  }
  stacks <- take_bar_stacks(maidr_data)
  maidr_data <- stacks$maidr_data
  grid.draw(normalise_negative_rects(split_vectorised_curve_grobs(
    repair_na_text_justification(outline_bar_stacks(gt, stacks$stacks))
  )))

  # Inject svg_x/svg_y coordinates into violin_kde layers while we have
  # access to the grid viewports (must happen after grid.draw but before
  # closing the device)
  maidr_data <- inject_violin_kde_svg_coords(gt, maidr_data)

  svg_content <- export_svg_scene(svg_string, dev_width, dev_height)

  finish_svg(svg_content, maidr_data, candlestick = has_candlestick)
}

#' Post-process the exported SVG and add the maidr-data attribute
#'
#' Under webR, libxml2 may be systemfonts' copy, which aborts the wasm when
#' xml2 parses with it (#388), so the SVG is finished there without it, to
#' the same bytes: see [finish_svg_markup()]. Everywhere else xml2 does it,
#' in [finish_svg_xml2()].
#'
#' @param svg_content Character vector of SVG lines, as exported
#' @param maidr_data The maidr-data structure
#' @param candlestick Whether the chart has a candlestick layer
#' @return Character vector of SVG lines
#' @keywords internal
finish_svg <- function(svg_content, maidr_data, candlestick = FALSE) {
  if (is_webr()) {
    return(finish_svg_markup(svg_content, maidr_data, candlestick = candlestick))
  }
  finish_svg_xml2(svg_content, maidr_data, candlestick = candlestick)
}

#' [finish_svg()] with xml2
#' @inheritParams finish_svg
#' @return Character vector of SVG lines
#' @keywords internal
finish_svg_xml2 <- function(svg_content, maidr_data, candlestick = FALSE) {
  # Candlestick post-processing + maidr-data injection. Parse the SVG
  # ONCE and apply all transformations to the same xml2 document (which
  # xml2 mutates in place); re-parsing between each step is O(document)
  # per step and dominated rendering time for large charts.
  if (candlestick && requireNamespace("xml2", quietly = TRUE)) {
    svg_doc <- tryCatch(
      xml2::read_xml(paste(svg_content, collapse = "\n")),
      error = function(e) NULL
    )
    if (!is.null(svg_doc)) {
      # Inject candlestick open/close virtual line elements before
      # serializing the maidr-data attribute so that the bundled maidr JS
      # can resolve `selectors.open` / `selectors.close` against real DOM
      # nodes (bypassing its Y-axis-flip-unaware auto-derivation
      # heuristic).
      inject_candlestick_open_close_doc(svg_doc, maidr_data)
      # Reposition quantmod chartSeries' bracketed date-range header so it
      # right-aligns inside the viewBox (upstream quantmod #129).
      adjust_chartseries_bracket_doc(svg_doc)
      # Remove the misaligned bottom-axis line and tick marks from
      # chartSeries candlestick output (date labels remain).
      strip_chartseries_date_axis_doc(svg_doc)
      # Remove the right y-axis line and ticks from chartSeries
      # candlestick output: the echoed tree draws them inside the plot
      # region. The price labels stay.
      strip_chartseries_right_axis_doc(svg_doc)
      set_maidr_data_attr(svg_doc, maidr_data)
      return(strsplit(as.character(svg_doc), "\n")[[1]])
    }
  }

  add_maidr_data_to_svg(svg_content, maidr_data)
}

#' Repair NA text-grob justification so gridSVG can export the tree
#'
#' `gridGraphics::grid.echo()` translates some base graphics text into grid
#' text grobs that leave `vjust` (and, in principle, `hjust`) as NA and defer
#' to the grob's `just` field instead. gridSVG 1.7.7 passes the raw value to
#' `gridSVG:::justTovjust()`, which branches on it directly and fails with
#' "missing value where TRUE/FALSE needed", aborting `gridSVG::grid.export()`
#' from `devGrob.text`. `graphics::pie()` is the case that bites: it labels
#' every wedge, so before this repair no base R pie chart could be exported at
#' all -- `pie(..., labels = NA)`, which draws no text, exported fine, which is
#' what pins the failure on these grobs. `barplot()` and friends are
#' unaffected because their text grobs already carry a numeric justification.
#'
#' Only NA components of text grobs are rewritten, so a grob that already has
#' a usable justification passes through untouched. 0.5 is exactly what grid
#' resolves NA to for the `just = "centre"` these grobs declare, so the drawn
#' output is byte-identical.
#'
#' This was an upstream gridSVG/gridGraphics incompatibility rather than
#' anything maidr introduced. The svglite export leaves justification to grid
#' and does not need it; it is kept because it changes nothing grid draws and
#' costs one pass over the tree.
#'
#' @param grob A grob, gTree, gList, or gtable (or NULL)
#' @return The same tree with NA `hjust`/`vjust` on text grobs set to 0.5
#' @keywords internal
repair_na_text_justification <- function(grob) {
  if (is.null(grob)) {
    return(grob)
  }

  if (inherits(grob, "text")) {
    if (!is.null(grob$hjust) && anyNA(grob$hjust)) {
      grob$hjust[is.na(grob$hjust)] <- 0.5
    }
    if (!is.null(grob$vjust) && anyNA(grob$vjust)) {
      grob$vjust[is.na(grob$vjust)] <- 0.5
    }
    return(grob)
  }

  if (inherits(grob, "gList")) {
    for (i in seq_along(grob)) {
      grob[[i]] <- repair_na_text_justification(grob[[i]])
    }
    return(grob)
  }

  if (inherits(grob, "gTree") && !is.null(grob$children)) {
    for (i in seq_along(grob$children)) {
      grob$children[[i]] <- repair_na_text_justification(grob$children[[i]])
    }
  }

  # Alternative child storage used by gtable and some composite grobs
  if (!is.null(grob$grobs)) {
    for (i in seq_along(grob$grobs)) {
      grob$grobs[[i]] <- repair_na_text_justification(grob$grobs[[i]])
    }
  }

  grob
}

#' Restate a rect grob's negative heights and widths as positive ones
#'
#' `gridSVG::grid.export()` warns "number of items to replace is not a
#' multiple of replacement length" on any rect grob drawn with a negative
#' height or width, and the warning reaches `save_html()`, where a plot that
#' warns falls back to a picture.
#'
#' Measured on a bare `rectGrob()` with nothing else to it: four rects with
#' positive heights export silently, and the same four with two heights
#' negated warn. So this is an upstream gridSVG defect rather than anything
#' about a particular chart -- but it is reached by an ordinary one.
#' `assocplot()` draws every tile from a baseline with `just = c("left",
#' "bottom")` and a signed height, so a cell below expectation is a negative
#' height by construction (#266); every association plot would warn.
#'
#' A rect at `(y, h)` with `h < 0` covers the same pixels as one at
#' `(y + h, |h|)`, so the drawing is unchanged -- only the arithmetic gridSVG
#' does with it. The same holds for `x` and a negative width.
#'
#' The svglite export draws negative extents correctly; the repair is kept
#' because it changes nothing drawn.
#'
#' @param grob A grob, gTree, gList, or gtable (or NULL)
#' @return The same tree with every rect's extent stated positively
#' @keywords internal
normalise_negative_rects <- function(grob) {
  if (is.null(grob)) {
    return(grob)
  }

  if (inherits(grob, "rect")) {
    flipped <- flip_negative_extent(
      grob$y, grob$height, rect_anchor(grob, "vertical")
    )
    grob$y <- flipped$position
    grob$height <- flipped$extent
    flipped <- flip_negative_extent(
      grob$x, grob$width, rect_anchor(grob, "horizontal")
    )
    grob$x <- flipped$position
    grob$width <- flipped$extent
    return(grob)
  }

  for (field in c("children", "grobs")) {
    if (!is.null(grob[[field]])) {
      for (i in seq_along(grob[[field]])) {
        grob[[field]][[i]] <- normalise_negative_rects(grob[[field]][[i]])
      }
    }
  }
  if (inherits(grob, "gList")) {
    for (i in seq_along(grob)) {
      grob[[i]] <- normalise_negative_rects(grob[[i]])
    }
  }
  grob
}

#' Clip chartSeries' lower-panel rects to their plot region
#'
#' `quantmod::chartSeries()` draws its volume panel (`addVo()`) as bars from
#' zero, in a panel whose y range starts near the smallest volume, and leaves
#' R to clip them to the plot region, as base graphics do by default. The
#' tree `gridGraphics::grid.echo()` rebuilds from that drawing places those
#' bars in `graphics-plot-<N>`, which does not clip, rather than in the
#' `graphics-plot-<N>-clip` viewport it builds beside it, so every bar ran on
#' past the panel's lower border into the date labels.
#'
#' Each rect of a panel below the first is moved into that panel's `-clip`
#' viewport, when the tree has one. The rect keeps its name, so its element
#' id, and the selectors built from it, are unchanged; only the viewport
#' groups around it are named after the clipping viewport, and the export
#' clips them as R clipped the drawing. The price panel is left alone: its
#' candles lie within its range.
#'
#' @param grob A grob, gTree, gList, or gtable (or NULL)
#' @return The same tree with lower-panel rects in their clipping viewport
#' @keywords internal
clip_chartseries_panel_rects <- function(grob) {
  if (is.null(grob)) {
    return(grob)
  }
  clip_paths <- collect_viewport_paths(grob)
  clip_paths <- clip_paths[grepl("graphics-plot-[0-9]+-clip::", clip_paths)]
  if (length(clip_paths) == 0L) {
    return(grob)
  }

  move <- function(g) {
    if (inherits(g, "rect") && inherits(g$vp, "vpPath")) {
      panel <- sub("^graphics-plot-([0-9]+)-rect-[0-9]+$", "\\1", g$name)
      if (!identical(panel, g$name) && as.integer(panel) >= 2L) {
        parts <- strsplit(as.character(g$vp), "::", fixed = TRUE)[[1]]
        n <- length(parts)
        if (n >= 2L && identical(parts[[n - 1L]], paste0("graphics-plot-", panel))) {
          parts[[n - 1L]] <- paste0(parts[[n - 1L]], "-clip")
          if (paste(parts, collapse = "::") %in% clip_paths) {
            g$vp <- do.call(grid::vpPath, as.list(parts))
          }
        }
      }
      return(g)
    }
    for (field in c("children", "grobs")) {
      if (!is.null(g[[field]])) {
        for (i in seq_along(g[[field]])) {
          g[[field]][[i]] <- move(g[[field]][[i]])
        }
      }
    }
    if (inherits(g, "gList")) {
      for (i in seq_along(g)) {
        g[[i]] <- move(g[[i]])
      }
    }
    g
  }
  move(grob)
}

#' The full paths of the viewports a grob tree defines
#'
#' @param grob A grob, gTree, gList, or gtable
#' @return Character vector of `"a::b::c"` paths, from every `childrenvp`
#' @keywords internal
collect_viewport_paths <- function(grob) {
  paths <- character(0)
  walk_vp <- function(vp, prefix) {
    if (inherits(vp, "vpTree")) {
      parent <- walk_vp(vp$parent, prefix)
      for (child in vp$children) {
        walk_vp(child, parent)
      }
      return(parent)
    }
    if (inherits(vp, c("vpList", "vpStack"))) {
      here <- prefix
      for (child in vp) {
        last <- walk_vp(child, if (inherits(vp, "vpStack")) here else prefix)
        if (inherits(vp, "vpStack")) here <- last
      }
      return(here)
    }
    if (inherits(vp, "viewport")) {
      path <- if (nzchar(prefix)) paste(prefix, vp$name, sep = "::") else vp$name
      paths <<- c(paths, path)
      return(path)
    }
    prefix
  }
  walk_grob <- function(g) {
    if (is.null(g)) {
      return(invisible())
    }
    if (!is.null(g$childrenvp)) {
      walk_vp(g$childrenvp, "")
    }
    for (field in c("children", "grobs")) {
      for (child in g[[field]]) walk_grob(child)
    }
    if (inherits(g, "gList")) {
      for (child in g) walk_grob(child)
    }
  }
  walk_grob(grob)
  unique(paths)
}

#' Where a rect grob is anchored on one axis, as a fraction
#'
#' A `rectGrob()` keeps its justification in `just` and leaves `hjust` /
#' `vjust` NULL unless the caller wrote them, so neither field alone answers
#' the question. `just` may be a keyword, a number, or a length-two vector of
#' either; absent, `grid`'s own default is `"centre"`.
#'
#' Anything unrecognised answers 0.5, the default -- an anchor this cannot
#' read is one it should not move.
#'
#' @param grob A rect grob
#' @param axis `"horizontal"` or `"vertical"`
#' @return The anchor as a fraction: 0 is the low edge, 1 the high one
#' @keywords internal
rect_anchor <- function(grob, axis) {
  explicit <- if (identical(axis, "vertical")) grob$vjust else grob$hjust
  if (!is.null(explicit) && length(explicit) > 0 && !anyNA(explicit)) {
    return(as.numeric(explicit)[1])
  }

  just <- grob$just
  if (is.null(just) || length(just) == 0) {
    return(0.5)
  }
  if (is.numeric(just)) {
    # A length-two numeric is c(hjust, vjust); a single one applies to both.
    index <- if (length(just) >= 2 && identical(axis, "vertical")) 2L else 1L
    return(as.numeric(just)[index])
  }

  keywords <- if (identical(axis, "vertical")) {
    c(bottom = 0, centre = 0.5, center = 0.5, top = 1)
  } else {
    c(left = 0, centre = 0.5, center = 0.5, right = 1)
  }
  named <- keywords[as.character(just)]
  named <- named[!is.na(named)]
  if (length(named) == 0) 0.5 else as.numeric(named)[1]
}

#' Move a rect's anchor so its extent can be stated positively
#'
#' Only rects anchored at the low edge are touched. A centred or
#' high-anchored rect with a negative extent covers a different span, and
#' moving its anchor would move the rectangle rather than restate it -- so
#' those are left as they are, warning and all, rather than silently redrawn
#' somewhere else.
#'
#' @param position The rect's `x` or `y`, as a unit
#' @param extent The rect's `width` or `height`, as a unit
#' @param anchor Where the rect is anchored on this axis, from
#'   [rect_anchor()]: 0 is the low edge
#' @return List with the restated `position` and `extent`
#' @keywords internal
flip_negative_extent <- function(position, extent, anchor) {
  if (is.null(position) || is.null(extent)) {
    return(list(position = position, extent = extent))
  }
  values <- tryCatch(as.numeric(extent), error = function(e) NULL)
  if (is.null(values) || !any(values < 0, na.rm = TRUE)) {
    return(list(position = position, extent = extent))
  }
  if (!isTRUE(all.equal(anchor, 0))) {
    return(list(position = position, extent = extent))
  }

  negative <- !is.na(values) & values < 0
  # `grid` recycles a shorter position across the rects, so a single `y` with
  # several heights has to be expanded before it can be subscripted -- the
  # very mismatch this repair exists to head off.
  if (length(position) < length(values)) {
    position <- rep(position, length.out = length(values))
  }
  # `+` and `abs` on units keep the unit each value was written in, so a rect
  # given in "native" stays native and one in "npc" stays npc.
  position[negative] <- position[negative] + extent[negative]
  extent[negative] <- abs(extent[negative])
  list(position = position, extent = extent)
}


#' Split a vectorised `curve` grob into one curve per row
#'
#' `geom_curve()` draws every row of its layer as a single `curve` grob whose
#' positions *and* whose `gp` are vectors -- measured on ggplot2 3.4.4, a
#' four-row layer arrives as `GRID.curve.1` with `x1`, `y1`, `x2`, `y2` and
#' `gp$col`, `gp$fill`, `gp$lwd`, `gp$lty` all of length 4. `gridSVG`'s
#' `svgStyleAttributes()` rejects that outright --
#' "All SVG style attribute values must have length 1" -- so
#' `gridSVG::grid.export()` aborts on the whole plot and no curve chart could
#' be read at all (#195).
#'
#' A `segments` grob is equally vectorised and exports fine, because gridSVG
#' has a method that splits it into one element per segment. There is no such
#' method for `curve`, so the split is done here instead: each row becomes its
#' own `curve` grob carrying its own slice of the gpar, gathered under a gTree
#' keeping the original's name. The drawing is unchanged -- every row is drawn
#' with exactly the styling it had -- and the export gains one element per
#' row, which is what a gantt's selectors address.
#'
#' Slicing rather than scalarising is the point. Taking `gp[[1]]` would also
#' satisfy gridSVG and is visibly wrong: measured on a layer coloured by a
#' third column, the four rows export as `rgb(248,118,109)`, `rgb(0,186,56)`,
#' `rgb(97,156,255)` and `rgb(0,186,56)`, so collapsing to the first would
#' paint the whole layer red.
#'
#' This was an upstream gridSVG gap rather than anything maidr introduced.
#' The svglite export draws a vectorised curve as it is, but the split stays:
#' the element per row it gives is what a gantt's selectors address.
#'
#' @param grob A grob, gTree, gList, or gtable (or NULL)
#' @return The same tree with every multi-row `curve` grob split row-wise
#' @keywords internal
split_vectorised_curve_grobs <- function(grob) {
  if (is.null(grob)) {
    return(grob)
  }

  if (inherits(grob, "curve")) {
    return(split_one_curve(grob))
  }

  if (inherits(grob, "gList")) {
    for (i in seq_along(grob)) {
      grob[[i]] <- split_vectorised_curve_grobs(grob[[i]])
    }
    return(grob)
  }

  if (inherits(grob, "gTree") && !is.null(grob$children)) {
    for (i in seq_along(grob$children)) {
      grob$children[[i]] <- split_vectorised_curve_grobs(grob$children[[i]])
    }
  }

  # Alternative child storage used by gtable and some composite grobs
  if (!is.null(grob$grobs)) {
    for (i in seq_along(grob$grobs)) {
      grob$grobs[[i]] <- split_vectorised_curve_grobs(grob$grobs[[i]])
    }
  }

  grob
}

#' One curve grob per row of a vectorised one
#'
#' Recycling is by position, which is grid's own rule for a gpar shorter than
#' the positions it styles, so a layer given one colour for four rows keeps
#' that colour on all four rather than losing three of them.
#'
#' A single-row curve is returned untouched: it already satisfies gridSVG, and
#' wrapping it would change the element id its selector is built from.
#'
#' @param curve A `curve` grob
#' @return A gTree of one curve per row, or the grob itself when it has one row
#' @keywords internal
split_one_curve <- function(curve) {
  positions <- c("x1", "y1", "x2", "y2")
  rows <- max(vapply(positions, function(f) length(curve[[f]]), integer(1)))
  if (rows <= 1L) {
    return(curve)
  }

  pick <- function(values, index) {
    # `[` rather than `[[`: the positions are grid units, and `[` is the
    # accessor that returns a unit of length one rather than a bare number.
    if (length(values) <= 1L) values else values[((index - 1L) %% length(values)) + 1L]
  }

  children <- lapply(seq_len(rows), function(index) {
    one <- curve
    for (field in positions) {
      one[[field]] <- pick(one[[field]], index)
    }
    if (!is.null(one$gp)) {
      for (key in names(one$gp)) {
        one$gp[[key]] <- pick(one$gp[[key]], index)
      }
    }
    one$name <- paste0(curve$name, ".", index)
    # The viewport moves to the wrapper and off the children. Left on both it
    # would be pushed twice -- once for the gTree and once again inside it --
    # which nests a relative viewport inside itself and shrinks the drawing.
    # ggplot2's own curve grobs carry none, so this is a property of the split
    # rather than a repair of an observed failure, and is asserted directly.
    one$vp <- NULL
    one
  })

  grid::gTree(
    children = do.call(grid::gList, children),
    name = curve$name,
    vp = curve$vp
  )
}

#' The selector naming the outline drawn over each stacked bar
#'
#' A bar layer whose bars are stacks of rects (see
#' `Ggplot2BarLayerProcessor$stack_rows()`) is highlighted through one
#' invisible rect per bar, which [outline_bar_stacks()] draws beside the
#' stack's rects as a grob named `<rect grob>.bars`. Its rects are the bars,
#' in the order they are read, so this selector matches one element per bar.
#'
#' @param grob_name The name of the rect grob the stacks are drawn in.
#' @return A CSS selector string.
#' @keywords internal
bar_stack_selector <- function(grob_name) {
  id <- paste0(grob_name, ".bars.1")
  paste0("#", gsub(".", "\\.", id, fixed = TRUE), " rect")
}

#' Take the stacked bars a chart's layers declare
#'
#' A layer whose bars are stacks of rects carries `.bar_stacks` -- the name
#' of its rect grob and the positions of each bar's rects in it -- for
#' [outline_bar_stacks()]. The field is removed here: it describes the
#' drawing, not the data, and must not reach the emitted JSON.
#'
#' @param maidr_data The maidr-data structure.
#' @return A list: `maidr_data` without the fields, and `stacks`, one entry
#'   per layer that had one.
#' @keywords internal
take_bar_stacks <- function(maidr_data) {
  stacks <- list()
  for (row_idx in seq_along(maidr_data$subplots)) {
    for (cell_idx in seq_along(maidr_data$subplots[[row_idx]])) {
      cell <- maidr_data$subplots[[row_idx]][[cell_idx]]
      for (layer_idx in seq_along(cell$layers)) {
        stack <- cell$layers[[layer_idx]]$.bar_stacks
        if (is.null(stack)) next
        stacks[[length(stacks) + 1L]] <- stack
        maidr_data$subplots[[row_idx]][[cell_idx]]$layers[[layer_idx]]$.bar_stacks <- NULL
      }
    }
  }
  list(maidr_data = maidr_data, stacks = stacks)
}

#' Draw an invisible rect over each stacked bar
#'
#' `geom_bar(stat = "identity")` and `geom_col()` draw a category's rows as a
#' stack of rects, one per row, which reads as one bar when nothing tells the
#' segments apart. maidr.js highlights a bar through one element, so each
#' stack is given one: a rect spanning its segments, with no fill and no
#' outline, so the drawing is unchanged. The rect grob is wrapped in a gTree
#' with these rects after it; the grob keeps its name, so its rects keep
#' their ids.
#'
#' A rect grob whose position and size are not all in one unit, or whose
#' rects the stacks do not index, is left alone: its bars then have no
#' highlight, which is what they had.
#'
#' @param grob A grob, gTree, gList, or gtable (or NULL)
#' @param stacks The stacks from [take_bar_stacks()]: each a list of `grob`,
#'   a rect grob's name, and `bars`, a list of the positions of each bar's
#'   rects in it.
#' @return The same tree with the outlines drawn after each stacked grob
#' @keywords internal
outline_bar_stacks <- function(grob, stacks) {
  if (is.null(grob) || length(stacks) == 0L) {
    return(grob)
  }
  named <- stats::setNames(
    lapply(stacks, function(s) s$bars),
    vapply(stacks, function(s) s$grob, character(1))
  )

  wrap <- function(g) {
    if (inherits(g, "rect") && !is.null(g$name) && g$name %in% names(named)) {
      outline <- bar_stack_outline(g, named[[g$name]])
      if (is.null(outline)) {
        return(g)
      }
      vp <- g$vp
      g$vp <- NULL
      return(grid::gTree(
        children = grid::gList(g, outline),
        name = paste0(g$name, ".stacked"),
        vp = vp
      ))
    }
    for (field in c("children", "grobs")) {
      if (!is.null(g[[field]])) {
        for (i in seq_along(g[[field]])) {
          g[[field]][[i]] <- wrap(g[[field]][[i]])
        }
      }
    }
    if (inherits(g, "gList")) {
      for (i in seq_along(g)) {
        g[[i]] <- wrap(g[[i]])
      }
    }
    g
  }
  wrap(grob)
}

#' One rect per stacked bar, spanning the rects it is drawn as
#' @param rect A rect grob.
#' @param bars A list of the positions of each bar's rects in `rect`.
#' @return A rect grob named `<name>.bars`, or NULL when `rect` cannot be
#'   measured without a viewport.
#' @keywords internal
bar_stack_outline <- function(rect, bars) {
  fields <- list(x = rect$x, y = rect$y, width = rect$width, height = rect$height)
  if (!all(vapply(fields, grid::is.unit, logical(1)))) {
    return(NULL)
  }
  unit_name <- unique(unlist(lapply(fields, grid::unitType)))
  if (length(unit_name) != 1L) {
    return(NULL)
  }
  n <- max(lengths(fields))
  at <- unlist(bars)
  if (length(at) == 0L || anyNA(at) || min(at) < 1L || max(at) > n) {
    return(NULL)
  }
  value <- lapply(fields, function(u) rep(as.numeric(u), length.out = n))
  left <- value$x - rect_anchor(rect, "horizontal") * value$width
  bottom <- value$y - rect_anchor(rect, "vertical") * value$height
  right <- left + value$width
  top <- bottom + value$height
  span <- function(low, high, f) {
    vapply(bars, function(i) f(c(low[i], high[i]), na.rm = TRUE), numeric(1))
  }
  x0 <- span(left, right, min)
  x1 <- span(left, right, max)
  y0 <- span(bottom, top, min)
  y1 <- span(bottom, top, max)
  grid::rectGrob(
    x = grid::unit(x0, unit_name),
    y = grid::unit(y0, unit_name),
    width = grid::unit(x1 - x0, unit_name),
    height = grid::unit(y1 - y0, unit_name),
    just = c("left", "bottom"),
    gp = grid::gpar(col = NA, fill = NA),
    name = paste0(rect$name, ".bars")
  )
}

#' Inject svg_x/svg_y coordinates into violin_kde layer data
#'
#' After `grid.draw(gt)` has been called on a PDF device, this function
#' navigates to the panel viewport, maps data coordinates to SVG points,
#' and injects `svg_x`/`svg_y` into each ViolinKdePoint.  Temporary
#' metadata fields (`.panel_x_range`, `.panel_y_range`, `.is_horizontal`,
#' `.panel_index`, `.panel_name`, `data_left_x`, `data_right_x`, `data_y`) are
#' stripped from the output.
#'
#' Each violin_kde layer is mapped through the viewport of the panel it was
#' extracted from, so a violin inside a patchwork gets its own panel's
#' coordinates rather than the first panel's. Nested compositions repeat panel
#' names across levels, so the layer's `.panel_index` (its position in
#' [collect_gtable_panels()], which matches [find_patchwork_panels()]) is the
#' primary key and the name is only a fallback.
#'
#' @param gt The gtable object (used to find the panel viewport paths)
#' @param maidr_data The maidr-data structure (modified in place)
#' @return Updated maidr_data with svg_x/svg_y injected
#' @keywords internal
inject_violin_kde_svg_coords <- function(gt, maidr_data) {
  # Find violin_kde layers in the maidr_data structure
  if (is.null(maidr_data$subplots)) return(maidr_data)

  # Filtered exactly as find_patchwork_panels() filters, because
  # `.panel_index` is a position in THAT list. Collecting a wider set here
  # would shift every index by however many extra cells matched.
  panels <- Filter(
    function(p) grepl("^panel-\\d+(-\\d+)?$", p$name),
    collect_gtable_panels(gt)
  )
  single_panel <- Filter(
    function(p) identical(p$name, "panel"),
    collect_gtable_panels(gt)
  )

  # Resolve the viewport path for one layer's panel.
  panel_vp_path <- function(layer) {
    idx <- layer$.panel_index
    if (
      length(idx) == 1L && is.numeric(idx) && !is.na(idx) &&
        idx >= 1 && idx <= length(panels)
    ) {
      return(panels[[idx]]$vp_path)
    }
    if (!is.null(layer$.panel_name)) {
      for (p in panels) {
        if (identical(p$name, layer$.panel_name)) return(p$vp_path)
      }
    }
    # Single plot: the one cell literally named "panel"
    if (length(single_panel) > 0) {
      return(single_panel[[1]]$vp_path)
    }
    NULL
  }

  # Device corners of a panel, in inches from the device origin. Navigating
  # costs a viewport walk per panel, so results are memoised; NA marks a
  # panel that could not be reached, which must not be retried.
  corner_cache <- list()
  panel_corners <- function(vp_path) {
    key <- paste(vp_path, collapse = "\r")
    if (!is.null(corner_cache[[key]])) {
      hit <- corner_cache[[key]]
      return(if (identical(hit, NA)) NULL else hit)
    }
    vp <- if (length(vp_path) == 1L) {
      vp_path
    } else {
      do.call(grid::vpPath, as.list(vp_path))
    }
    # NOTE: return() inside a tryCatch handler only exits the handler, so
    # the success flag must be checked explicitly.
    navigated <- tryCatch(
      {
        grid::downViewport(vp)
        TRUE
      },
      error = function(e) FALSE
    )
    if (!navigated) {
      corner_cache[[key]] <<- NA
      return(NULL)
    }
    loc0 <- grid::deviceLoc(grid::unit(0, "npc"), grid::unit(0, "npc"))
    loc1 <- grid::deviceLoc(grid::unit(1, "npc"), grid::unit(1, "npc"))
    grid::upViewport(0)
    corners <- list(
      x0 = as.numeric(loc0$x), y0 = as.numeric(loc0$y),
      x1 = as.numeric(loc1$x), y1 = as.numeric(loc1$y)
    )
    corner_cache[[key]] <<- corners
    corners
  }

  # Walk subplots looking for violin_kde layers
  for (row_idx in seq_along(maidr_data$subplots)) {
    row <- maidr_data$subplots[[row_idx]]
    for (cell_idx in seq_along(row)) {
      cell <- row[[cell_idx]]
      if (is.null(cell$layers)) next

      for (layer_idx in seq_along(cell$layers)) {
        layer <- cell$layers[[layer_idx]]
        if (!identical(layer$type, "violin_kde")) next
        if (is.null(layer$.panel_x_range) || is.null(layer$.panel_y_range)) next

        vp_path <- panel_vp_path(layer)
        if (is.null(vp_path)) next
        corners <- panel_corners(vp_path)
        if (is.null(corners)) next
        dx0 <- corners$x0
        dy0 <- corners$y0
        dx1 <- corners$x1
        dy1 <- corners$y1

        x_range <- layer$.panel_x_range
        y_range <- layer$.panel_y_range
        is_horizontal <- isTRUE(layer$.is_horizontal)

        # Inject svg_x/svg_y into each KDE point
        for (group_idx in seq_along(layer$data)) {
          points <- layer$data[[group_idx]]
          is_left <- TRUE  # Points alternate: left, right, left, right ...

          for (pt_idx in seq_along(points)) {
            pt <- points[[pt_idx]]
            if (is.null(pt$data_left_x) || is.null(pt$data_y)) next

            # Determine which data x to use (left or right edge)
            if (is_left) {
              data_x <- pt$data_left_x
            } else {
              data_x <- pt$data_right_x
            }
            data_y <- pt$data_y

            # For horizontal violins, the axes are swapped:
            # data_left_x/data_right_x are on the y-axis (category),
            # data_y is on the x-axis (value)
            if (is_horizontal) {
              # Horizontal: category axis = y, value axis = x
              # data_x is actually in the y-axis range, data_y in x-axis range
              npc_x <- (data_y - x_range[1]) / (x_range[2] - x_range[1])
              npc_y <- (data_x - y_range[1]) / (y_range[2] - y_range[1])
            } else {
              npc_x <- (data_x - x_range[1]) / (x_range[2] - x_range[1])
              npc_y <- (data_y - y_range[1]) / (y_range[2] - y_range[1])
            }

            dev_x <- dx0 + npc_x * (dx1 - dx0)
            dev_y <- dy0 + npc_y * (dy1 - dy0)

            # gridSVG uses translate(0, height) scale(1, -1), so SVG coords
            # are device points without Y inversion
            pt$svg_x <- round(dev_x * 72, 2)
            pt$svg_y <- round(dev_y * 72, 2)

            # Strip temporary fields
            pt$data_left_x <- NULL
            pt$data_right_x <- NULL
            pt$data_y <- NULL

            points[[pt_idx]] <- pt
            is_left <- !is_left
          }
          # Sort points along the value axis for smooth keyboard navigation.
          # ViolinKdeTrace uses point order directly as the navigation order.
          #   Vertical:   value axis = Y -> sort by svg_y (bottom-to-top)
          #   Horizontal: value axis = X -> sort by svg_x (left-to-right)
          sort_vals <- if (is_horizontal) {
            vapply(points, function(p) {
              if (!is.null(p$svg_x)) p$svg_x else NA_real_
            }, numeric(1))
          } else {
            vapply(points, function(p) {
              if (!is.null(p$svg_y)) p$svg_y else NA_real_
            }, numeric(1))
          }
          if (!all(is.na(sort_vals))) {
            layer$data[[group_idx]] <- points[order(sort_vals)]
          } else {
            layer$data[[group_idx]] <- points
          }
        }

        cell$layers[[layer_idx]] <- layer
      }
      row[[cell_idx]] <- cell
    }
    maidr_data$subplots[[row_idx]] <- row
  }

  # Unconditional: every `next` above leaves a layer's internal fields in
  # place, and none of them may reach the emitted JSON. Idempotent with the
  # points already rewritten in the success path.
  strip_violin_kde_metadata(maidr_data)
}

#' Strip internal violin_kde metadata without coordinate injection
#'
#' Removes the temporary fields (`.panel_x_range`, `.panel_y_range`,
#' `.is_horizontal`, `.panel_index`, `.panel_name`, `data_left_x`,
#' `data_right_x`, `data_y`) that must never appear in the serialized
#' maidr-data JSON. Called unconditionally after coordinate injection, so a
#' layer whose panel viewport could not be navigated still comes out clean.
#'
#' @param maidr_data The maidr-data structure
#' @return Cleaned maidr_data
#' @keywords internal
strip_violin_kde_metadata <- function(maidr_data) {
  if (is.null(maidr_data$subplots)) return(maidr_data)

  for (row_idx in seq_along(maidr_data$subplots)) {
    row <- maidr_data$subplots[[row_idx]]
    for (cell_idx in seq_along(row)) {
      cell <- row[[cell_idx]]
      if (is.null(cell$layers)) next

      for (layer_idx in seq_along(cell$layers)) {
        layer <- cell$layers[[layer_idx]]
        if (!identical(layer$type, "violin_kde")) next

        layer$.panel_x_range <- NULL
        layer$.panel_y_range <- NULL
        layer$.is_horizontal <- NULL
        layer$.panel_index <- NULL
        layer$.panel_name <- NULL

        for (group_idx in seq_along(layer$data)) {
          points <- layer$data[[group_idx]]
          for (pt_idx in seq_along(points)) {
            pt <- points[[pt_idx]]
            pt$data_left_x <- NULL
            pt$data_right_x <- NULL
            pt$data_y <- NULL
            points[[pt_idx]] <- pt
          }
          layer$data[[group_idx]] <- points
        }

        cell$layers[[layer_idx]] <- layer
      }
      row[[cell_idx]] <- cell
    }
    maidr_data$subplots[[row_idx]] <- row
  }

  maidr_data
}

#' Inject candlestick open/close virtual line elements into the SVG
#'
#' tidyquant's `geom_candlestick()` draws each candle's body as a single
#' `<rect>`. Upstream maidr JS auto-derives `open` and `close` highlight
#' positions from the rect's bounding-box edges, but its heuristic assumes
#' a natural SVG y-axis (y increasing downward). gridSVG exports content
#' inside a `translate(0, h) scale(1, -1)` group, so y is flipped. The
#' upstream heuristic therefore swaps open and close on every candle.
#'
#' We sidestep the heuristic by emitting two sibling `<g>` containers (one
#' for opens, one for closes), each holding N invisible `<line>` elements
#' positioned at the correct edge of the corresponding body rect (computed
#' from the per-candle `trend`). The candlestick processor emits explicit
#' `selectors.open` / `selectors.close` referencing these groups, so JS
#' uses our placed elements directly and skips its own derivation.
#'
#' @param svg_content Character vector of SVG lines
#' @param maidr_data The maidr-data structure (read-only; used to look up
#'   per-candle `trend`)
#' @return Modified SVG content (character vector). If parsing fails or no
#'   candlestick layers are present, returns `svg_content` unchanged.
#' @keywords internal
inject_candlestick_open_close <- function(svg_content, maidr_data) {
  cs_layers <- collect_candlestick_layers(maidr_data)
  if (length(cs_layers) == 0) {
    return(svg_content)
  }
  if (!requireNamespace("xml2", quietly = TRUE)) {
    return(svg_content)
  }

  svg_text <- paste(svg_content, collapse = "\n")
  svg_doc <- tryCatch(
    xml2::read_xml(svg_text),
    error = function(e) NULL
  )
  if (is.null(svg_doc)) {
    return(svg_content)
  }

  if (!inject_candlestick_open_close_doc(svg_doc, maidr_data)) {
    return(svg_content)
  }

  strsplit(as.character(svg_doc), "\n")[[1]]
}

#' Document-level implementation of [inject_candlestick_open_close()]
#'
#' Mutates `svg_doc` in place (xml2 documents are references).
#'
#' @param svg_doc Parsed SVG document (xml2)
#' @param maidr_data The maidr-data structure
#' @return TRUE if the document was modified
#' @keywords internal
inject_candlestick_open_close_doc <- function(svg_doc, maidr_data) {
  cs_layers <- collect_candlestick_layers(maidr_data)
  if (length(cs_layers) == 0) {
    return(FALSE)
  }

  ns <- c(svg = "http://www.w3.org/2000/svg")
  modified <- FALSE

  for (layer in cs_layers) {
    body_sel <- layer$selectors$body
    if (is.null(body_sel) || !is.character(body_sel)) next

    # `body_sel` may be a length-N character vector (one selector per
    # candle). All entries share the same parent body group, so use the
    # first entry to recover the group id.
    body_sel_first <- body_sel[[1L]]
    body_id <- extract_body_grob_id(body_sel_first)
    if (is.null(body_id)) next

    rect_index <- extract_rect_index_from_id(body_id)
    if (is.null(rect_index)) next

    # Find the body grob; SVG ids contain dots which break attribute-equality
    # XPath in some parsers, so escape using a literal predicate.
    xp <- sprintf("//svg:g[@id=\"%s\"]", body_id)
    body_g <- xml2::xml_find_first(svg_doc, xp, ns)
    if (inherits(body_g, "xml_missing")) next

    rects <- xml2::xml_find_all(body_g, ".//svg:rect", ns)
    n <- length(rects)
    if (n == 0) next

    # Number of candles in the maidr layer drives line emission. If the
    # SVG rect count drifts (e.g. partially clipped panels), be defensive.
    n_candles <- length(layer$data)
    n_use <- min(n, n_candles)
    if (n_use == 0) next

    marks <- candlestick_open_close_marks(
      x = xml2::xml_attr(rects[seq_len(n_use)], "x"),
      y = xml2::xml_attr(rects[seq_len(n_use)], "y"),
      width = xml2::xml_attr(rects[seq_len(n_use)], "width"),
      height = xml2::xml_attr(rects[seq_len(n_use)], "height"),
      layer = layer,
      rect_index = rect_index
    )

    opens_node <- xml2::xml_add_sibling(
      body_g, "g",
      id = sprintf("maidr-cs-opens-%s", rect_index),
      .where = "after"
    )
    closes_node <- xml2::xml_add_sibling(
      opens_node, "g",
      id = sprintf("maidr-cs-closes-%s", rect_index),
      .where = "after"
    )
    for (attrs in marks$opens) {
      do.call(xml2::xml_add_child, c(list(opens_node, "line"), as.list(attrs)))
    }
    for (attrs in marks$closes) {
      do.call(xml2::xml_add_child, c(list(closes_node, "line"), as.list(attrs)))
    }
    modified <- TRUE
  }

  modified
}

#' The invisible open and close lines of a candlestick layer
#'
#' One pair per candle rect, at the rect's open and close edges: in the
#' flipped local space the export draws in, a smaller raw y is a lower data
#' value. A Bull candle (close > open) opens at its lower edge `y` and closes
#' at `y + h`, a Bear one the other way round, and a neutral one (open ==
#' close) has both at `y`. A rect whose geometry does not read as numbers
#' gets none.
#'
#' Shared by the xml2 path and the one under webR ([finish_svg_markup()]),
#' so the two write the same lines.
#'
#' @param x,y,width,height The rects' attributes, as strings.
#' @param layer The candlestick layer, whose `data[[i]]$trend` is read.
#' @param rect_index The index naming the layer's groups and lines.
#' @return A list of `opens` and `closes`, each a list of the lines'
#'   attributes as named character vectors.
#' @keywords internal
candlestick_open_close_marks <- function(x, y, width, height, layer, rect_index) {
  fmt <- function(v) format(v, trim = TRUE, scientific = FALSE)
  opens <- list()
  closes <- list()
  for (i in seq_along(x)) {
    xi <- suppressWarnings(as.numeric(x[[i]]))
    yi <- suppressWarnings(as.numeric(y[[i]]))
    w <- suppressWarnings(as.numeric(width[[i]]))
    h <- suppressWarnings(as.numeric(height[[i]]))
    if (any(is.na(c(xi, yi, w, h)))) next

    trend <- layer$data[[i]]$trend
    if (identical(trend, "Bull")) {
      open_y <- yi
      close_y <- yi + h
    } else if (identical(trend, "Bear")) {
      open_y <- yi + h
      close_y <- yi
    } else {
      open_y <- yi
      close_y <- yi
    }

    line <- function(id, at) {
      c(
        id = id, x1 = fmt(xi), y1 = fmt(at), x2 = fmt(xi + w), y2 = fmt(at),
        stroke = "none", fill = "none"
      )
    }
    opens[[length(opens) + 1L]] <- line(sprintf("maidr-cs-open-%s-%d", rect_index, i), open_y)
    closes[[length(closes) + 1L]] <- line(sprintf("maidr-cs-close-%s-%d", rect_index, i), close_y)
  }
  list(opens = opens, closes = closes)
}

#' Collect all candlestick layers in a maidr_data structure
#' @keywords internal
collect_candlestick_layers <- function(maidr_data) {
  out <- list()
  if (is.null(maidr_data$subplots)) return(out)
  for (row in maidr_data$subplots) {
    for (cell in row) {
      if (is.null(cell$layers)) next
      for (layer in cell$layers) {
        if (identical(layer$type, "candlestick")) {
          out[[length(out) + 1]] <- layer
        }
      }
    }
  }
  out
}

#' Extract the body `<g>` id from a candlestick `body` selector
#'
#' Input form: "#geom_rect\\.rect\\.57\\.1 rect"
#' Output: "geom_rect.rect.57.1"
#' @keywords internal
extract_body_grob_id <- function(body_selector) {
  m <- regmatches(body_selector,
                  regexpr("#[^ ]+", body_selector))
  if (length(m) == 0 || !nzchar(m)) return(NULL)
  raw <- sub("^#", "", m)
  # Unescape CSS dot escapes
  gsub("\\\\\\.", ".", raw)
}

#' Extract the trailing numeric index used to scope grouped open/close
#' element ids. For an id like "geom_rect.rect.57.1", returns "57".
#' @keywords internal
extract_rect_index_from_id <- function(grob_id) {
  # Strip the gridSVG ".1" suffix first
  base <- sub("\\.\\d+$", "", grob_id)
  m <- regmatches(base, regexpr("\\d+$", base))
  if (length(m) == 0 || !nzchar(m)) return(NULL)
  m
}

#' Reposition chartSeries date-range bracket header to prevent clipping
#'
#' `quantmod::chartSeries()` renders a bracketed date-range header
#' (e.g. `"[2024-01-12/2024-01-15]"`) via base R `title()` with `par(adj=1)`.
#' For short timeseries the text width exceeds the available right margin
#' and the closing bracket is clipped at the SVG viewBox edge. This is
#' upstream quantmod issue #129 (open since 2016, no fix). See
#' `chartSeries.chob.R` lines 205-209 for the hardcoded placement.
#'
#' Earlier we tried CSS `overflow: visible`, but that re-exposes
#' chartSeries' intentionally negative-y volume `<rect>`s which rely on
#' the SVG root's default `overflow: hidden` for clipping. Further canvas
#' enlargement is impractical: the header is anchored at ~91% of canvas
#' width regardless of total width, so even 24-inch canvases would still
#' leave the header riding the right edge.
#'
#' This helper performs surgical SVG post-processing on the exported
#' gridSVG output: it locates the bracket text element by content pattern,
#' switches its `text-anchor` to `end`, and snaps its `x` coordinate to
#' 95% of the viewBox width. The text then right-aligns within the
#' viewBox regardless of header length.
#'
#' Safety: this is a no-op when `maidr_data` contains no candlestick
#' layers (ggplot candlestick / non-candlestick plots), when xml2 is
#' unavailable, when the SVG fails to parse, when the viewBox cannot be
#' read, or when no element matches the bracket pattern.
#'
#' @param svg_content Character vector of SVG lines
#' @param maidr_data The maidr-data structure (read-only; used to detect
#'   candlestick layers)
#' @return Modified SVG content (character vector). If any guard fails,
#'   returns `svg_content` unchanged.
#' @keywords internal
adjust_chartseries_bracket <- function(svg_content, maidr_data) {
  cs_layers <- collect_candlestick_layers(maidr_data)
  if (length(cs_layers) == 0L) {
    return(svg_content)
  }
  if (!requireNamespace("xml2", quietly = TRUE)) {
    return(svg_content)
  }

  svg_text <- paste(svg_content, collapse = "\n")
  svg_doc <- tryCatch(
    xml2::read_xml(svg_text),
    error = function(e) NULL
  )
  if (is.null(svg_doc)) {
    return(svg_content)
  }

  if (!adjust_chartseries_bracket_doc(svg_doc)) {
    return(svg_content)
  }
  strsplit(as.character(svg_doc), "\n")[[1]]
}

#' Document-level implementation of [adjust_chartseries_bracket()]
#'
#' Mutates `svg_doc` in place.
#'
#' @param svg_doc Parsed SVG document (xml2)
#' @return TRUE if the document was modified
#' @keywords internal
adjust_chartseries_bracket_doc <- function(svg_doc) {
  svg_root <- xml2::xml_root(svg_doc)
  safe_x <- chartseries_bracket_x(xml2::xml_attr(svg_root, "viewBox"))
  if (is.null(safe_x)) {
    return(FALSE)
  }

  ns <- c(svg = "http://www.w3.org/2000/svg")
  text_nodes <- xml2::xml_find_all(svg_doc, ".//svg:text", ns)

  modified <- FALSE
  for (node in text_nodes) {
    content <- xml2::xml_text(node)
    if (grepl(chartseries_bracket_re, content)) {
      # The text is written inside groups that translate it (the export
      # places each label with `translate(x, y)` and draws it at its
      # origin), so its own `x` is relative to them: subtract theirs.
      offset <- sum(vapply(
        xml2::xml_find_all(node, "ancestor::svg:g[@transform]", ns),
        function(g) translate_x(xml2::xml_attr(g, "transform")),
        numeric(1)
      ))
      xml2::xml_set_attr(node, "x", format(safe_x - offset, trim = TRUE))
      xml2::xml_set_attr(node, "text-anchor", "end")
      modified <- TRUE
      break  # chartSeries emits at most one bracket header
    }
  }

  modified
}

# chartSeries' date-range header: [YYYY-MM-DD/YYYY-MM-DD], allowing
# whitespace around it.
chartseries_bracket_re <- paste0(
  "^\\s*\\[\\s*\\d{4}-\\d{2}-\\d{2}",
  "\\s*/\\s*",
  "\\d{4}-\\d{2}-\\d{2}\\s*\\]\\s*$"
)

#' Where chartSeries' date-range header is moved to
#'
#' @param viewbox The SVG's `viewBox`, or `NA`.
#' @return 95% of the viewBox's width (5% right padding), or `NULL` when it
#'   cannot be read.
#' @keywords internal
chartseries_bracket_x <- function(viewbox) {
  if (length(viewbox) != 1L || is.na(viewbox)) {
    return(NULL)
  }
  vb_parts <- suppressWarnings(
    as.numeric(strsplit(unname(viewbox), "\\s+")[[1]])
  )
  if (length(vb_parts) < 4L || any(is.na(vb_parts)) || vb_parts[3] <= 0) {
    return(NULL)
  }
  vb_parts[3] * 0.95
}

#' The x offset of an SVG `translate()` transform
#'
#' @param transform The `transform` attribute value
#' @return The first `translate()`'s x, or 0 when there is none
#' @keywords internal
translate_x <- function(transform) {
  m <- regmatches(
    transform,
    regexec("translate\\(\\s*([-+0-9.eE]+)", transform)
  )[[1]]
  if (length(m) < 2L) {
    return(0)
  }
  value <- suppressWarnings(as.numeric(m[[2]]))
  if (is.na(value)) 0 else value
}

#' Strip the bottom axis line and tick marks from chartSeries candlestick SVG
#'
#' quantmod::chartSeries() emits a bottom date axis (axis line, tick
#' marks, and "Jan 12 2024" labels). The axis line and
#' tick marks are drawn slightly off-center from the candles (chartSeries
#' places ticks at evenly-spaced positions that do not always coincide
#' with the candle centers), which reads as a visual misalignment.
#' This helper removes the axis line and tick marks but preserves the
#' date labels themselves so the chart still communicates which date
#' each candle represents visually. Per-row date info is also encoded
#' in the maidr-data JSON for the screen reader.
#'
#' The relevant groups have IDs of the form
#' `graphics-plot-N-bottom-axis-(line|ticks)-...`; we match by
#' substring with `contains(@id, 'bottom-axis-(line|ticks)-')` and
#' explicitly leave `bottom-axis-labels-` untouched.
#'
#' Safety: no-op when `maidr_data` contains no candlestick layers
#' (ggplot candlestick / non-candlestick plots use different SVG IDs
#' and are unaffected), when xml2 is unavailable, when SVG parsing
#' fails, or when no matching groups are found.
#'
#' @param svg_content Character vector of SVG lines
#' @param maidr_data The maidr-data structure (read-only; used to
#'   detect candlestick layers)
#' @return Modified SVG content (character vector). If any guard
#'   fails, returns `svg_content` unchanged.
#' @keywords internal
strip_chartseries_date_axis <- function(svg_content, maidr_data) {
  cs_layers <- collect_candlestick_layers(maidr_data)
  if (length(cs_layers) == 0L) {
    return(svg_content)
  }
  if (!requireNamespace("xml2", quietly = TRUE)) {
    return(svg_content)
  }

  svg_text <- paste(svg_content, collapse = "\n")
  svg_doc <- tryCatch(
    xml2::read_xml(svg_text),
    error = function(e) NULL
  )
  if (is.null(svg_doc)) {
    return(svg_content)
  }

  if (!strip_chartseries_date_axis_doc(svg_doc)) {
    return(svg_content)
  }
  strsplit(as.character(svg_doc), "\n")[[1]]
}

#' Document-level implementation of [strip_chartseries_date_axis()]
#'
#' Mutates `svg_doc` in place.
#'
#' @param svg_doc Parsed SVG document (xml2)
#' @return TRUE if the document was modified
#' @keywords internal
strip_chartseries_date_axis_doc <- function(svg_doc) {
  ns <- c(svg = "http://www.w3.org/2000/svg")
  modified <- FALSE

  # Strip only the axis line and tick marks; keep the date labels.
  for (id_substr in chartseries_date_axis_ids) {
    xpath <- sprintf("//svg:g[contains(@id, '%s')]", id_substr)
    nodes <- xml2::xml_find_all(svg_doc, xpath, ns)
    if (length(nodes) > 0L) {
      xml2::xml_remove(nodes)
      modified <- TRUE
    }
  }

  modified
}

# The id parts of the chartSeries groups stripped from the SVG.
chartseries_date_axis_ids <- c("bottom-axis-line-", "bottom-axis-ticks-")
chartseries_right_axis_ids <- c("right-axis-line-", "right-axis-ticks-")

#' Strip the right y-axis line and ticks from chartSeries candlestick SVG
#'
#' quantmod::chartSeries() draws a right-hand y-axis (`axis(4)`) with a
#' vertical axis line, tick marks, and numeric price labels (e.g.
#' 101..106). In the tree `gridGraphics::grid.echo()` rebuilds from it, the
#' line and the ticks land inside the plot region, well left of its right
#' border, reading like a stray "axis through the middle" of the chart,
#' while the labels stay where R draws them. This helper removes the
#' `right-axis-line-*` and `right-axis-ticks-*` groups; the price labels
#' are preserved so the chart still communicates the y-axis scale visually.
#'
#' The matched groups have IDs of the form
#' `graphics-plot-N-right-axis-line-...` and
#' `graphics-plot-N-right-axis-ticks-...`, matched by substring.
#'
#' Safety: no-op when `maidr_data` contains no candlestick layers
#' (ggplot candlestick / non-candlestick plots use different SVG IDs
#' and are unaffected), when xml2 is unavailable, when SVG parsing
#' fails, or when no matching groups are found.
#'
#' @param svg_content Character vector of SVG lines
#' @param maidr_data The maidr-data structure (read-only; used to
#'   detect candlestick layers)
#' @return Modified SVG content (character vector). If any guard
#'   fails, returns `svg_content` unchanged.
#' @keywords internal
strip_chartseries_right_axis <- function(svg_content, maidr_data) {
  cs_layers <- collect_candlestick_layers(maidr_data)
  if (length(cs_layers) == 0L) {
    return(svg_content)
  }
  if (!requireNamespace("xml2", quietly = TRUE)) {
    return(svg_content)
  }

  svg_text <- paste(svg_content, collapse = "\n")
  svg_doc <- tryCatch(
    xml2::read_xml(svg_text),
    error = function(e) NULL
  )
  if (is.null(svg_doc)) {
    return(svg_content)
  }

  if (!strip_chartseries_right_axis_doc(svg_doc)) {
    return(svg_content)
  }
  strsplit(as.character(svg_doc), "\n")[[1]]
}

#' Document-level implementation of [strip_chartseries_right_axis()]
#'
#' Mutates `svg_doc` in place.
#'
#' @param svg_doc Parsed SVG document (xml2)
#' @return TRUE if the document was modified
#' @keywords internal
strip_chartseries_right_axis_doc <- function(svg_doc) {
  ns <- c(svg = "http://www.w3.org/2000/svg")
  modified <- FALSE

  # Strip the misplaced right-axis line and ticks; keep the numeric price
  # labels so the y-scale remains visible to sighted users.
  xpath <- sprintf(
    "//svg:g[%s]",
    paste(sprintf("contains(@id, '%s')", chartseries_right_axis_ids), collapse = " or ")
  )
  nodes <- xml2::xml_find_all(svg_doc, xpath, ns)
  if (length(nodes) > 0L) {
    xml2::xml_remove(nodes)
    modified <- TRUE
  }

  modified
}

#' Add maidr-data to SVG using proper XML manipulation
#' @param svg_content Character vector of SVG lines
#' @param maidr_data The maidr-data structure
#' @return Modified SVG content
#' @keywords internal
add_maidr_data_to_svg <- function(svg_content, maidr_data) {
  if (!requireNamespace("xml2", quietly = TRUE)) {
    stop(
      "The 'xml2' package is required for SVG manipulation. ",
      "Please install it with: install.packages('xml2')"
    )
  }

  svg_text <- paste(svg_content, collapse = "\n")
  svg_doc <- xml2::read_xml(svg_text)

  set_maidr_data_attr(svg_doc, maidr_data)

  svg_content <- strsplit(as.character(svg_doc), "\n")[[1]]

  svg_content
}

#' Drop `selectors` entries that carry no selector
#'
#' A layer that resolved no highlight target must say so by OMITTING the key,
#' never by sending an empty list. The frontend hands `layer.selectors`
#' straight to `document.querySelectorAll()`, and an empty array stringifies
#' to `""`, which is a `SyntaxError` -- thrown inside the trace constructor,
#' so the whole figure fails to initialise: no announcement, no sonification,
#' no braille, no keyboard entry, on a chart that still looks fine. An absent
#' key is falsy and takes the frontend's own "no selectors" path instead.
#'
#' Applied here rather than in each processor because every payload passes
#' through this one point, and `list()` is the honest return value for a
#' processor whose grob lookup found nothing.
#'
#' @param node A maidr-data node (list, or a leaf)
#' @return The node with empty `selectors` entries removed
#' @keywords internal
drop_empty_selectors <- function(node) {
  if (!is.list(node)) {
    return(node)
  }
  # An empty BoxSelector object is still a real selector spec, so only a
  # zero-length `selectors` is dropped -- not one whose entries are empty.
  has_empty_selectors <- !is.null(names(node)) &&
    "selectors" %in% names(node) &&
    length(node$selectors) == 0
  if (has_empty_selectors) {
    node$selectors <- NULL
  }
  if (length(node) == 0) {
    return(node)
  }
  node[] <- lapply(node, drop_empty_selectors)
  node
}

#' Layer types whose frontend model reads `selectors` as ONE selector for
#' every mark
#'
#' In maidr.js 4.x the shape of `selectors` is a contract, not a
#' convenience. A plain string is handed to `document.querySelectorAll()`
#' and the matches are aligned to the layer's points in document order. An
#' ARRAY means something else for these types: one selector per data point
#' for `bar` and `hist` (`src/model/bar.ts`), a per-series grid for the
#' segmented bars and `mosaic` (`src/model/segmented.ts`), and nothing at all
#' for `point` and `pie`, whose models read `layer.selectors as string`
#' (`src/model/scatter.ts`, `src/model/pie.ts`) -- as do `volcano` and
#' `manhattan`, built by the scatter model (`src/model/volcano.ts`). `dot`
#' and `lollipop` are built by the `bar` model; `heat` reads a string or a
#' per-cell grid
#' (`src/model/heatmap.ts`). maidr.js 3.x read a one-element array as the
#' string it held, which is why every processor here that returns
#' `list(selector)` was fine until the bundle moved to 4.0 (#316).
#'
#' Types NOT listed keep whatever shape their processor built, because their
#' models want the array: one selector per series for `line`, `smooth`,
#' `step`, `area`, `roc` and `violin_kde`, one per level for `contour`, one
#' per box for `box` and `violin_box`, one per tick for a rug, and `error_bar`,
#' `gantt`, `word_cloud` and `candlestick` accept either.
#'
#' @keywords internal
SINGLE_SELECTOR_LAYER_TYPES <- c(
  "bar", "hist", "dot", "lollipop",
  "point", "volcano", "manhattan",
  "pie",
  "dodged_bar", "stacked_bar", "stacked_normalized_bar", "mosaic",
  "heat"
)

#' Collapse a layer's selector list into the one string its type is read as
#'
#' Every processor builds `selectors` with `list()` or `lapply()`, so even a
#' single CSS selector reaches `jsonlite::toJSON()` as a list of one, and
#' `auto_unbox = TRUE` cannot unbox a list: the payload says
#' `"selectors": ["#geom_rect\\.rect\\.2\\.1 rect"]`. maidr.js 4.x reads that
#' array as one selector per data point, resolves it to one element for
#' seven bars, and declines the whole layer -- navigation and speech keep
#' working while nothing on the chart ever changes colour (#316). Measured
#' in headless Chromium against the bundled 4.9.0: ggplot2 bar, point,
#' histogram, dodged, stacked and pie, and Base R `barplot()`, `hist()`,
#' `plot()` and `pie()`, all announced their values and drew no highlight;
#' rewriting only the JSON to a string restored every one of them.
#'
#' For a layer whose type is in [SINGLE_SELECTOR_LAYER_TYPES], a flat
#' character vector or list of strings becomes one string. Several entries
#' are joined with `", "`: a selector list, which `querySelectorAll()`
#' resolves in document order -- the same order the layer's points are in,
#' since a processor that names several containers (Base R `pie()` draws
#' one polygon grob per wedge) walks them in drawing order. Nested lists (a
#' per-cell grid), named objects (`BoxSelector`) and anything not made of
#' strings are left exactly as they are, and so is every other layer type.
#'
#' Applied where [drop_empty_selectors()] is, and for the same reason:
#' every payload passes through this one point, the processors are honest
#' about what they found, and the shape the frontend reads is decided once,
#' against the bundle actually shipped, where a future bundle bump has one
#' place to look.
#'
#' @param node A maidr-data node (list, or a leaf)
#' @return The node with single-selector layers carrying a string
#' @keywords internal
flatten_single_selectors <- function(node) {
  if (!is.list(node)) {
    return(node)
  }
  is_layer <- !is.null(names(node)) &&
    all(c("type", "selectors") %in% names(node)) &&
    is.character(node$type) && length(node$type) == 1L
  if (is_layer && node$type %in% SINGLE_SELECTOR_LAYER_TYPES) {
    node$selectors <- join_selector_list(node$selectors)
  }
  if (length(node) == 0) {
    return(node)
  }
  node[] <- lapply(node, flatten_single_selectors)
  node
}

#' One string from a flat list of selectors, or the input untouched
#'
#' @param selectors A layer's `selectors` entry
#' @return A single string when `selectors` is a flat, unnamed collection of
#'   non-empty strings; otherwise `selectors` as given
#' @keywords internal
join_selector_list <- function(selectors) {
  entries <- if (is.character(selectors)) {
    as.list(selectors)
  } else if (is.list(selectors) && is.null(names(selectors))) {
    selectors
  } else {
    list()
  }
  if (length(entries) == 0) {
    return(selectors)
  }
  is_selector <- function(entry) {
    is.character(entry) && length(entry) == 1L && !is.na(entry) && nzchar(entry)
  }
  if (!all(vapply(entries, is_selector, logical(1)))) {
    return(selectors)
  }
  paste(unlist(entries, use.names = FALSE), collapse = ", ")
}

#' Hand `jsonlite` each run of flat records as a data frame
#'
#' A layer's `data` is usually one small named list per point, and
#' `jsonlite::toJSON()` serializes a list element by element through S4
#' dispatch: 10,000 points took 2 s of a 5 s ggplot2 render, more than the
#' SVG export. A data frame with the same columns is serialized row-wise in
#' one vectorised pass and yields byte-identical JSON under the options
#' [set_maidr_data_attr()] uses (`auto_unbox`, `na = "null"`, `digits = NA`),
#' in about a hundredth of the time.
#'
#' Only a run that is certain to serialize identically is converted: an
#' unnamed list of named lists that all have the same field names in the
#' same order, each field one attribute-free logical, integer, double or
#' character value of the same type in every record. Anything else -- a
#' nested value, a ragged or mixed-type field, a factor or date, a
#' zero-length value (which serializes as `[]`, not `null`) -- is left as a
#' list and recursed into, so the output never changes, only its cost.
#'
#' @param node A maidr-data node (list, or a leaf)
#' @return The node with record runs replaced by data frames
#' @keywords internal
records_as_frames <- function(node) {
  if (!is.list(node) || is.data.frame(node) || length(node) == 0) {
    return(node)
  }
  # The check and the columns in C++; NA leaves an exotic run (a pairlist
  # record) to the R version below.
  frame <- record_run_frame_cpp(node)
  if (is.data.frame(frame)) {
    return(frame)
  }
  if (identical(frame, NA) && is_record_run(node)) {
    fields <- names(node[[1]])
    columns <- lapply(fields, function(field) {
      unlist(lapply(node, .subset2, field), use.names = FALSE)
    })
    names(columns) <- fields
    return(structure(
      columns,
      class = "data.frame",
      row.names = .set_row_names(length(node))
    ))
  }
  node[] <- lapply(node, records_as_frames)
  node
}

#' Whether a list is a run of flat, uniformly typed records
#'
#' The first record sets the field names and types every other record must
#' match exactly.
#'
#' @param node A non-empty list
#' @return `TRUE` when [records_as_frames()] may convert `node`
#' @keywords internal
is_record_run <- function(node) {
  first <- node[[1]]
  if (!is.null(names(node)) || !is.list(first)) {
    return(FALSE)
  }
  fields <- names(first)
  types <- vapply(first, typeof, character(1), USE.NAMES = FALSE)
  if (!is_record_schema(fields, types)) {
    return(FALSE)
  }
  all(vapply(node, is_flat_record, logical(1), fields = fields, types = types))
}

#' Whether the first record's fields can become data frame columns
#'
#' Each field becomes one column, so the names must be unique and non-empty
#' and every type one that a column can hold a scalar of.
#'
#' @param fields The first record's names
#' @param types The first record's field types
#' @return `TRUE` for unique, non-empty names over scalar-capable types
#' @keywords internal
is_record_schema <- function(fields, types) {
  length(fields) > 0 &&
    !anyNA(fields) &&
    all(nzchar(fields)) &&
    !anyDuplicated(fields) &&
    all(types %in% c("logical", "integer", "double", "character"))
}

#' Whether one record matches the run's fields and types exactly
#'
#' @param record A candidate record
#' @param fields The run's field names, in order
#' @param types The run's field types, in order
#' @return `TRUE` when every field is one attribute-free value of its type
#' @keywords internal
is_flat_record <- function(record, fields, types) {
  is.list(record) &&
    identical(attributes(record), list(names = fields)) &&
    all(lengths(record, use.names = FALSE) == 1L) &&
    identical(vapply(record, typeof, character(1), USE.NAMES = FALSE), types) &&
    all(vapply(record, function(value) is.null(attributes(value)), logical(1)))
}

#' Serialize maidr_data and set it as the SVG root's maidr-data attribute
#'
#' Mutates `svg_doc` in place.
#'
#' @param svg_doc Parsed SVG document (xml2)
#' @param maidr_data The maidr-data structure
#' @return NULL (invisible)
#' @keywords internal
set_maidr_data_attr <- function(svg_doc, maidr_data) {
  xml2::xml_attr(svg_doc, "maidr-data") <- maidr_data_json(maidr_data)

  invisible(NULL)
}

#' A layer `title` as maidr.js reads it: one string, or none
#'
#' maidr.js reads a layer's `title` as text. A layer processor that names no
#' title leaves `NULL` in the slot the orchestrator gives it, and
#' `jsonlite::toJSON()` writes `NULL` as an empty object, `{}`. maidr.js took
#' that object for a title and failed on it: `d` opened no description, and
#' `L` then `T` said nothing and left the reader in label mode, where every
#' other key was refused. A ggplot2 box plot, heat map, scatter plot,
#' smooth, violin, volcano and gantt chart all carried one.
#'
#' A value that is not a string, a factor level for instance, is written as
#' the string it prints as, and lines given as several strings are joined
#' with a space. Anything else is dropped, and a layer without a title is
#' read under the figure's.
#'
#' @param title A layer's `title`, as a processor returned it
#' @return One string, or `NULL`
#' @keywords internal
layer_title_text <- function(title) {
  if (!is.atomic(title) || length(title) == 0L) {
    return(NULL)
  }
  text <- as.character(title)
  text <- text[!is.na(text)]
  if (length(text) == 0L) {
    return(NULL)
  }
  paste(text, collapse = " ")
}

#' The title every panel of a figure carries
#'
#' A figure of several panels that draws no title over them, with
#' `title(outer = TRUE)` or `plot_annotation()`, is still titled when every
#' one of its panels carries the same title: a `par(mfrow)` grid of four
#' plots each given `main = "Weekly sales"` is a page of weekly sales. A
#' panel's title is the first title among its layers: a Base R plot drawn
#' over an untitled one with `par(new = TRUE)` titles the panel, and the
#' lines or points drawn on a plot have no title of their own. It is
#' compared without the spaces around it, which are not seen: R keeps
#' them, so `"Sales"` and `"Sales "` are one title on the page. A cell with
#' no layers, where nothing was drawn, is passed over, and a panel with no
#' titled layer leaves the figure untitled.
#'
#' @param subplots The figure's subplots, its grid flattened to a list
#' @return The title, or NULL when the panels' titles differ or one has none
#' @keywords internal
shared_subplot_title <- function(subplots) {
  titles <- character(0)
  for (cell in subplots) {
    if (!is.list(cell) || length(cell$layers) == 0L) {
      next
    }
    title <- ""
    for (layer in cell$layers) {
      title <- trimws(layer_title_text(layer$title) %||% "")
      if (nzchar(title)) {
        break
      }
    }
    if (!nzchar(title)) {
      return(NULL)
    }
    titles <- c(titles, title)
  }
  if (length(titles) > 0L && all(titles == titles[1L])) titles[1L]
}

#' Every layer's `title` one string or absent
#'
#' See [layer_title_text()].
#'
#' @param maidr_data The maidr-data structure
#' @return The structure, its layer titles one string each or absent
#' @keywords internal
layer_titles_as_text <- function(maidr_data) {
  if (!is.list(maidr_data) || !is.list(maidr_data$subplots)) {
    return(maidr_data)
  }
  cell_titles <- function(cell) {
    if (!is.list(cell) || !is.list(cell$layers)) {
      return(cell)
    }
    for (k in seq_along(cell$layers)) {
      layer <- cell$layers[[k]]
      if (is.list(layer) && "title" %in% names(layer)) {
        # Assigning NULL removes the field.
        layer[["title"]] <- layer_title_text(layer[["title"]])
        cell$layers[[k]] <- layer
      }
    }
    cell
  }
  # `subplots` is a grid, rows of cells; a payload built by hand may give
  # the cells directly.
  for (row_index in seq_along(maidr_data$subplots)) {
    row <- maidr_data$subplots[[row_index]]
    if (!is.list(row)) {
      next
    }
    if ("layers" %in% names(row)) {
      maidr_data$subplots[[row_index]] <- cell_titles(row)
    } else {
      for (col_index in seq_along(row)) {
        if (is.list(row[[col_index]])) {
          row[[col_index]] <- cell_titles(row[[col_index]])
        }
      }
      maidr_data$subplots[[row_index]] <- row
    }
  }
  maidr_data
}

#' The `maidr-data` attribute's JSON
#'
#' Selectors that resolved nothing are dropped and single ones flattened
#' first, and layer titles are made text; see [set_maidr_data_attr()] and
#' [layer_titles_as_text()].
#'
#' @param maidr_data The maidr-data structure
#' @return The JSON, a `json` string
#' @keywords internal
maidr_data_json <- function(maidr_data) {
  # Both passes visit every node of the payload, every data point
  # included, so they run in C++; a classed list is handed back to the R
  # versions, whose `$<-` and `[<-` could dispatch on it.
  maidr_data <- drop_empty_selectors_cpp(maidr_data, drop_empty_selectors)
  maidr_data <- flatten_single_selectors_cpp(
    maidr_data, SINGLE_SELECTOR_LAYER_TYPES, flatten_single_selectors, join_selector_list
  )
  maidr_data <- layer_titles_as_text(maidr_data)

  # `na = "null"` ensures NA y-values (e.g. the leading rows of an SMA
  # moving-average line) serialize to JSON `null` rather than the string
  # `"NA"`, which `Number(point.y)` in the maidr JS frontend would coerce
  # to NaN and treat as a parse error.
  # `digits = NA` keeps full numeric precision: jsonlite's default of 4
  # decimal digits silently rounds data values (0.123456 -> 0.1235) in
  # the announced output.
  jsonlite::toJSON(
    records_as_frames(maidr_data),
    auto_unbox = TRUE,
    na = "null",
    digits = NA
  )
}

#' Create HTML document with dependencies
#' @param svg_content Character vector of SVG content
#' @param use_cdn Logical. If `TRUE`, use CDN. If `FALSE`, use bundled files.
#'   If `NULL` (default), auto-detect based on internet availability.
#' @return An htmltools HTML document object
#' @keywords internal
create_html_document <- function(svg_content, use_cdn = NULL) {
  # Note: do NOT wrap in htmltools::tags$html(head, body) here.
  # htmltools::save_html() already wraps the content in a full
  # <!DOCTYPE html><html><head>...</head><body>...</body></html>
  # scaffold; an additional tags$html() produces a malformed document
  # with a nested duplicate <html> element. That breaks SVG container
  # sizing on some asset-loading paths (e.g. CDN), causing the chart
  # to render squished into the upper-left of the viewport.
  #
  # The wrapping <div class="maidr-page"> together with the
  # `maidr_responsive_dependency()` injection below provides a viewport
  # meta tag and CSS that center the SVG and let it scale fluidly with
  # the browser window. Without this, the exported SVG's fixed-px width/height
  # on the <svg> leaves the chart pinned at its intrinsic 720x360
  # rendering size, producing the "tiny chart in the upper-left of a
  # huge empty page" appearance reported for base R candlestick output.
  html_doc <- htmltools::tags$div(
    class = "maidr-page",
    htmltools::HTML(paste(svg_content, collapse = "\n"))
  )

  # A downloaded DotPad SDK rides along in `lib/` with the bundle when the
  # document is going offline, ahead of the bundle like the URL globals are;
  # NULL, and dropped, for everyone else. Only here and not in the widget:
  # a self-contained knitr document keeps no `lib/` for the copy to live in.
  html_doc <- htmltools::attachDependencies(
    html_doc,
    c(
      list(maidr_responsive_dependency()),
      Filter(Negate(is.null), list(maidr_dotpad_local_dependency(use_cdn))),
      maidr_html_dependencies(use_cdn = use_cdn)
    )
  )

  html_doc
}

#' Responsive page CSS dependency for MAIDR HTML output
#'
#' Returns an htmltools::htmlDependency() whose `head` payload injects a
#' viewport meta tag, a minimal CSS reset, and rules that make the embedded
#' SVG fill (or proportionally fit) the browser viewport. This is purely a
#' presentational layer; the SVG content, selectors, viewBox, and embedded
#' `maidr-data` attribute are untouched and the maidr JS frontend behaves
#' identically. We use a dependency (rather than an inline `<style>` tag in
#' the body) so the meta and style land in the document `<head>` produced by
#' `htmltools::save_html()`.
#'
#' @return A single htmltools::htmlDependency() object
#' @keywords internal
maidr_responsive_dependency <- function() {
  head_html <- paste(
    '<meta name="viewport" content="width=device-width, initial-scale=1.0">',
    '<style>',
    '  html, body { margin: 0; padding: 0; width: 100%; height: 100%; }',
    '  body { background-color: white; }',
    '  .maidr-page {',
    # align-items: flex-start so chart anchors to the top of the viewport
    # instead of being vertically centered (which leaves a large blank band
    # above the chart, and looks like a rendering bug).
    '    display: flex; align-items: flex-start; justify-content: center;',
    '    min-height: 100vh; width: 100%; padding: 16px;',
    '    box-sizing: border-box;',
    '  }',
    '  .maidr-page svg {',
    '    max-width: 100%; max-height: calc(100vh - 32px);',
    '    width: auto; height: auto;',
    # IMPORTANT: do NOT set `overflow: visible` here. gridSVG's export of
    # quantmod::chartSeries emitted volume <rect> elements with negative-y
    # coordinates (e.g. y="-43.3", height up to ~165) that depend on the
    # SVG root's default `overflow: hidden` to clip the un-rendered
    # portion. `overflow: visible` un-clips those rectangles and causes
    # the volume bars to spill far below the chart panel. Label fitting
    # for chartSeries date-range header and bottom date labels is handled
    # instead by enlarging the device canvas (see MAIDR_CANDLESTICK_SIZE in
    # chart_size.R).
    '  }',
    '</style>',
    sep = "\n"
  )
  htmltools::htmlDependency(
    name = "maidr-responsive",
    version = "1.0.0",
    src = c(href = ""),
    all_files = FALSE,
    head = head_html
  )
}

#' Save HTML document to file
#' @param html_doc An htmltools HTML document object
#' @param file Output file path
#' @keywords internal
save_html_document <- function(html_doc, file) {
  htmltools::save_html(html_doc, file = file)
}

#' Display HTML document directly
#' @param html_doc An htmltools HTML document object
#' @keywords internal
display_html <- function(html_doc) {
  if (is_webr()) {
    display_html_webr(html_doc)
  } else if (Sys.getenv("RSTUDIO") == "1") {
    htmltools::html_print(html_doc)
  } else {
    temp_file <- tempfile(fileext = ".html")
    htmltools::save_html(html_doc, file = temp_file)
    utils::browseURL(temp_file)
  }
}

#' Display HTML file in browser
#' @param file HTML file path
#' @keywords internal
display_html_file <- function(file) {
  if (is_webr()) {
    maidr_webr_display(maidr_inline_local_assets(file))
  } else if (Sys.getenv("RSTUDIO") == "1") {
    htmltools::html_print(htmltools::includeHTML(file))
  } else {
    utils::browseURL(file)
  }
}

#' Create self-contained HTML for iframe embedding
#'
#' Generates a complete standalone HTML document with MAIDR.js that can be
#' embedded in an iframe for isolation. Each iframe gets its own JavaScript
#' context, avoiding MAIDR.js singleton pattern issues with multiple plots.
#'
#' @param svg_content Character vector of SVG content with maidr-data attribute
#' @param use_cdn Logical. If `TRUE`, use CDN. If `FALSE`, use bundled files.
#'   If `NULL` (default), auto-detect based on internet availability.
#' @param page_fallback Logical. When the CDN is used, fall back to the copy of
#'   the bundle the embedding page carries if the CDN load fails. Set by the
#'   knitr paths, which add that copy to the document with
#'   [maidr_page_bundle_dependency()], and by [maidr_widget()], which declares
#'   the same dependency on the widget.
#' @return Character string of complete HTML document
#' @keywords internal
create_standalone_html <- function(svg_content, use_cdn = NULL, page_fallback = FALSE) {
  # Spliced in as raw markup, and the document this builds is now same-origin
  # with the page: `create_maidr_iframe()` carries it in `srcdoc`, so script
  # reaching the frame reaches the host too, where the `data:` URL that
  # preceded it was walled off by its opaque origin. Nothing is escaped here
  # and nothing should need to be --- the labels arrive already escaped by the
  # XML serialisation that produced the SVG --- but that is now an invariant
  # with the page behind it, not just the frame.
  svg_html <- paste(svg_content, collapse = "\n")

  # Auto-detect with a time-boxed cached probe. CDN (the latest published
  # maidr.js, see `maidr_cdn_url()`) keeps documents small: inlining the
  # multi-megabyte bundle into every iframe balloons multi-plot RMarkdown
  # documents by tens of megabytes. The cache avoids the previous per-plot
  # has_internet() probe, which could block for seconds per plot on offline
  # machines, while its TTL keeps a stale answer from outliving the
  # connectivity it described.
  if (is.null(use_cdn)) {
    use_cdn <- maidr_internet_available()
  }

  # Where maidr.js should import the DotPad SDK from, when the session says.
  # It reads the globals as it loads, so they go in the head, ahead of the
  # bundle in either branch; "" when nothing is configured.
  dotpad_tag <- maidr_dotpad_config_script()

  # Where maidr.js should fetch a language other than English from. The
  # inlined bundle below has no URL to look beside, so it is told; a CDN copy
  # has its packs beside it and is told nothing unless the session says.
  locale_tag <- maidr_locale_config_script(maidr_locale_base_url(use_cdn))

  if (use_cdn) {
    # CDN links - smaller HTML, relies on internet at view time. No
    # stylesheet: maidr.js styles its interface at runtime and fetches
    # maidr-math.css (KaTeX) from the directory this script tag names,
    # so a <link> would be a request that changes nothing. No `integrity`
    # attribute either: the version is the latest published one, whose
    # hash cannot be known here (see `maidr_cdn_url()`). An unset `use_cdn`
    # on an offline machine never gets here: the probe above sends it to
    # the inlined bundle below, and no version lookup is made.
    css_tag <- ""
    cdn_js_url <- paste0(maidr_cdn_url(), "/maidr.js")
    js_tag <- if (page_fallback) {
      maidr_cdn_loader_script(cdn_js_url)
    } else {
      sprintf('<script src="%s"></script>', cdn_js_url)
    }
  } else {
    # Inline local content - works offline, larger HTML. The script is
    # inline here, so it has no URL to resolve KaTeX against and the
    # stylesheet is inlined alongside it.
    assets <- maidr_inline_asset_tags()
    css_tag <- assets$css_tag
    js_tag <- assets$js_tag
  }

  # Create a complete standalone HTML document
  # CSS prevents layout shifts from focus outlines and MAIDR UI elements
  # Includes postMessage-based height reporting for dynamic iframe sizing
  html <- sprintf('<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>MAIDR Plot</title>
  %s
  %s
  %s
  <style>
    html, body {
      margin: 0;
      padding: 0;
      width: 100%%;
      overflow: visible;
      box-sizing: border-box;
    }
    body {
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: flex-start;
      padding-bottom: 10px;
    }
    svg {
      max-width: 100%%;
      height: auto;
      display: block;
    }
    /* Prevent focus outlines from causing layout shifts */
    *:focus {
      outline-offset: -2px !important;
    }
    svg:focus, svg:focus-visible {
      outline: 2px solid #0066cc !important;
      outline-offset: -2px !important;
    }
    /* Ensure MAIDR containers do not shift layout */
    figure, article {
      margin: 0 !important;
      padding: 0 !important;
      box-sizing: border-box;
    }
  </style>
</head>
<body>
  %s
  %s
  <script>
    // Dynamic height reporting via postMessage for iframe auto-sizing
    (function() {
      var lastHeight = 0;

      function reportHeight() {
        // Calculate total content height including any MAIDR-added elements
        var height = document.body.scrollHeight;
        // Add small buffer for padding
        height = Math.max(height, 100) + 20;

        // Only send if height changed significantly (avoid message spam)
        if (Math.abs(height - lastHeight) > 5) {
          lastHeight = height;
          try {
            window.parent.postMessage({
              type: "maidr-iframe-height",
              height: height
            }, "*");
          } catch(e) {
            // Ignore cross-origin errors
          }
        }
      }

      // Report initial height after page loads
      if (document.readyState === "complete") {
        setTimeout(reportHeight, 100);
      } else {
        window.addEventListener("load", function() {
          setTimeout(reportHeight, 100);
        });
      }

      // Watch for DOM changes (MAIDR.js adds instruction div dynamically)
      var observer = new MutationObserver(function(mutations) {
        // Debounce: wait a bit for all changes to complete
        setTimeout(reportHeight, 50);
      });

      observer.observe(document.body, {
        childList: true,
        subtree: true,
        attributes: true,
        characterData: true
      });

      // Also report on window resize
      window.addEventListener("resize", reportHeight);

      // Report periodically for first few seconds to catch late MAIDR init
      var checks = 0;
      var interval = setInterval(function() {
        reportHeight();
        checks++;
        if (checks > 20) clearInterval(interval);
      }, 250);
    })();
  </script>
</body>
</html>', dotpad_tag, locale_tag, css_tag, svg_html, js_tag)

  html
}

#' Escape a document so it can travel in an HTML attribute
#'
#' The result is pure ASCII: quotes, angle brackets and ampersands become
#' entities, and every character outside ASCII becomes a numeric character
#' reference (`&#xD55C;`). The browser decodes those while it parses the
#' attribute, so the frame's document holds the original characters, and
#' nothing between here and the page has a byte left to garble.
#'
#' That last part is the point. The escaped document goes on through knitr's
#' output, an htmlwidget's JSON and pandoc, and under a C locale -- a
#' container, a CI runner, plenty of servers -- more than one of those treats
#' an unmarked string as native-encoded and rewrites each non-ASCII byte as
#' the text `<e2>`, `<80>`, `<a6>`. Leaving the bytes unmarked, which is what
#' this did before, kept them intact only as far as this function: the ellipsis
#' in the inlined maidr.js arrived in the page as `<e2><80><a6>`, the script
#' no longer parsed, and a chart rendered offline was a plain picture. ASCII
#' has no encoding to get wrong.
#'
#' Byte-wise, and deliberately not [htmltools::htmlEscape()], which works in
#' characters and so garbles the same way under a C locale. `useBytes = TRUE`
#' keeps the substitutions off the encoding: every byte they replace is ASCII
#' and every byte of a multi-byte UTF-8 sequence is not, so none can land
#' inside one. Ampersands go first, or the ones the later replacements
#' introduce would be escaped a second time; the character references come
#' last for the same reason.
#'
#' A string marked latin1 is converted to UTF-8 first; an unmarked one is
#' taken to be UTF-8, which is what the SVG serialisation and the bundle
#' produce, because `enc2utf8()` on it would assume the native encoding and
#' garble it under a C locale. Unmarked bytes that are not valid UTF-8 are
#' left as they are, since there is no telling what they spell.
#'
#' Quotes and angle brackets are enough for a double-quoted attribute: an
#' apostrophe cannot end one, and a newline inside one is legal and preserved,
#' so both are left alone.
#'
#' @param html Character string holding a complete HTML document
#' @return The same document, escaped for use as an attribute value
#' @keywords internal
escape_for_attribute <- function(html) {
  escaped <- if (Encoding(html) %in% c("latin1", "UTF-8")) enc2utf8(html) else html
  escaped <- gsub("&", "&amp;", escaped, fixed = TRUE, useBytes = TRUE)
  escaped <- gsub("<", "&lt;", escaped, fixed = TRUE, useBytes = TRUE)
  escaped <- gsub(">", "&gt;", escaped, fixed = TRUE, useBytes = TRUE)
  escaped <- gsub('"', "&quot;", escaped, fixed = TRUE, useBytes = TRUE)
  escaped <- non_ascii_to_references(escaped)
  Encoding(escaped) <- "unknown"
  escaped
}

#' Replace every non-ASCII character with a numeric character reference
#'
#' Found and replaced as bytes. The same work done in characters, with a
#' UTF-8 `perl` regex, takes seconds on a document carrying the 1.8 MB
#' bundle, where this takes milliseconds: in bytes, a run of non-ASCII is a
#' run of bytes from 0x80 up, and nothing has to count characters to find it.
#'
#' @param x A single string whose bytes are UTF-8, marked or not
#' @return `x` in ASCII, or unchanged when it is already ASCII or its bytes
#'   are not valid UTF-8
#' @keywords internal
non_ascii_to_references <- function(x) {
  Encoding(x) <- "bytes"
  runs <- gregexpr("[\\x80-\\xff]+", x, perl = TRUE, useBytes = TRUE)
  if (runs[[1]][1] == -1L || !validUTF8(x)) {
    return(x)
  }

  regmatches(x, runs) <- list(vapply(
    regmatches(x, runs)[[1]],
    function(run) {
      Encoding(run) <- "UTF-8"
      paste0(sprintf("&#x%X;", utf8ToInt(run)), collapse = "")
    },
    character(1),
    USE.NAMES = FALSE
  ))
  x
}

# The features a chart's frame delegates, each with the origins it goes to.
#
# A feature named in `allow` with no allowlist goes to `'src'` alone, the
# origin the frame was loaded from. On a page opened from disk (`file:`), such
# as a knitted report, that origin is opaque and `'src'` matches nothing, so
# naming a feature took it away: Web Bluetooth, Web Serial and WebHID were all
# denied, and maidr.js greyed out both of its connect buttons (#373). A
# feature the attribute does not name would fall back to its default, `self`.
# Naming `'self'` as well as `'src'` gives the frame the features wherever its
# page has them, from disk or served; a page served over HTTP is unchanged,
# and a page on another origin still delegates only what it was given.
MAIDR_FRAME_ALLOW <- "bluetooth 'self' 'src'; serial 'self' 'src'; hid 'self' 'src'"

#' Create iframe HTML tag for isolated MAIDR plot
#'
#' Creates an iframe element whose `srcdoc` carries the complete MAIDR plot.
#' This isolates each plot in its own document/JavaScript context while leaving
#' it same-origin with the page, which is what Web Bluetooth and Web Serial ---
#' and so the tactile display --- require.
#'
#' @param svg_content Character vector of SVG content with maidr-data attribute
#' @param width Width of the iframe (default: "100%")
#' @param height Height of the iframe (default: "450px")
#' @param plot_id Unique identifier for the plot
#' @param use_cdn Logical. If `TRUE`, use CDN. If `FALSE`, use bundled files.
#'   If `NULL` (default), auto-detect based on internet availability.
#' @param page_fallback Logical. Passed to [create_standalone_html()].
#' @return Character string of iframe HTML
#' @keywords internal
create_maidr_iframe <- function(svg_content, width = "100%", height = "450px",
                                plot_id = NULL, use_cdn = NULL,
                                page_fallback = FALSE) {
  if (is.null(plot_id)) {
    plot_id <- generate_unique_id()
  }

  standalone_html <- create_standalone_html(
    svg_content,
    use_cdn = use_cdn,
    page_fallback = page_fallback
  )

  # `srcdoc`, not a `data:` URL, and the difference is the tactile display.
  # A `data:` document has an opaque origin, and Web Bluetooth and Web Serial
  # are unavailable to one whatever the `allow` attribute says: measured in
  # Chromium, a `data:` frame carrying `allow="serial"` reports the feature
  # allowed by Permissions Policy and still has no `navigator.serial` on it, so
  # a Dot Pad could not be connected from an R chart at all. A `srcdoc`
  # document inherits this page's origin and has both.
  #
  # `allow` covers the case inheritance does not: a chart inside a frame that
  # is itself cross-origin, which is what an RMarkdown document embedded in
  # another site is. This delegates a capability rather than creating one --- a
  # frame cannot receive a feature the embedding page lacks, and the browser
  # still asks the reader to pick the device. Each feature names its origins,
  # `'self'` and `'src'`, for a page opened from disk (`MAIDR_FRAME_ALLOW`).
  #
  # Same-origin cuts both ways and it is worth saying so: script inside the
  # frame can now reach this document, where a `data:` frame could not. What
  # goes in is the plot this R session drew, so the trust boundary is the one
  # that was already there --- but a label carrying markup now reaches further
  # than it did, and `create_standalone_html` is where that has to keep being
  # handled.
  #
  # Escaped as an attribute rather than base64-encoded, and escaped byte-wise:
  # see `escape_for_attribute`, which exists because the obvious call garbles
  # every non-ASCII label on a system whose locale is not UTF-8.
  srcdoc <- escape_for_attribute(standalone_html)

  iframe_html <- sprintf(
    '<iframe id="maidr-iframe-%s" srcdoc="%s" allow="%s" style="width: %s; height: %s; border: none; display: block; margin: 0 auto; outline: none;" role="img" tabindex="0"></iframe>',
    plot_id,
    srcdoc,
    MAIDR_FRAME_ALLOW,
    width,
    height
  )

  # The embedded document reports its content height, and asks for focus back
  # when the reader shift-tabs off the chart, via postMessage; attach the
  # parent-side listener so both work outside the htmlwidgets binding (e.g.
  # iframes emitted directly into RMarkdown).
  paste0(iframe_html, maidr_iframe_host_script())
}

#' Parent-side listener for the messages a MAIDR iframe posts
#'
#' Handles two messages, both keyed to the frame that sent them by matching
#' `contentWindow` against the message's source:
#'
#' * `maidr-iframe-height` resizes the frame to its content.
#' * `maidr:frame-focus-escape` moves focus out of the frame and into this
#'   document, when the reader shift-tabs off the chart and the browser has
#'   nowhere in this page to send them. Keyboard events do not cross a frame
#'   boundary, so while the reader is inside the chart the page around it hears
#'   nothing; if Shift+Tab then leaves the document altogether for the
#'   browser's own UI, the page cannot be driven from the keyboard at all. On a
#'   reveal.js slide that is exactly what happens --- the deck renders no
#'   controls of its own, so a chart is the first thing on the page --- and no
#'   key reaches the deck. The frame asks for the handoff rather than
#'   performing it, which keeps working whether or not it can reach this
#'   document: it could not when the chart was embedded through a `data:` URL,
#'   and a message costs nothing now that `srcdoc` means it could.
#'
#' Focus goes to the tab stop before the frame where this page has a reachable
#' one, which is what the browser would have done. Where it has none, focus
#' lands on the element holding the frame --- a reveal.js slide is a
#' `<section>`, so on a slide deck that is the slide itself.
#'
#' Reachability is checked rather than assumed: reveal.js leaves the slides on
#' either side of the current one rendered, so a chart on the previous slide is
#' a tab stop in document order even though it is marked hidden.
#'
#' So is the handoff itself. Asking an element to take focus is not the same as
#' it taking focus --- `focus()` on an element with no rendered box is a silent
#' no-op, and Shiny wraps every output in a `display: contents` div --- so the
#' outcome is read back and the ancestors are walked until one actually holds
#' it. An element is asked as it stands before being given `tabindex="-1"`, so
#' a tab stop this page already owns is never taken out of the tab order, and a
#' `tabindex` added to one that still refuses is removed again.
#'
#' Registered at most once per document (guarded by a window flag), no
#' matter how many iframes embed it.
#'
#' @return Character string with a script tag
#' @keywords internal
maidr_iframe_host_script <- function() {
  paste0("<script>", maidr_iframe_host_script_code(), "</script>")
}

#' The listener [maidr_iframe_host_script()] registers, as JavaScript
#'
#' The same code without its `<script>` element, for a page that runs it
#' itself, as the webR path does with `new Function()`.
#'
#' @return Character string of JavaScript
#' @keywords internal
maidr_iframe_host_script_code <- function() {
  # `inst/htmlwidgets/maidr.js` carries its own copy of both listeners, because
  # the widget binding sets the iframe HTML through `innerHTML` and a script
  # element assigned that way never runs. Change one and change the other:
  # nothing checks that the two agree.
  paste0(
    "(function() {",
    "if (window.__maidrIframeHost) return;",
    "window.__maidrIframeHost = true;",
    "var FRAMES = \"iframe[id^='maidr-iframe-'], iframe[id^='maidr-fallback-']\";",
    "var TABBABLE = \"a[href], area[href], button:not([disabled]), \" +",
    "\"input:not([disabled]), select:not([disabled]), textarea:not([disabled]), \" +",
    "\"iframe, audio[controls], video[controls], \" +",
    "'[contenteditable]:not([contenteditable=\\\"false\\\"]), ' +",
    "'[tabindex]:not([tabindex^=\\\"-\\\"])';",
    "var CONTAINER = 'section, article, [role=\\\"region\\\"]';",
    "function frameOf(source) {",
    "var frames = document.querySelectorAll(FRAMES);",
    "for (var i = 0; i < frames.length; i++) {",
    "if (frames[i].contentWindow === source) return frames[i];",
    "}",
    "return null;",
    "}",
    "function reachable(el) {",
    "if (el.closest('[hidden], [aria-hidden=\\\"true\\\"], [inert]')) return false;",
    "var s = window.getComputedStyle(el);",
    "return s.display !== \"none\" && s.visibility !== \"hidden\";",
    "}",
    # Asking an element to take focus is not enough. `focus()` on an element
    # with no rendered box -- a `display: contents` wrapper, which is what
    # Shiny puts around every output -- is a silent no-op, so the outcome has
    # to be read back. A tabindex this added is removed again when the element
    # refuses, rather than leaving it claiming it can hold focus.
    "function takeFocus(el) {",
    # As it stands first. A tab stop this page already owns is focusable as it
    # is, and giving it `tabindex="-1"` would take it out of the tab order.
    "el.focus();",
    "if (document.activeElement === el) return true;",
    "if (el.hasAttribute(\"tabindex\")) return false;",
    "el.setAttribute(\"tabindex\", \"-1\");",
    "el.focus();",
    "if (document.activeElement === el) return true;",
    "el.removeAttribute(\"tabindex\");",
    "return false;",
    "}",
    "function stopBefore(frame) {",
    "var stops = document.querySelectorAll(TABBABLE);",
    "var found = null;",
    "for (var i = 0; i < stops.length; i++) {",
    "if (stops[i] === frame) break;",
    "if (reachable(stops[i])) found = stops[i];",
    "}",
    "return found;",
    "}",
    "window.addEventListener(\"message\", function(e) {",
    "if (!e.data) return;",
    "var frame = frameOf(e.source);",
    "if (!frame) return;",
    "if (e.data.type === \"maidr-iframe-height\") {",
    # Anything on the page can post a message, so a height is only used once
    # it is one. The widget binding has always checked this; the two agree now.
    "if (typeof e.data.height !== \"number\" || e.data.height < 50) return;",
    "frame.style.height = e.data.height + \"px\";",
    "} else if (e.data.type === \"maidr:frame-focus-escape\") {",
    "var target = stopBefore(frame);",
    "if (target && takeFocus(target)) return;",
    "var section = frame.closest(CONTAINER);",
    "if (section && takeFocus(section)) return;",
    "for (var el = frame.parentElement; el; el = el.parentElement) {",
    "if (el !== section && takeFocus(el)) return;",
    "}",
    "}",
    "});",
    "})();"
  )
}

#' Create iframe HTML tag for fallback static image
#'
#' Creates an iframe element whose `srcdoc` carries a static image.
#' Used when plots contain unsupported layers and fall back to PNG rendering.
#' Unlike create_maidr_iframe, this does not include MAIDR.js dependencies.
#'
#' @param html_content Character string of HTML content (with img tag)
#' @param width Width of the iframe (default: "100%")
#' @param height Height of the iframe (default: "450px")
#' @param plot_id Unique identifier for the plot
#' @return Character string of iframe HTML
#' @keywords internal
create_fallback_iframe <- function(html_content, width = "100%", height = "450px", plot_id = NULL) {
  if (is.null(plot_id)) {
    plot_id <- generate_unique_id()
  }

  # Create a simple standalone HTML document for the fallback image
  standalone_html <- sprintf(
    '<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Plot (Fallback)</title>
  <style>
    html, body {
      margin: 0;
      padding: 0;
      width: 100%%;
      height: 100%%;
      display: flex;
      align-items: center;
      justify-content: center;
      background-color: white;
      box-sizing: border-box;
    }
    img {
      max-width: 100%%;
      max-height: 100%%;
      height: auto;
      display: block;
    }
  </style>
</head>
<body>
  %s
</body>
</html>',
    html_content
  )

  # `srcdoc` for the same reason as the interactive frame, and for consistency:
  # this one carries a static image and asks for no device, but keeping the two
  # frames the same shape means one embedding to reason about rather than two.
  srcdoc <- escape_for_attribute(standalone_html)

  iframe_html <- sprintf(
    '<iframe id="maidr-fallback-%s" srcdoc="%s" style="width: %s; height: %s; border: none; display: block; margin: 0 auto;" role="img" tabindex="0"></iframe>',
    plot_id,
    srcdoc,
    width,
    height
  )

  iframe_html
}
