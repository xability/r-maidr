# Read the points named by generate_selectors(), including a points() overlay.
# plot.formula() evaluates styles in data and subsets them alongside x and y,
# so the recorded arguments alone may still be expressions or unsubset vectors.
base_scatter_styles <- function(layer_info, gt, selectors, n) {
  call <- layer_info$plot_call
  drawn <- NULL
  if (inherits(gt, "gTree") && length(selectors) == 1L) {
    id <- sub("^g#(.*)\\\\[.]1 > use$", "\\1", selectors[[1]])
    grob <- grid::getGrob(gt, id)
    if (inherits(grob, "points") && length(grob$x) == n && length(grob$y) == n) {
      drawn <- grob
    }
  }

  # Recycle before dropping missing coordinates. Their positions still count
  # both for the drawing's styles and for the SVG mark numbers.
  style <- function(value, name) {
    if (is.null(value)) {
      value <- call$args[[name]]
    }
    if (is.atomic(value) && !is.expression(value) && length(value)) {
      rep_len(value, n)
    }
  }

  pch <- style(drawn$pch, "pch")
  bg <- NULL
  if (is.numeric(pch) && any(pch %in% 21:25)) {
    bg <- style(drawn$gp$fill, "bg")
    if (!is.null(bg)) {
      bg[!pch %in% 21:25] <- NA
    }
  }

  # gridGraphics multiplies the native cex by par("cex"). replay_page()
  # sets that multiplier once for the plot and all its points() calls.
  # A call drawn on a separate plot (overlay) has its own recorded scale.
  cex <- drawn$gp$cex
  if (!is.null(cex)) {
    scale <- if (!isTRUE(call$overlay)) layer_info[["group"]]$high_call$pars[["cex"]]
    cex <- cex / (scale %||% call$pars[["cex"]] %||% 1)
  }
  list(
    col = style(drawn$gp$col, "col"),
    bg = bg,
    pch = pch,
    cex = style(cex, "cex")
  )
}
