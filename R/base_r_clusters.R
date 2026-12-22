# Clusters a Base R scatter is drawn by, as in `plot(x, y, col = km$cluster)`.
# The colours alone cannot say that they stand for clusters; how the argument
# was written can. Read when the call is recorded, while its variables still
# hold what it was drawn from.

#' The clusters a plot() or points() call is coloured or shaped by
#'
#' Looks in `col`, `bg` and `pch` for a variable or element called cluster
#' (`km$cluster`, `df$cluster_id`, `pal[cluster]`, `factor(pam1$clustering)`)
#' and reads its values. Only names and `$`, `[[` or `@` on names are
#' evaluated, so no call the user wrote is run a second time.
#'
#' @param call_expr The call as written
#' @param env The frame it was written in
#' @return A list of cluster vectors, named by argument, or `NULL`
#' @keywords internal
written_clusters <- function(call_expr, env) {
  if (!is.call(call_expr) || !is.environment(env)) return(NULL)
  written <- as.list(call_expr)
  read <- function(expr, data = NULL) {
    tryCatch(eval(expr, data, env), error = function(e) NULL)
  }
  data <- if (is_plain_access(written[["data"]])) read(written[["data"]])
  if (!is.list(data)) data <- NULL

  found <- list()
  for (field in intersect(c("col", "bg", "pch"), names(written))) {
    source <- unique(
      # An empty index, as in `pal[cluster, ]`, cannot be passed on.
      tryCatch(cluster_references(written[[field]]), error = function(e) NULL)
    )
    if (length(source) != 1L) next
    source <- source[[1L]]
    values <- read(source, data)
    if (!is.atomic(values) || !is.null(dim(values)) || length(values) < 2L) next
    # Zero is dbscan's name for the points it left out of every cluster.
    fit <- if (is.call(source)) read(source[[2L]], data)
    if (is.numeric(values) && inherits(fit, c("dbscan", "hdbscan", "dbscan_fast"))) {
      values <- ifelse(values == 0, "Noise", as.character(values))
    }
    found[[field]] <- values
  }
  if (length(found)) found
}

# `name`, or `$`, `[[` and `@` on one, with a constant index.
is_plain_access <- function(expr) {
  if (is.name(expr)) return(nzchar(as.character(expr)))
  if (!is.call(expr) || length(expr) != 3L || !is.name(expr[[1L]])) return(FALSE)
  switch(as.character(expr[[1L]]),
    "$" = , "@" = is_plain_access(expr[[2L]]),
    "[[" = is_plain_access(expr[[2L]]) && is.character(expr[[3L]]),
    FALSE
  )
}

# The parts of an expression that read something called cluster.
cluster_references <- function(expr) {
  if (is_plain_access(expr)) {
    name <- as.character(if (is.call(expr)) expr[[3L]] else expr)
    called <- grepl(
      "(^|[._])(clusters?|clustering)([._]?(id|ids|label|labels|no|num))?$",
      name, ignore.case = TRUE
    )
    return(if (called) list(expr))
  }
  if (!is.call(expr)) return(NULL)
  # Neither a function's own name, as in `cluster(x)`, nor the element of a
  # call, as in `kmeans(m, 3)$cluster`, is a variable.
  parts <- as.list(expr)[-1L]
  if (as.character(expr[[1L]])[1L] %in% c("$", "@")) parts <- parts[1L]
  unlist(lapply(parts, cluster_references), recursive = FALSE)
}

#' The clusters of a scatter's points, where its marks keep them apart
#'
#' @param call The recorded plot() or points() call
#' @param styles The points' styles, from `base_scatter_styles()`, already
#'   subset to `rows`
#' @param rows The points that are drawn
#' @param n The number of points before that subset
#' @return A list of `group` and `label`, or `NULL`
#' @keywords internal
base_scatter_clusters <- function(call, styles, rows, n) {
  if (is.null(call$clusters)) return(NULL)
  source <- tryCatch(base_scatter_rows(call), error = function(e) NULL)
  if (length(source$at) != n) return(NULL)
  for (field in names(call$clusters)) {
    values <- call$clusters[[field]]
    if (length(values) != source$count) next
    group <- factor(values)[source$at][rows]
    marks <- styles[[field]]
    if (length(marks) != length(group) || length(unique(marks)) < 2L) next
    if (anyNA(group) || anyNA(marks)) next
    # One colour or symbol per cluster, or the marks show something else. A
    # palette shorter than the clusters repeats, which is still a cluster each.
    group <- droplevels(group)
    drawn <- unique(data.frame(group = group, mark = as.character(marks)))
    if (nlevels(group) < 2L || anyDuplicated(drawn$group)) next
    return(list(group = group, label = "Cluster"))
  }
  NULL
}
