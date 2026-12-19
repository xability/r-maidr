# Reading the object pheatmap::pheatmap() returns (#376)
#
# pheatmap() returns the trees and the drawn gtable, not the matrix. maidr's
# own pheatmap() keeps the matrix as drawn with the result, and the reading
# then announces it exactly; a chart drawn by pheatmap::pheatmap() directly
# is read from its colours, approximately, and says so. Each test checks the
# reading against sources it does not compute: the input matrix, scaled and
# reordered here by R's own functions, for the values and labels, and the
# exported SVG for the marks -- every selector must name exactly one cell,
# painted the colour pheatmap gave that cell.

skip_if_not_installed("pheatmap")

# Drawn through maidr's wrapper: a bare pheatmap() in a test resolves to
# maidr's namespace.
ph_draw <- function(...) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  pheatmap(..., silent = TRUE)
}

# Drawn by pheatmap itself, as when 'pheatmap' masks maidr's wrapper.
ph_draw_direct <- function(...) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  pheatmap::pheatmap(..., silent = TRUE)
}

ph_layers <- function(p) {
  orchestrator <- get_global_registry()$get_adapter_for_plot(p)$create_orchestrator(p)
  expect_identical(orchestrator$unsupported_reasons(), character(0))
  subplots <- unlist(orchestrator$generate_maidr_data()$subplots, recursive = FALSE)
  unlist(lapply(subplots, `[[`, "layers"), recursive = FALSE)
}

# The matrix's heat layer, not an annotation track's
ph_layer <- function(p) {
  layers <- ph_layers(p)
  layers[vapply(layers, function(l) {
    identical(l$type, "heat") && !grepl("annotation\\)$", l$title)
  }, logical(1))][[1]]
}

ph_points <- function(layer) {
  do.call(rbind, lapply(layer$data$points, function(row) {
    vapply(row, function(v) if (is.null(v)) NA_real_ else v, numeric(1))
  }))
}

ph_matrix <- function() {
  set.seed(376)
  matrix(
    rnorm(20, sd = 2), 4, 5,
    dimnames = list(paste0("gene", 1:4), paste0("sample", 1:5))
  )
}

test_that("a pheatmap is claimed by the pheatmap system and no other", {
  p <- ph_draw(ph_matrix())
  expect_true(is_maidr_plot_object(p))
  expect_identical(get_global_registry()$detect_system(p), "pheatmap")
  expect_false(BaseRAdapter$new()$can_handle(p))
})

test_that("maidr's pheatmap() draws what pheatmap draws and returns it", {
  m <- ph_matrix()
  p <- ph_draw(m, main = "Expression")
  q <- ph_draw_direct(m, main = "Expression")
  expect_s3_class(p, "pheatmap")
  expect_identical(p$tree_row$order, q$tree_row$order)
  expect_identical(p$tree_col$order, q$tree_col$order)
  expect_identical(
    pheatmap_child(pheatmap_grob(p$gtable, "matrix"), "rect")$gp$fill,
    pheatmap_child(pheatmap_grob(q$gtable, "matrix"), "rect")$gp$fill
  )
  expect_null(attr(q, "maidr_matrix"))
})

test_that("the cells are read exactly, in clustered order, rows top first", {
  m <- ph_matrix()
  p <- ph_draw(m, main = "Expression")
  expect_no_message(layer <- ph_layer(p), class = "maidr_pheatmap_values")

  expect_identical(layer$type, "heat")
  expect_identical(layer$title, "Expression")
  drawn <- m[p$tree_row$order, p$tree_col$order]
  expect_identical(unlist(layer$data$y), rownames(drawn))
  expect_identical(unlist(layer$data$x), colnames(drawn))
  expect_identical(ph_points(layer), unname(drawn))
})

test_that("a scaled pheatmap is read as drawn: the scaled matrix, exactly", {
  skip_extended_windows_cran_render()
  m <- ph_matrix()

  p <- ph_draw(m, scale = "row")
  rows <- t(scale(t(m)))[p$tree_row$order, p$tree_col$order]
  expect_equal(ph_points(ph_layer(p)), unname(rows), tolerance = 1e-12)

  p <- ph_draw(m, scale = "column", cluster_rows = FALSE)
  columns <- scale(m)[, p$tree_col$order]
  layer <- ph_layer(p)
  expect_identical(unlist(layer$data$y), rownames(m))
  expect_equal(ph_points(layer), unname(columns), tolerance = 1e-12)
})

test_that("with kmeans_k the cluster centres it draws are read", {
  skip_extended_windows_cran_render()
  set.seed(1)
  m <- matrix(rnorm(200), 40, 5)
  set.seed(2)
  p <- ph_draw(m, kmeans_k = 3)
  layer <- ph_layer(p)
  centres <- p$kmeans$centers[p$tree_row$order, p$tree_col$order]
  expect_identical(ph_points(layer), unname(centres))
  expect_match(unlist(layer$data$y), "^Cluster: [0-9]+ Size: [0-9]+$")
})

test_that("a missing cell is a hole, and an unnamed matrix is named by position", {
  m <- unname(ph_matrix())
  m[2, 3] <- NA
  layer <- ph_layer(ph_draw(m, cluster_rows = FALSE, cluster_cols = FALSE))

  expect_identical(unlist(layer$data$y), as.character(1:4))
  expect_identical(unlist(layer$data$x), as.character(1:5))
  expect_identical(ph_points(layer), m)
})

test_that("each selector names the one cell drawn for it", {
  m <- ph_matrix()
  p <- ph_draw(m)
  orchestrator <- get_global_registry()$get_adapter_for_plot(p)$create_orchestrator(p)
  svg <- xml2::read_xml(paste(build_interactive_svg(orchestrator), collapse = "\n"))
  layer <- orchestrator$generate_maidr_data()$subplots[[1]][[2]]$layers[[1]]
  expect_identical(layer$type, "heat")

  fill <- pheatmap_child(pheatmap_grob(p$gtable, "matrix"), "rect")$gp$fill
  n <- nrow(fill)
  expect_length(layer$selectors, n)
  for (r in seq_len(n)) {
    # The selector grid runs bottom row first; the fill matrix top first.
    top_row <- n - r + 1L
    for (c in seq_len(ncol(fill))) {
      id <- gsub("\\\\", "", sub("^#", "", layer$selectors[[r]][[c]]))
      cell <- xml2::xml_find_all(svg, sprintf("//*[@id='%s']", id))
      expect_length(cell, 1L)
      rgb <- grDevices::col2rgb(fill[top_row, c])
      expect_identical(
        xml2::xml_attr(cell, "fill"),
        sprintf("rgb(%d,%d,%d)", rgb[1], rgb[2], rgb[3])
      )
    }
  }
})

test_that("drawn by pheatmap itself, values are read from the legend and said to be approximate", {
  skip_extended_windows_cran_render()
  m <- ph_matrix()
  p <- ph_draw_direct(m, main = "Expression")
  expect_message(layer <- ph_layer(p), "approximate", class = "maidr_pheatmap_values")

  expect_match(layer$title, "^Expression \\(approximate values")
  drawn <- m[p$tree_row$order, p$tree_col$order]
  expect_identical(unlist(layer$data$y), rownames(drawn))
  # The middle of each cell's legend band: within a band's width (1/100 of
  # the range) of the input.
  band <- diff(range(m)) / 100
  expect_lt(max(abs(ph_points(layer) - drawn)), band)
})

test_that("a kept matrix that does not match the colours is not trusted", {
  skip_extended_windows_cran_render()
  m <- ph_matrix()
  p <- ph_draw(m)
  attr(p, "maidr_matrix") <- attr(p, "maidr_matrix") * 10
  expect_message(layer <- ph_layer(p), "approximate", class = "maidr_pheatmap_values")
  drawn <- m[p$tree_row$order, p$tree_col$order]
  expect_lt(max(abs(ph_points(layer) - drawn)), diff(range(m)) / 100)
})

test_that("without the matrix, printed numbers are read only when they are the values", {
  skip_extended_windows_cran_render()
  m <- ph_matrix()
  p <- ph_draw_direct(m, scale = "row", display_numbers = TRUE, cluster_rows = FALSE)
  expect_message(layer <- ph_layer(p), "as printed", class = "maidr_pheatmap_values")
  scaled <- t(scale(t(m)))[, p$tree_col$order]
  expect_equal(ph_points(layer), unname(round(scaled, 2)), ignore_attr = TRUE)

  # Numbers printed over the cells that are not their values -- p-values --
  # are not announced as them.
  p_values <- matrix(round(stats::runif(20), 3), 4, 5)
  p <- ph_draw_direct(m, display_numbers = p_values)
  expect_message(layer <- ph_layer(p), "approximate", class = "maidr_pheatmap_values")
  drawn <- m[p$tree_row$order, p$tree_col$order]
  expect_lt(max(abs(ph_points(layer) - drawn)), diff(range(m)) / 100)
})

test_that("a pheatmap with no legend is read from its kept matrix, or falls back", {
  skip_extended_windows_cran_render()
  m <- ph_matrix()
  p <- ph_draw(m, legend = FALSE)
  expect_identical(ph_points(ph_layer(p)), unname(m[p$tree_row$order, p$tree_col$order]))

  p <- ph_draw_direct(m, legend = FALSE)
  orchestrator <- get_global_registry()$get_adapter_for_plot(p)$create_orchestrator(p)
  expect_match(orchestrator$unsupported_reasons(), "cannot be read")
  expect_true(orchestrator$has_unsupported_layers())
})

test_that("save_html() writes a heat layer for a pheatmap", {
  file <- withr::local_tempfile(fileext = ".html")
  save_html(ph_draw(ph_matrix()), file = file)
  html <- paste(readLines(file, warn = FALSE), collapse = "\n")
  expect_match(html, "&quot;type&quot;:&quot;heat&quot;", fixed = TRUE)
  expect_match(html, "id=\"maidr-pheatmap-cells.1.20\"", fixed = TRUE)
})

test_that("pheatmap attached after maidr is reported as masking its wrapper", {
  local_mocked_bindings(package_masks_maidr = function(package) identical(package, "pheatmap"))
  expect_message(.maidr_pheatmap_attach_hook(), "maidr::pheatmap\\(\\)")
  withr::local_options(maidr.startup_message = FALSE)
  expect_silent(.maidr_pheatmap_attach_hook())
})

# The dendrograms (#383) ---------------------------------------------------
#
# Each tree is checked against `stats::as.dendrogram()` of the same hclust:
# R's own walk of the merges, in the drawn order, rather than the one the
# processor makes.

ph_grid <- function(p) {
  orchestrator <- get_global_registry()$get_adapter_for_plot(p)$create_orchestrator(p)
  lapply(orchestrator$generate_maidr_data()$subplots, function(row) {
    vapply(row, function(s) if (length(s$layers)) s$layers[[1]]$type else "", character(1))
  })
}

ph_tree <- function(p, title) {
  layers <- ph_layers(p)
  layers[vapply(layers, function(l) identical(l$title, title), logical(1))][[1]]
}

# A tree's leaves, depth first: the nodes no other node is a child of
tree_leaves <- function(nodes) {
  address <- function(n) c(unlist(n$path), n$x)
  parents <- unique(lapply(nodes, function(n) unlist(n$path)))
  leaf <- vapply(nodes, function(n) {
    !any(vapply(parents, identical, logical(1), address(n)))
  }, logical(1))
  vapply(nodes[leaf], `[[`, "", "x")
}

# The nodes a dendrogram holds, root first, each child named as the
# processor is expected to name it.
dendrogram_expected <- function(node, path = character(0), own = NULL) {
  leaves <- base::labels(node)
  if (is.null(own)) {
    own <- if (stats::is.leaf(node)) {
      leaves
    } else {
      sprintf(
        "%s to %s (height %s)", leaves[1], leaves[length(leaves)],
        trimws(formatC(attr(node, "height"), digits = 3, format = "fg"))
      )
    }
  }
  out <- list(if (length(path)) list(x = own, path = as.list(path)) else list(x = own))
  if (!stats::is.leaf(node)) {
    # node[[i]], not `for (child in node)`, which drops each child's class.
    for (i in seq_along(node)) {
      out <- c(out, dendrogram_expected(node[[i]], c(path, own)))
    }
  }
  out
}

test_that("a pheatmap's trees are placed where pheatmap draws them", {
  skip_extended_windows_cran_render()
  m <- ph_matrix()
  # Rows bottom first: the row tree left of the matrix, the column tree
  # above it, the corner above the row tree empty.
  expect_identical(ph_grid(ph_draw(m)), list(c("tree", "heat"), c("", "tree")))
  expect_identical(ph_grid(ph_draw(m, cluster_rows = FALSE)), list("heat", "tree"))
  expect_identical(ph_grid(ph_draw(m, cluster_cols = FALSE)), list(c("tree", "heat")))
  expect_identical(
    ph_grid(ph_draw(m, cluster_rows = FALSE, cluster_cols = FALSE)), list("heat")
  )
  # Clustered but not drawn: the order is the tree's, and there is no tree.
  expect_identical(
    ph_grid(ph_draw(m, treeheight_row = 0, treeheight_col = 0)), list("heat")
  )
})

test_that("each tree is the hclust pheatmap drew, its leaves the heat layer's", {
  m <- ph_matrix()
  p <- ph_draw(m, main = "Expression")
  heat <- ph_layer(p)

  for (side in c("row", "col")) {
    title <- if (side == "row") "Row dendrogram" else "Column dendrogram"
    layer <- ph_tree(p, title)
    tree <- p[[paste0("tree_", side)]]
    expect_identical(layer$type, "tree")
    expect_identical(layer$axes, list(x = list(label = title)))
    expect_length(layer$selectors, 2L * length(tree$order) - 1L)
    expect_identical(layer$data, dendrogram_expected(stats::as.dendrogram(tree)))
    expect_length(layer$data, 2L * length(tree$order) - 1L)

    expect_identical(
      tree_leaves(layer$data),
      unlist(if (side == "row") heat$data$y else heat$data$x)
    )
  }
})

test_that("a tree is built depth first, halves in drawn order", {
  skip_extended_windows_cran_render()
  # Leaves 1..4; 1+2 merge at 1, 3+4 at 2, both at 3. Drawn order 2, 1, 4, 3.
  tree <- list(
    merge = rbind(c(-1L, -2L), c(-3L, -4L), c(1L, 2L)),
    height = c(1, 2, 3),
    order = c(2L, 1L, 4L, 3L)
  )
  root <- "b to c (height 3)"
  left <- "b to a (height 1)"
  right <- "d to c (height 2)"
  expect_identical(pheatmap_tree_nodes(tree, c("b", "a", "d", "c")), list(
    list(x = root),
    list(x = left, path = list(root)),
    list(x = "b", path = list(root, left)),
    list(x = "a", path = list(root, left)),
    list(x = right, path = list(root)),
    list(x = "d", path = list(root, right)),
    list(x = "c", path = list(root, right))
  ))
})

test_that("sibling leaves with one label are told apart", {
  skip_extended_windows_cran_render()
  tree <- list(merge = rbind(c(-1L, -2L)), height = 0.5, order = 1:2)
  nodes <- pheatmap_tree_nodes(tree, c("same", "same"))
  expect_identical(vapply(nodes[-1], function(n) n$x, character(1)), c("same", "same (2)"))
  expect_identical(nodes[[1]]$x, "same to same (height 0.5)")
})

test_that("a merge height is said to three figures, never as an exponent", {
  expect_identical(pheatmap_tree_height(2.98765), "2.99")
  expect_identical(pheatmap_tree_height(1230.4), "1230")
  expect_identical(pheatmap_tree_height(0.00123456), "0.00123")
  expect_identical(pheatmap_tree_height(0), "0")
})

test_that("with kmeans_k the row tree is the one over the cluster centres", {
  skip_extended_windows_cran_render()
  set.seed(1)
  m <- matrix(rnorm(200), 40, 5)
  set.seed(2)
  p <- ph_draw(m, kmeans_k = 3)
  layer <- ph_tree(p, "Row dendrogram")
  expect_length(layer$data, 2L * 3L - 1L)
  expect_identical(tree_leaves(layer$data), unlist(ph_layer(p)$data$y))
  # Its hclust names the centres 1 to 3; the leaves are named as drawn.
  tree <- p$tree_row
  tree$labels[tree$order] <- unlist(ph_layer(p)$data$y)
  expect_identical(layer$data, dendrogram_expected(stats::as.dendrogram(tree)))
  expect_match(layer$data[[1]]$x, "^Cluster: [0-9]+ Size: [0-9]+ to Cluster")
})

test_that("gaps cut into a tree do not change it", {
  skip_extended_windows_cran_render()
  m <- ph_matrix()
  whole <- ph_layers(ph_draw(m))
  cut <- ph_layers(ph_draw(m, cutree_rows = 2, cutree_cols = 3))
  trees <- function(layers) Filter(function(l) identical(l$type, "tree"), layers)
  expect_identical(trees(cut), trees(whole))
})

test_that("an unnamed matrix's tree is named by position, as its heat layer is", {
  skip_extended_windows_cran_render()
  p <- ph_draw(unname(ph_matrix()))
  layer <- ph_tree(p, "Row dendrogram")
  expect_identical(layer$data[[1]]$x, sprintf(
    "%d to %d (height %s)", p$tree_row$order[1], p$tree_row$order[4],
    pheatmap_tree_height(max(p$tree_row$height))
  ))
})

test_that("save_html() writes the trees beside the heat layer", {
  file <- withr::local_tempfile(fileext = ".html")
  save_html(ph_draw(ph_matrix()), file = file)
  html <- paste(readLines(file, warn = FALSE), collapse = "\n")
  expect_match(html, "&quot;type&quot;:&quot;tree&quot;", fixed = TRUE)
  expect_match(html, "Row dendrogram", fixed = TRUE)
  expect_match(html, "Column dendrogram", fixed = TRUE)
})

# Highlighting the dendrogram nodes (#389). pheatmap draws one link per
# merge and nothing at a leaf; maidr draws an unseen mark at each node, and
# these check every mark against the links pheatmap drew, read back from the
# exported SVG: a leaf's mark at the foot of the leg rising from it, a
# merge's on its link's crossbar, where its parent's leg rises from it.

# The tree's links and marks, as exported, in SVG coordinates
ph_tree_svg <- function(p, side) {
  orchestrator <- get_global_registry()$get_adapter_for_plot(p)$create_orchestrator(p)
  svg <- xml2::read_xml(paste(build_interactive_svg(orchestrator), collapse = "\n"))
  title <- if (side == "row") "Row dendrogram" else "Column dendrogram"
  layers <- unlist(lapply(
    unlist(orchestrator$generate_maidr_data()$subplots, recursive = FALSE), `[[`, "layers"
  ), recursive = FALSE)
  layer <- layers[vapply(layers, function(l) identical(l$title, title), logical(1))][[1]]
  cell <- xml2::xml_find_first(svg, sprintf("//*[@id='maidr-pheatmap-%s-tree.1']", side))
  links <- lapply(
    xml2::xml_attr(xml2::xml_find_all(cell, ".//*[local-name()='polyline']"), "points"),
    function(points) {
      xy <- as.numeric(unlist(strsplit(strsplit(points, " ")[[1]], ",")))
      matrix(xy, ncol = 2L, byrow = TRUE)
    }
  )
  marks <- lapply(layer$selectors, function(selector) {
    id <- gsub("\\\\", "", sub("^#", "", selector))
    xml2::xml_find_all(svg, sprintf("//*[@id='%s']", id))
  })
  list(layer = layer, links = links, marks = marks)
}

# Equal to the SVG's two decimals
expect_near <- function(actual, expected) {
  expect_lt(max(abs(actual - expected)), 0.02)
}

# Check every mark against the drawn links; `along` is the SVG coordinate
# along the tree (x for the column tree, y for the row tree).
expect_marks_on_links <- function(p, side, gaps = FALSE) {
  drawn <- ph_tree_svg(p, side)
  tree <- p[[paste0("tree_", side)]]
  merge <- tree$merge
  along <- if (side == "col") 1L else 2L
  up <- 3L - along
  ids <- pheatmap_tree_walk(tree, seq_along(tree$order))$ids

  expect_length(drawn$links, nrow(merge))
  expect_length(drawn$marks, length(ids))
  for (k in seq_along(ids)) {
    mark <- drawn$marks[[k]]
    expect_length(mark, 1L)
    expect_identical(xml2::xml_name(mark), "circle")
    centre <- as.numeric(c(xml2::xml_attr(mark, "cx"), xml2::xml_attr(mark, "cy")))
    node <- ids[k]
    # The link a node is a half of, and which half
    parent <- which(merge == node, arr.ind = TRUE)
    if (nrow(parent)) {
      link <- drawn$links[[parent[1, "row"]]]
      leg <- if (parent[1, "col"] == 1L) link[1:2, ] else link[4:3, ]
      expect_near(leg[2, up], link[2, up])
      # The foot of the leg its parent's link rises from it by: a leaf's
      # tip, a merge's apex
      expect_near(centre, leg[1, ])
    }
    if (node > 0) {
      # On its own link's crossbar
      bar <- drawn$links[[node]][2:3, ]
      expect_near(centre[up], bar[1, up])
      expect_gte(centre[along], min(bar[, along]) - 0.02)
      expect_lte(centre[along], max(bar[, along]) + 0.02)
      # With no gaps the root sits midway along its crossbar. A gap
      # between its halves shifts it, as it shifts every merge in pheatmap's
      # drawing: a merge is drawn where its parent's leg meets it.
      if (node == nrow(merge) && !gaps) {
        expect_near(centre[along], mean(bar[, along]))
      }
    }
  }
  invisible(drawn)
}

test_that("each dendrogram node is highlighted by a mark at it, in node order", {
  p <- ph_draw(ph_matrix())
  for (side in c("row", "col")) {
    drawn <- expect_marks_on_links(p, side)
    count <- 2L * length(p[[paste0("tree_", side)]]$order) - 1L
    expect_identical(
      unlist(drawn$layer$selectors),
      sprintf("#maidr-pheatmap-%s-node-%d\\.1\\.1", side, seq_len(count))
    )
  }
})

test_that("the marks follow the tree pheatmap draws, cut, tall or on its side", {
  skip_extended_windows_cran_render()
  set.seed(389)
  m <- matrix(rnorm(70), 10, 7, dimnames = list(paste0("r", 1:10), paste0("c", 1:7)))
  for (side in c("row", "col")) {
    expect_marks_on_links(ph_draw(m, cutree_rows = 3, cutree_cols = 2), side, gaps = TRUE)
    expect_marks_on_links(ph_draw(m, treeheight_row = 120, treeheight_col = 10), side)
    # Read from the colours, as said once per reading
    suppressMessages(
      expect_marks_on_links(ph_draw_direct(m, cutree_rows = 4), side, gaps = side == "row"),
      classes = "maidr_pheatmap_values"
    )
  }
})

test_that("the marks cannot be seen and change nothing drawn", {
  skip_extended_windows_cran_render()
  p <- ph_draw(ph_matrix(), cutree_rows = 2)
  orchestrator <- get_global_registry()$get_adapter_for_plot(p)$create_orchestrator(p)
  marked <- orchestrator$get_gtable()
  plain <- pheatmap_name_cells(p$gtable)
  expect_false(identical(marked, plain))

  svg <- xml2::read_xml(paste(build_interactive_svg(orchestrator), collapse = "\n"))
  marks <- xml2::xml_find_all(svg, paste0(
    "//*[local-name()='circle']",
    "[starts-with(@id, 'maidr-pheatmap-') and contains(@id, '-node-')]"
  ))
  expect_length(marks, 2L * (4L + 5L) - 2L)
  expect_true(all(xml2::xml_attr(marks, "fill") == "none"))
  expect_true(all(xml2::xml_attr(marks, "stroke") == "none"))
  # A box for the highlight to fill
  expect_true(all(as.numeric(xml2::xml_attr(marks, "r")) > 0))

  draw <- function(gt) {
    file <- withr::local_tempfile(fileext = ".png", .local_envir = parent.frame())
    grDevices::png(file, width = 700, height = 500)
    grid::grid.draw(gt)
    grDevices::dev.off()
    readBin(file, "raw", file.size(file))
  }
  expect_identical(draw(marked), draw(plain))
})

test_that("a tree whose links are not where they should be gets no marks", {
  skip_extended_windows_cran_render()
  p <- ph_draw(ph_matrix())
  at <- match("row_tree", p$gtable$layout$name)
  moved <- p$gtable$grobs[[at]]
  moved$x[2] <- grid::unit(0.5, "npc")
  p$gtable$grobs[[at]] <- moved

  expect_identical(pheatmap_mark_tree(p, p$gtable, "row"), p$gtable)
  expect_null(ph_tree(p, "Row dendrogram")$selectors)
  expect_false("selectors" %in% names(ph_tree(p, "Row dendrogram")))
  expect_length(ph_tree(p, "Column dendrogram")$selectors, 9L)
})

# The annotation tracks (#393) ---------------------------------------------
#
# Each track is checked against the data frame passed, matched here to the
# drawn rows and columns by name, as pheatmap matches it, and its selectors
# against the exported SVG: one rect per value, painted the colour pheatmap
# gave it. A track is a layer of the heat layer's subplot, in the shape the
# ComplexHeatmap reader gives its tracks: a `heat` row for a numeric one, a
# `step` series whose points carry their level for a categorical one.

ph_annotations <- function() {
  m <- ph_matrix()
  list(
    m = m,
    col = data.frame(
      Group = factor(c("ctl", "trt", "ctl", "trt", "trt"), levels = c("trt", "ctl")),
      Dose = c(1, 2.5, NA, 4, 3.25),
      row.names = colnames(m)
    ),
    row = data.frame(Pathway = c("A", "B", "A", "C"), row.names = rownames(m))
  )
}

# The layers of the subplot the heat layer is in
ph_heat_subplot <- function(p) {
  orchestrator <- get_global_registry()$get_adapter_for_plot(p)$create_orchestrator(p)
  subplots <- unlist(orchestrator$generate_maidr_data()$subplots, recursive = FALSE)
  holds_heat <- vapply(subplots, function(s) {
    length(s$layers) > 0L && identical(s$layers[[1]]$type, "heat") && is.null(s$layers[[1]]$name)
  }, logical(1))
  subplots[holds_heat][[1]]$layers
}

ph_track <- function(p, name) {
  layers <- ph_layers(p)
  layers[vapply(layers, function(l) identical(l$name, name), logical(1))][[1]]
}

ph_track_names <- function(layers) {
  unlist(lapply(layers, function(l) l$name))
}

# A step track's points as a data frame: x, y (NA for a hole), label
ph_steps <- function(layer) {
  points <- layer$data[[1]]
  data.frame(
    x = vapply(points, `[[`, "", "x"),
    y = vapply(points, function(q) if (is.null(q$y)) NA_real_ else as.numeric(q$y), numeric(1)),
    label = vapply(points, function(q) q$label %||% NA_character_, character(1)),
    stringsAsFactors = FALSE
  )
}

test_that("annotation tracks are layers of the heat layer's subplot, after it", {
  a <- ph_annotations()
  p <- ph_draw(a$m, annotation_col = a$col, annotation_row = a$row, main = "Expression")
  layers <- ph_heat_subplot(p)
  # The heat layer, then the column tracks, then the row tracks, each in
  # its data frame's column order.
  expect_identical(vapply(layers, `[[`, "", "type"), c("heat", "step", "heat", "step"))
  expect_identical(ph_track_names(layers), c("Group", "Dose", "Pathway"))
  expect_identical(unique(vapply(layers, `[[`, "", "title")), "Expression")
  # The grid is the one drawn without them.
  expect_identical(ph_grid(p), ph_grid(ph_draw(a$m)))
})

test_that("with maidr's pheatmap() every track is read exactly, in drawn order", {
  a <- ph_annotations()
  p <- ph_draw(a$m, annotation_col = a$col, annotation_row = a$row)
  expect_no_message(heat <- ph_layer(p), class = "maidr_pheatmap_annotations")
  rows <- rownames(a$m)[p$tree_row$order]
  cols <- colnames(a$m)[p$tree_col$order]

  dose <- ph_track(p, "Dose")
  expect_identical(dose$type, "heat")
  expect_identical(dose$data$x, heat$data$x)
  expect_identical(unlist(dose$data$y), "Dose")
  expect_identical(as.vector(ph_points(dose)), a$col[cols, "Dose"])
  expect_identical(dose$axes, list(
    x = list(label = "Columns"), y = list(label = "Annotation"), z = list(label = "Dose")
  ))

  group <- ph_steps(ph_track(p, "Group"))
  expect_identical(ph_track(p, "Group")$type, "step")
  expect_identical(group$x, unlist(heat$data$x))
  expect_identical(group$label, as.character(a$col[cols, "Group"]))
  # A level's number is its place among the factor's levels.
  expect_identical(group$y, as.numeric(as.integer(a$col[cols, "Group"])))
  expect_identical(ph_track(p, "Group")$axes, list(
    x = list(label = "Columns"), y = list(label = "Group")
  ))

  # A row track is one row too, top row first, named as the heat layer's
  # rows are.
  pathway <- ph_steps(ph_track(p, "Pathway"))
  expect_identical(pathway$x, rows)
  expect_identical(pathway$x, unlist(heat$data$y))
  expect_identical(pathway$label, a$row[rows, "Pathway"])
  expect_identical(ph_track(p, "Pathway")$axes$x$label, "Rows")
})

test_that("a track's levels follow annotation_colors, and an unmatched name is a hole", {
  skip_extended_windows_cran_render()
  a <- ph_annotations()
  colours <- list(Pathway = c(C = "#1B9E77", B = "#D95F02", A = "#7570B3"))
  row <- data.frame(Pathway = c("A", "B", "C"), row.names = c("gene1", "gene2", "nothing"))
  p <- ph_draw(a$m, annotation_row = row, annotation_colors = colours, cluster_cols = FALSE)
  pathway <- ph_steps(ph_track(p, "Pathway"))
  drawn <- row[rownames(a$m)[p$tree_row$order], "Pathway"]
  expect_identical(pathway$label, drawn)
  expect_identical(pathway$y, as.numeric(match(drawn, c("C", "B", "A"))))
  expect_true(anyNA(drawn))

  # A numeric track in the caller's colours -- two, which the legend's ramp
  # of four does not repeat -- is checked against those colours.
  p <- ph_draw(
    a$m, annotation_col = a$col[, "Dose", drop = FALSE],
    annotation_colors = list(Dose = c("white", "firebrick")), cluster_rows = FALSE
  )
  expect_no_message(dose <- ph_track(p, "Dose"), class = "maidr_pheatmap_annotations")
  expect_identical(as.vector(ph_points(dose)), a$col[colnames(a$m)[p$tree_col$order], "Dose"])
})

test_that("a missing level serialises as a hole", {
  skip_extended_windows_cran_render()
  a <- ph_annotations()
  row <- data.frame(Pathway = c("A", "B"), row.names = c("gene1", "gene2"))
  p <- ph_draw(a$m, annotation_row = row, cluster_rows = FALSE, cluster_cols = FALSE)
  file <- withr::local_tempfile(fileext = ".html")
  save_html(p, file = file)
  html <- gsub("&quot;", "\"", paste(readLines(file, warn = FALSE), collapse = "\n"), fixed = TRUE)
  expect_match(html, '{"x":"gene3","y":null}', fixed = TRUE)
  expect_match(html, '{"x":"gene1","y":1,"label":"A"}', fixed = TRUE)
})

test_that("each track's selectors name the one rect drawn for each value", {
  a <- ph_annotations()
  p <- ph_draw(a$m, annotation_col = a$col, annotation_row = a$row)
  orchestrator <- get_global_registry()$get_adapter_for_plot(p)$create_orchestrator(p)
  svg <- xml2::read_xml(paste(build_interactive_svg(orchestrator), collapse = "\n"))
  layers <- unlist(lapply(
    unlist(orchestrator$generate_maidr_data()$subplots, recursive = FALSE),
    `[[`, "layers"
  ), recursive = FALSE)

  for (side in c("row", "col")) {
    fill <- pheatmap_grob(p$gtable, paste0(side, "_annotation"))$gp$fill
    for (j in seq_len(ncol(fill))) {
      name <- colnames(fill)[j]
      layer <- layers[vapply(layers, function(l) identical(l$name, name), logical(1))][[1]]
      ids <- if (identical(layer$type, "step")) {
        # One selector; its matches, in document order, are the points.
        expect_length(layer$selectors, 1L)
        strsplit(layer$selectors[[1]], ", ", fixed = TRUE)[[1]]
      } else {
        expect_length(layer$selectors, 1L)
        unlist(layer$selectors[[1]])
      }
      expect_length(ids, nrow(fill))
      ids <- gsub("\\\\", "", sub("^#", "", ids))
      document <- xml2::xml_attr(xml2::xml_find_all(svg, "//*[@id]"), "id")
      expect_identical(order(match(ids, document)), seq_along(ids))
      for (i in seq_len(nrow(fill))) {
        cell <- xml2::xml_find_all(svg, sprintf("//*[@id='%s']", ids[[i]]))
        expect_length(cell, 1L)
        expected <- if (is.na(fill[i, j])) {
          "none"
        } else {
          rgb <- grDevices::col2rgb(fill[i, j])
          sprintf("rgb(%d,%d,%d)", rgb[1], rgb[2], rgb[3])
        }
        expect_identical(xml2::xml_attr(cell, "fill"), expected)
      }
    }
  }
})

test_that("rects not placed in drawn order are not selected", {
  skip_extended_windows_cran_render()
  a <- ph_annotations()
  p <- ph_draw(a$m, annotation_col = a$col)
  grob <- pheatmap_grob(p$gtable, "col_annotation")
  expect_true(pheatmap_track_cells_placed(grob, 5L, 2L, "col"))
  grob$x <- rev(grob$x)
  expect_false(pheatmap_track_cells_placed(grob, 5L, 2L, "col"))
  expect_false(pheatmap_track_cells_placed(grob, 4L, 2L, "col"))
})

test_that("drawn by pheatmap itself, a categorical track is read from its legend", {
  skip_extended_windows_cran_render()
  a <- ph_annotations()
  p <- ph_draw_direct(a$m, annotation_col = a$col, annotation_row = a$row)
  expect_null(attr(p, "maidr_annotations"))
  messages <- list()
  layers <- withCallingHandlers(
    suppressMessages(ph_layers(p), classes = "maidr_pheatmap_values"),
    maidr_pheatmap_annotations = function(m) {
      messages[[length(messages) + 1L]] <<- conditionMessage(m)
      invokeRestart("muffleMessage")
    }
  )
  # The numeric track's legend shows only a ramp and its range: left out.
  expect_length(messages, 1L)
  expect_match(messages[[1]], "column annotation 'Dose' cannot", fixed = TRUE)
  expect_identical(ph_track_names(layers), c("Group", "Pathway"))

  named <- function(name) layers[vapply(layers, function(l) identical(l$name, name), logical(1))][[1]]
  cols <- colnames(a$m)[p$tree_col$order]
  expect_identical(ph_steps(named("Group"))$label, as.character(a$col[cols, "Group"]))
  rows <- rownames(a$m)[p$tree_row$order]
  expect_identical(ph_steps(named("Pathway"))$label, a$row[rows, "Pathway"])

  # With no legend nothing says what a colour stands for.
  p <- ph_draw_direct(a$m, annotation_row = a$row, annotation_legend = FALSE)
  expect_message(
    suppressMessages(ph_layers(p), classes = "maidr_pheatmap_values"),
    "row annotation 'Pathway'", class = "maidr_pheatmap_annotations"
  )
})

test_that("kept annotations that do not match the colours are not trusted", {
  skip_extended_windows_cran_render()
  a <- ph_annotations()
  p <- ph_draw(a$m, annotation_col = a$col)
  kept <- attr(p, "maidr_annotations")
  kept$col$Dose <- rev(kept$col$Dose)
  kept$col$Group <- rev(kept$col$Group)
  attr(p, "maidr_annotations") <- kept
  expect_message(layers <- ph_layers(p), "'Dose'", class = "maidr_pheatmap_annotations")
  expect_identical(ph_track_names(layers), "Group")
  # The categorical track is still read exactly, from its legend.
  cols <- colnames(a$m)[p$tree_col$order]
  group <- layers[vapply(layers, function(l) identical(l$name, "Group"), logical(1))][[1]]
  expect_identical(ph_steps(group)$label, as.character(a$col[cols, "Group"]))
})

test_that("with kmeans_k a row track is read for the cluster centres", {
  skip_extended_windows_cran_render()
  a <- ph_annotations()
  set.seed(1)
  m <- matrix(rnorm(40), 8, 5, dimnames = list(paste0("gene", 1:8), colnames(a$m)))
  # pheatmap matches annotation_row to the centres' row names, the cluster
  # numbers; a data frame of the input's rows matches none, and pheatmap
  # stops.
  row <- data.frame(Size = c(10, 20, 30), row.names = c("1", "2", "3"))
  set.seed(2)
  p <- ph_draw(m, kmeans_k = 3, annotation_row = row, annotation_col = a$col)
  expect_no_message(layers <- ph_layers(p), class = "maidr_pheatmap_annotations")
  size <- ph_track(p, "Size")
  expect_identical(size$data$x, ph_layer(p)$data$y)
  expect_identical(as.vector(ph_points(size)), row[as.character(p$tree_row$order), "Size"])
  cols <- colnames(m)[p$tree_col$order]
  expect_identical(as.vector(ph_points(ph_track(p, "Dose"))), a$col[cols, "Dose"])
})

test_that("the older annotation argument is read as annotation_col", {
  skip_extended_windows_cran_render()
  a <- ph_annotations()
  p <- ph_draw(a$m, annotation = a$col, cluster_cols = FALSE)
  expect_identical(as.vector(ph_points(ph_track(p, "Dose"))), a$col$Dose)
})

test_that("save_html() writes the annotation tracks", {
  skip_extended_windows_cran_render()
  a <- ph_annotations()
  file <- withr::local_tempfile(fileext = ".html")
  save_html(ph_draw(a$m, annotation_col = a$col, annotation_row = a$row), file = file)
  html <- paste(readLines(file, warn = FALSE), collapse = "\n")
  expect_match(html, "&quot;name&quot;:&quot;Pathway&quot;", fixed = TRUE)
  expect_match(html, "&quot;type&quot;:&quot;step&quot;", fixed = TRUE)
  expect_match(html, "id=\"maidr-pheatmap-col-annotation.1.10\"", fixed = TRUE)
  expect_match(html, "id=\"maidr-pheatmap-row-annotation.1.4\"", fixed = TRUE)
})
