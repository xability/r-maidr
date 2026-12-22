# The plotting helper still has the original cluster frequencies. ggplotly
# replaces them with the radii of log-scaled bubbles, which cannot be inverted
# without the scale. Keep the count with its own tooltip, including on maps
# made for a single period of thematic evolution.
biblioshiny_plotly <- function(convert) {
  force(convert)
  function(g, ...) {
    widget <- convert(g, ...)
    d <- g$data
    if (!is.data.frame(d)) return(widget)
    vertical <- intersect(c("rimpact", "rdensity"), names(d))
    if (length(vertical) == 1L && all(c("rcentrality", "freq") %in% names(d))) {
      count <- d$freq
      if (!is.numeric(count) || !all(is.finite(count) & count >= 0)) return(widget)
      for (i in seq_along(widget$x$data)) {
        trace <- widget$x$data[[i]]
        if (identical(trace$mode, "markers") && length(trace$text) == nrow(d) &&
            same_biblio_values(trace$x, d$rcentrality) &&
            same_biblio_values(trace$y, d[[vertical]])) {
          widget$x$data[[i]]$text <- paste0("Cluster frequency: ", count, "<br>", trace$text)
        }
      }
    }
    widget
  }
}

same_biblio_values <- function(x, y) {
  is.numeric(x) && is.numeric(y) && length(x) > 0L &&
    identical(as.numeric(x), as.numeric(y))
}
