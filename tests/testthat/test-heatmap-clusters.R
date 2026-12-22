# The clusters of a heat map: `xClusters` and `yClusters`
#
# A heat map whose rows or columns are drawn in groups names the group each
# is in, beside `x` and `y`, for maidr.js to announce. Each test checks the
# names against the grouping asked for, worked out here from R's own
# cutree() or from the split given, in the order the layer names its rows
# and columns -- and that a heat map with no groups is emitted as before.

hc_matrix <- function() {
  set.seed(42)
  matrix(
    rnorm(48, sd = 2), 8, 6,
    dimnames = list(paste0("gene", 1:8), paste0("sample", 1:6))
  )
}

hc_layers <- function(x) {
  orchestrator <- get_global_registry()$get_adapter_for_plot(x)$create_orchestrator(x)
  expect_identical(orchestrator$unsupported_reasons(), character(0))
  subplots <- unlist(orchestrator$generate_maidr_data()$subplots, recursive = FALSE)
  unlist(lapply(subplots, `[[`, "layers"), recursive = FALSE)
}

# The data of every heat layer, the matrices' and the annotation tracks'
hc_heats <- function(x) {
  layers <- hc_layers(x)
  lapply(Filter(function(l) identical(l$type, "heat"), layers), `[[`, "data")
}

hc_data <- function(x) hc_heats(x)[[1]]

hc_pheatmap <- function(..., direct = FALSE) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  if (direct) pheatmap::pheatmap(..., silent = TRUE) else pheatmap(..., silent = TRUE)
}

# "Cluster 1", "Cluster 2", ... for the runs of a grouping in drawn order
hc_numbered <- function(groups) {
  runs <- rle(as.vector(groups))$lengths
  paste("Cluster", rep(seq_along(runs), runs))
}

test_that("a pheatmap's cut trees are its clusters, whichever function drew it", {
  skip_if_not_installed("pheatmap")
  m <- hc_matrix()
  for (direct in c(FALSE, TRUE)) {
    p <- hc_pheatmap(m, cutree_rows = 3, cutree_cols = 2, direct = direct)
    data <- suppressMessages(hc_data(p))
    expect_identical(names(data), c("x", "y", "points", "xClusters", "yClusters"))
    rows <- stats::cutree(p$tree_row, 3)[unlist(data$y)]
    cols <- stats::cutree(p$tree_col, 2)[unlist(data$x)]
    expect_identical(unlist(data$yClusters), hc_numbered(rows))
    expect_identical(unlist(data$xClusters), hc_numbered(cols))
    expect_setequal(unlist(data$yClusters), paste("Cluster", 1:3))
  }
})

test_that("gaps placed in a pheatmap that is not clustered are its clusters", {
  skip_if_not_installed("pheatmap")
  m <- hc_matrix()
  p <- hc_pheatmap(
    m,
    cluster_rows = FALSE, cluster_cols = FALSE, gaps_row = c(2, 5, 5), gaps_col = 4,
    # Neither the size of the cells nor what is drawn beside them matters.
    cellheight = 3, cellwidth = 30, border_color = NA, show_rownames = FALSE, legend = FALSE
  )
  data <- hc_data(p)
  expect_identical(unlist(data$yClusters), paste("Cluster", rep(1:3, c(2, 3, 3))))
  expect_identical(unlist(data$xClusters), paste("Cluster", rep(1:2, c(4, 2))))

  # pheatmap draws no gap inside the matrix for these, so there is no cluster.
  p <- hc_pheatmap(m, cluster_rows = FALSE, cluster_cols = TRUE, gaps_row = 8, gaps_col = 2)
  expect_identical(names(hc_data(p)), c("x", "y", "points"))
})

test_that("a pheatmap drawn without gaps has no clusters", {
  skip_if_not_installed("pheatmap")
  m <- hc_matrix()
  expect_identical(names(hc_data(hc_pheatmap(m))), c("x", "y", "points"))
  expect_identical(names(hc_data(hc_pheatmap(m, cutree_rows = 1))), c("x", "y", "points"))

  # Only the side with gaps.
  data <- hc_data(hc_pheatmap(m, cutree_cols = 3))
  expect_identical(names(data), c("x", "y", "points", "xClusters"))

  # A single row has no neighbour to be apart from.
  data <- hc_data(hc_pheatmap(m[1, , drop = FALSE], cluster_rows = FALSE, cutree_cols = 2))
  expect_identical(names(data), c("x", "y", "points", "xClusters"))
})

test_that("with kmeans_k the rows, cluster centres already, have no clusters", {
  skip_if_not_installed("pheatmap")
  set.seed(1)
  p <- hc_pheatmap(hc_matrix(), kmeans_k = 4, cutree_rows = 2, cutree_cols = 2)
  expect_identical(names(hc_data(p)), c("x", "y", "points", "xClusters"))
})

test_that("a pheatmap's numeric annotation tracks carry the clusters they lie along", {
  skip_if_not_installed("pheatmap")
  m <- hc_matrix()
  p <- hc_pheatmap(
    m,
    cutree_rows = 3,
    annotation_row = data.frame(score = 1:8, row.names = rownames(m)),
    annotation_col = data.frame(dose = 1:6, row.names = colnames(m))
  )
  heats <- hc_heats(p)
  names(heats) <- vapply(heats, function(d) if (length(d$y) == 1L) d$y[[1]] else "matrix", "")
  expect_identical(heats$score$xClusters, heats$matrix$yClusters)
  expect_null(heats$score$yClusters)
  expect_identical(names(heats$dose), c("x", "y", "points"))
})

test_that("clusters are written as JSON arrays", {
  skip_if_not_installed("pheatmap")
  file <- withr::local_tempfile(fileext = ".html")
  save_html(hc_pheatmap(hc_matrix(), cutree_cols = 2), file = file)
  svg <- xml2::xml_find_first(xml2::read_html(file), "//*[@maidr-data or @maidr]")
  json <- xml2::xml_attr(svg, "maidr-data")
  if (is.na(json)) json <- xml2::xml_attr(svg, "maidr")
  expect_match(json, "\"xClusters\":[\"Cluster 1\",", fixed = TRUE)
  expect_no_match(json, "yClusters", fixed = TRUE)
})

hc_heatmap <- function(...) ComplexHeatmap::Heatmap(hc_matrix(), ...)

hc_drawn <- function(x, ...) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  ComplexHeatmap::draw(x, ...)
}

test_that("a ComplexHeatmap's slices are its clusters, named by their titles", {
  skip_if_not_installed("ComplexHeatmap")
  group <- stats::setNames(rep(c("low", "high"), 4), paste0("gene", 1:8))
  data <- hc_data(hc_heatmap(row_split = group))
  expect_identical(names(data), c("x", "y", "points", "yClusters"))
  expect_identical(unlist(data$yClusters), unname(group[unlist(data$y)]))

  # Titles given, one per slice, in drawn order; one left blank is the slice's.
  data <- hc_data(hc_heatmap(
    column_split = rep(c("a", "b", "c"), 2), cluster_column_slices = FALSE,
    column_title = c("First", "", "Third")
  ))
  expect_identical(unlist(data$xClusters), rep(c("First", "b", "Third"), each = 2))
  data <- hc_data(hc_heatmap(row_split = group, row_title = "is %s"))
  expect_identical(unlist(data$yClusters), unname(paste("is", group[unlist(data$y)])))
})

test_that("without a title per slice the split names the clusters", {
  skip_if_not_installed("ComplexHeatmap")
  split <- data.frame(kind = rep(c("x", "y"), each = 4), level = rep(1:2, 4))
  joined <- stats::setNames(paste(split$kind, split$level, sep = ","), paste0("gene", 1:8))
  for (title in list(NULL, "Genes")) {
    data <- hc_data(hc_heatmap(row_split = split, row_title = title))
    expect_identical(unlist(data$yClusters), unname(joined[unlist(data$y)]))
  }

  # A cut dendrogram's slices are numbered as drawn.
  drawn <- hc_drawn(hc_heatmap(row_split = 3, row_title = NULL))
  sizes <- lengths(ComplexHeatmap::row_order(drawn))
  data <- hc_data(drawn)
  expect_identical(unlist(data$yClusters), as.character(rep(1:3, sizes)))

  # k-means clusters by their number, as drawn.
  set.seed(1)
  drawn <- hc_drawn(hc_heatmap(row_km = 2, column_km = 2))
  data <- hc_data(drawn)
  rows <- ComplexHeatmap::row_order(drawn)
  cols <- ComplexHeatmap::column_order(drawn)
  expect_identical(unlist(data$yClusters), rep(names(rows), lengths(rows)))
  expect_identical(unlist(data$xClusters), rep(names(cols), lengths(cols)))
})

test_that("neighbouring slices of one title stay two clusters", {
  skip_if_not_installed("ComplexHeatmap")
  data <- hc_data(hc_heatmap(
    column_split = rep(c("a", "b"), each = 3), cluster_column_slices = FALSE,
    column_title = c("Same", "Same")
  ))
  expect_identical(unlist(data$xClusters), rep(c("Same", "Same (2)"), each = 3))
})

test_that("a title that is not text leaves its slices named by the split", {
  skip_if_not_installed("ComplexHeatmap")
  data <- hc_data(hc_heatmap(
    column_split = rep(c("a", "b"), each = 3), cluster_column_slices = FALSE,
    column_title = expression(alpha, beta)
  ))
  expect_identical(unlist(data$xClusters), rep(c("a", "b"), each = 3))
})

test_that("a ComplexHeatmap that is not split has no clusters", {
  skip_if_not_installed("ComplexHeatmap")
  expect_identical(names(hc_data(hc_heatmap())), c("x", "y", "points"))
  data <- hc_data(hc_heatmap(row_split = rep("all", 8)))
  expect_identical(names(data), c("x", "y", "points"))
})

test_that("a list's heat maps share the slices of the side they share", {
  skip_if_not_installed("ComplexHeatmap")
  group <- rep(c("x", "y"), 4)
  a <- hc_heatmap(name = "a", row_split = group, row_title = c("Up", "Down"))
  b <- hc_heatmap(name = "b", column_split = rep(c("p", "q"), 3))
  heats <- hc_heats(a + b)
  sizes <- lengths(ComplexHeatmap::row_order(hc_drawn(a + b)))
  expect_identical(unlist(heats[[1]]$yClusters), rep(c("Up", "Down"), sizes))
  expect_identical(heats[[2]]$yClusters, heats[[1]]$yClusters)
  expect_null(heats[[1]]$xClusters)
  expect_setequal(unlist(heats[[2]]$xClusters), c("p", "q"))

  # A vertical list shares its columns; split as the list is drawn.
  drawn <- hc_drawn(
    ComplexHeatmap::`%v%`(hc_heatmap(name = "a"), hc_heatmap(name = "b")),
    column_split = rep(c("p", "q"), each = 3)
  )
  for (data in hc_heats(drawn)) {
    column <- as.integer(sub("sample", "", unlist(data$x)))
    expect_identical(unlist(data$xClusters), ifelse(column <= 3, "p", "q"))
    expect_null(data$yClusters)
  }
})

test_that("a ComplexHeatmap's continuous tracks carry the clusters they lie along", {
  skip_if_not_installed("ComplexHeatmap")
  heats <- hc_heats(hc_heatmap(
    column_split = rep(c("a", "b"), each = 3), row_split = rep(c("x", "y"), 4),
    top_annotation = ComplexHeatmap::HeatmapAnnotation(dose = 1:6),
    left_annotation = ComplexHeatmap::rowAnnotation(score = 1:8)
  ))
  expect_length(heats, 3L)
  names(heats) <- vapply(heats, function(d) if (length(d$y) == 1L) d$y[[1]] else "matrix", "")
  expect_identical(heats$dose$xClusters, heats$matrix$xClusters)
  expect_identical(heats$score$xClusters, heats$matrix$yClusters)
})
