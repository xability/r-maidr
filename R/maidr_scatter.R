#' Give a Base R or lattice scatter plot a measurement or a category
#'
#' Supply a point's original measurement when a graphical parameter such as
#' `cex` has been scaled for drawing. Larger values sound farther away.
#' Categories have distinct instruments. Page Up and Page Down move between
#' the whole cloud and individual groups. Press Enter to inspect nearby or
#' overlapping points and Space to hear the current selection again.
#'
#' @param plot A single call to [maidr::plot()] or [maidr::points()], or a
#'   `lattice::xyplot()` object with points. Wrap a Base R call when drawing
#'   it, with recording enabled. The expression is evaluated once.
#' @param z A numeric vector of measurements. A character vector or factor
#'   supplies categories instead. Missing measurements have no distance cue.
#' @param group Optional group names or codes, one per row. Factor levels
#'   give their order. For a grouped `xyplot()`, use its native `groups`
#'   argument. A Base R legend can also provide group names.
#' @param z_label,group_label Names to announce for the measurement and
#'   category, for example `"Depth (m)"` and `"Station"`.
#' @details
#' Use vectors aligned with the original rows, including rows with missing
#' coordinates. For a formula with a data frame, supply the full columns,
#' before subsetting. Use `subscripts = TRUE` for subsetted or conditioned
#' lattice plots so the rows can be matched to the right panel.
#'
#' When no measurement is supplied, varying point sizes can give a relative
#' distance cue. Use `z` to report the original values in their own units.
#' The helper does not forward its arguments to the drawing functions.
#' @return The annotated trellis object, or the Base R call's result invisibly.
#'   Use [save_html()] to export the chart.
#' @examples
#' \donttest{
#' maidr_scatter(
#'   plot(mtcars$wt, mtcars$mpg, pch = 19),
#'   z = mtcars$hp, z_label = "Horsepower",
#'   group = factor(mtcars$cyl), group_label = "Cylinders"
#' )
#' if (requireNamespace("lattice", quietly = TRUE)) {
#'   cars <- lattice::xyplot(mpg ~ wt, mtcars, groups = factor(cyl))
#'   cars <- maidr_scatter(cars, z = mtcars$hp, z_label = "Horsepower")
#' }
#' }
#' @export
maidr_scatter <- function(plot, z = NULL, group = NULL, z_label = NULL,
                          group_label = NULL) {
  if (is.null(z) && is.null(group)) {
    stop("Supply a measurement in z or a category in group.", call. = FALSE)
  }
  for (label in list(z_label, group_label)) {
    if (!is.null(label) && (!is.character(label) || length(label) != 1L ||
        is.na(label) || !nzchar(trimws(label)))) {
      stop("Each label must be a single nonempty string.", call. = FALSE)
    }
  }
  if (is.character(z) || is.factor(z)) {
    if (!is.null(group)) {
      stop("Use only one category vector, in z or group.", call. = FALSE)
    }
    group <- z
    group_label <- group_label %||% z_label
    z <- z_label <- NULL
  }
  if (!is.null(z) && (!is.numeric(z) || !is.null(dim(z)))) {
    stop("z must be a numeric vector, a character vector or a factor.", call. = FALSE)
  }
  if (!is.null(group)) {
    if (!is.atomic(group) || !is.null(dim(group))) {
      stop("group must be a vector of categories.", call. = FALSE)
    }
    if (!is.factor(group)) group <- factor(group)
  }
  n <- unique(lengths(Filter(Negate(is.null), list(z, group))))
  if (length(n) != 1L || n == 0L) {
    stop("Supply one value per row for each scatter variable.", call. = FALSE)
  }
  channels <- list(z = z, z_label = z_label, group = group, group_label = group_label)

  # Force the plot only after noting the next recording id. A value passed
  # by mistake, or a call made with recording off, must never relabel a
  # previously recorded plot on this or any other device.
  start <- .maidr_base_r_pages$next_id
  value <- plot
  if (inherits(value, "trellis")) {
    check_scatter_trellis(value, channels, n)
    attr(value, "maidr_scatter") <- channels
    return(value)
  }

  device <- grDevices::dev.cur()
  storage <- get_device_storage(device)
  index <- which(vapply(storage$calls, function(call) {
    isTRUE(call$id >= start) && call$function_name %in% c("plot", "points")
  }, logical(1)))
  if (length(index) != 1L ||
      !identical(BaseRAdapter$new()$detect_layer_type(storage$calls[[index]]), "point")) {
    stop("Wrap a single recorded plot() or points() call, or supply an xyplot object.",
         call. = FALSE)
  }
  call <- storage$calls[[index]]
  rows <- base_scatter_rows(call)
  if (n != rows$count) {
    stop("Supply one value per original scatter row (", rows$count, ").", call. = FALSE)
  }
  if (!is.null(z)) channels$z <- z[rows$at]
  if (!is.null(group)) channels$group <- group[rows$at]
  storage$calls[[index]]$maidr_scatter <- channels
  set_device_storage(device, storage)
  invisible(value)
}

# A formula's model frame may have omitted or reordered rows. Map through
# the frame kept when the call was recorded, without evaluating subset again.
base_scatter_rows <- function(call) {
  frame <- call$formula_frame
  if (is.data.frame(frame)) {
    rows <- attr(frame, "maidr_rows")
    if (is.null(rows)) return(list(count = nrow(frame), at = seq_len(nrow(frame))))
    if (length(rows$at) != nrow(frame)) {
      stop("Cannot match the formula rows to the data.", call. = FALSE)
    }
    return(rows)
  }
  processor <- BaseRPointLayerProcessor$new(list(plot_call = call))
  n <- length(processor$extract_data(processor$layer_info))
  list(count = n, at = seq_len(n))
}

check_scatter_trellis <- function(plot, channels, n) {
  common <- plot$panel.args.common
  types <- common[["type"]] %||% "p"
  if (!lattice_scatter_panel(plot) || !any(types %in% c("p", "b", "o"))) {
    stop("Use a lattice xyplot with points.", call. = FALSE)
  }
  groups <- common[["groups"]]
  if (!is.null(groups) && !is.null(channels$group)) {
    stop("Use the groups already present in the xyplot.", call. = FALSE)
  }
  panels <- plot$panel.args
  subset <- !is.null(plot$call[["subset"]])
  plain <- length(panels) == 1L && !subset && is.null(names(plot$condlevels))
  for (panel in panels) {
    if (!length(panel$x)) next
    rows <- panel[["subscripts"]]
    if (is.null(rows) && (length(panels) > 1L || subset)) {
      stop("Create the xyplot with subscripts = TRUE to identify source rows.",
           call. = FALSE)
    }
    if ((!is.null(groups) && n != length(groups)) ||
        ((is.null(rows) || plain) && n != length(panel$x)) ||
        (!is.null(rows) && (anyNA(rows) || any(rows < 1L | rows > n)))) {
      stop("Supply one value per original xyplot row.", call. = FALSE)
    }
  }
}
