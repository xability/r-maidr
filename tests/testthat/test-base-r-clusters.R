# A Base R scatter coloured by a clustering, with no legend to name it.

skip_slow_file_on_cran()

cluster_page <- function(draw) {
  grDevices::pdf(NULL)
  device_id <- grDevices::dev.cur()
  clear_base_r_device(device_id)
  file <- tempfile(fileext = ".html")
  on.exit({
    clear_base_r_device(device_id)
    if (device_id %in% grDevices::dev.list()) grDevices::dev.off(device_id)
    unlink(file)
  })
  draw()
  suppressMessages(save_html(file = file))
  paste(readLines(file, warn = FALSE), collapse = "\n")
}
cluster_layers <- function(draw) layers_from(cluster_page(draw))
cluster_svg <- function(draw) {
  page <- cluster_page(draw)
  regmatches(page, gregexpr("<use[^>]*>", page))[[1]]
}
zgroups <- function(layer) vapply(layer$data, function(p) p$zGroup %||% NA_character_, "")
names_of <- function(layers) vapply(layers, function(l) l$name %||% "", "")

x <- c(1, 2, 1.5, 7, 8, 7.5, 1, 2)
y <- c(1, 1.2, 2, 1, 1.1, 2, 8, 9)
km <- list(cluster = c(1L, 1L, 1L, 2L, 2L, 2L, 3L, 3L), size = 1:8)

test_that("only what is called cluster is read, and nothing is run", {
  refs <- function(expr) vapply(cluster_references(expr), deparse, "")
  expect_equal(refs(quote(km$cluster)), "km$cluster")
  expect_equal(refs(quote(pal[km$cluster])), "km$cluster")
  expect_equal(refs(quote(factor(fit[["cluster_id"]]))), 'fit[["cluster_id"]]')
  expect_equal(refs(quote(pam1$clustering + 1)), "pam1$clustering")
  expect_length(cluster_references(quote(km$size)), 0)
  expect_length(cluster_references(quote(cluster_size)), 0)
  expect_length(cluster_references(quote(pam1$clustering_cost)), 0)
  expect_length(cluster_references(quote(cluster(x))), 0)
  expect_length(cluster_references(quote(kmeans(m, 3)$cluster)), 0)
  expect_length(cluster_references("cluster"), 0)
})

test_that("points coloured by km$cluster are named by their clusters", {
  skip_if_no_render()
  layers <- cluster_layers(function() plot(x, y, col = km$cluster))

  expect_equal(names_of(layers), c("All", "Cluster 1", "Cluster 2", "Cluster 3"))
  expect_equal(layers[[1]]$scatterGroups$label, "Cluster")
  expect_equal(zgroups(layers[[1]]), as.character(km$cluster))
})

test_that("a palette or an offset keeps the clusters' own numbers", {
  skip_if_no_render()
  pal <- c("red", "blue", "darkgreen")
  for (draw in list(
    function() plot(x, y, col = pal[km$cluster]),
    function() plot(x, y, col = km$cluster + 1),
    function() plot(x, y, pch = km$cluster)
  )) {
    expect_equal(zgroups(cluster_layers(draw)[[1]]), as.character(km$cluster))
  }
})

test_that("points() and a fill name their clusters too", {
  skip_if_no_render()
  layers <- cluster_layers(function() {
    plot(x, y, type = "n")
    points(x, y, col = km$cluster)
  })
  expect_equal(zgroups(layers[[1]]), as.character(km$cluster))
  layers <- cluster_layers(function() plot(x, y, pch = 21, bg = km$cluster))
  expect_equal(zgroups(layers[[1]]), as.character(km$cluster))
})

test_that("a formula's clusters follow its data and subset", {
  skip_if_no_render()
  d <- data.frame(x = x, y = y, cluster = km$cluster)
  layers <- cluster_layers(function() plot(y ~ x, data = d, col = cluster, subset = x != 2))
  expect_equal(zgroups(layers[[1]]), as.character(km$cluster[x != 2]))
})

test_that("a legend's names win over the clusters' numbers", {
  skip_if_no_render()
  layers <- cluster_layers(function() {
    plot(x, y, col = km$cluster)
    legend("top", legend = c("Low", "Mid", "High"), col = 1:3, pch = 1, title = "Cluster")
  })
  expect_equal(unlist(layers[[1]]$scatterGroups$levels), c("Low", "Mid", "High"))
})

test_that("dbscan's cluster 0 is noise", {
  skip_if_no_render()
  db <- structure(list(cluster = c(1L, 1L, 1L, 2L, 2L, 2L, 0L, 0L)), class = "dbscan")
  layers <- cluster_layers(function() plot(x, y, col = db$cluster + 1))
  expect_equal(unlist(layers[[1]]$scatterGroups$levels), c("1", "2", "Noise"))
  # A palette is looked through; a bare variable no longer says where it is from.
  layers <- cluster_layers(function() plot(x, y, pch = 19, col = c("grey", "red", "blue")[db$cluster + 1]))
  expect_equal(unlist(layers[[1]]$scatterGroups$levels), c("1", "2", "Noise"))
  cluster <- db$cluster
  layers <- cluster_layers(function() plot(x, y, pch = 19, col = cluster + 1))
  expect_equal(unlist(layers[[1]]$scatterGroups$levels), c("0", "1", "2"))
})

test_that("marks that do not follow the clusters are left alone", {
  skip_if_no_render()
  size <- c(1, 2, 1, 2, 1, 2, 1, 2)
  layers <- cluster_layers(function() plot(x, y, col = km$cluster * size))
  expect_length(layers, 1)
  expect_null(layers[[1]]$scatterGroups)
})

test_that("a factor colours the points by its codes, as R draws them", {
  skip_if_no_render()
  fills <- function(values) {
    marks <- cluster_svg(function() plot(1:4, 1:4, pch = 19, col = factor(values)))
    sub('.*fill="([^"]*)".*', "\\1", marks)
  }
  colours <- grDevices::col2rgb(grDevices::palette()[c(1, 2, 3, 1)])
  drawn <- sprintf("rgb(%d,%d,%d)", colours[1, ], colours[2, ], colours[3, ])
  # col2rgb() refuses a factor with a level "0", which R itself draws.
  expect_equal(fills(c(4, 6, 8, 4)), drawn)
  expect_equal(fills(c("a", "b", "c", "a")), drawn)
  expect_equal(fills(c(0, 1, 2, 0)), drawn)
})

test_that("factor(db$cluster) names the clusters and the noise", {
  skip_if_no_render()
  db <- structure(list(cluster = c(1L, 1L, 1L, 2L, 2L, 2L, 0L, 0L)), class = "dbscan")
  layers <- cluster_layers(function() plot(x, y, pch = 19, col = factor(db$cluster)))
  expect_equal(unlist(layers[[1]]$scatterGroups$levels), c("1", "2", "Noise"))
})
