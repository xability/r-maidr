#' Explore an LDAvis topic browser with MAIDR
#'
#' LDAvis, which `stm::toLDAvis()` opens, draws its topic browser in the web
#' page itself: a map of the topics and, for the topic pointed at, its most
#' relevant terms. This draws the same views from the same data, all on one
#' page, each under a heading. Tab to a chart to explore it with the MAIDR
#' keyboard commands.
#'
#' @param json The browser's data: what `stm::toLDAvisJson()` or
#'   `LDAvis::createJSON()` returns.
#' @param topics The topics to draw the terms of, by the numbers LDAvis gives
#'   them. Defaults to every topic.
#' @param lambda The weight of a term's probability in a topic, from 0 to 1,
#'   against its lift, in ranking the terms by relevance: LDAvis's slider,
#'   which starts at 1.
#' @param use_cdn Use the MAIDR script from the CDN as in [maidr_htmlwidget()].
#'   Defaults to the bundled script.
#' @details
#' The page holds:
#'
#' - the intertopic distance map: a point per topic, with the percentage of
#'   tokens it accounts for;
#' - the most salient terms overall, by their frequency;
#' - for each topic, its most relevant terms, with the frequency of each
#'   overall and its estimated frequency within the topic.
#'
#' LDAvis numbers the topics from the most frequent down, so its topic 1 may
#' be another topic of the model. Where the numbers differ, both are given.
#' @return A browsable HTML object. Print it to view the charts or save
#'   the page and its dependencies with [htmltools::save_html()].
#' @seealso [stm-charts] for the charts stm draws in R.
#' @examples
#' \dontrun{
#' library(stm)
#' fit <- stm(poliblog5k.docs, poliblog5k.voc, K = 5, max.em.its = 2)
#' maidr_ldavis(toLDAvisJson(fit, poliblog5k.docs))
#' }
#' @export
maidr_ldavis <- function(json, topics = NULL, lambda = 1, use_cdn = FALSE) {
  if (!is.logical(use_cdn) || length(use_cdn) != 1L || is.na(use_cdn)) {
    stop("`use_cdn` must be TRUE or FALSE.", call. = FALSE)
  }
  if (!is.numeric(lambda) || length(lambda) != 1L || !isTRUE(lambda >= 0 && lambda <= 1)) {
    stop("`lambda` must be a number from 0 to 1.", call. = FALSE)
  }
  vis <- ldavis_data(json)
  known <- vis$map$topics
  topics <- topics %||% known
  if (!all(topics %in% known)) {
    stop("`topics` must be among 1 to ", length(known), ".", call. = FALSE)
  }

  # The charts are drawn here for the page, not for the user's own device.
  old <- options(maidr.ggplot2 = FALSE, maidr.base_r = FALSE)
  on.exit(options(old), add = TRUE)
  device <- open_measuring_device()
  on.exit(grDevices::dev.off(device), add = TRUE)

  section <- function(title, svg) {
    htmltools::tags$section(htmltools::tags$h2(title), biblio_inline(svg, title))
  }
  charts <- c(
    list(section("Intertopic distance map", ldavis_map(vis, "Intertopic distance map"))),
    lapply(c(0, topics), function(topic) {
      title <- if (topic == 0) {
        "Most salient terms"
      } else {
        paste("Most relevant terms for", ldavis_topic_name(vis, topic))
      }
      plot <- ldavis_terms(vis, topic, lambda, title)
      section(title, create_maidr_html(plot, shiny = TRUE, use_cdn = use_cdn))
    })
  )
  page <- htmltools::tagList(charts)
  deps <- c(maidr_html_dependencies(use_cdn), list(maidr_knitr_dependency()))
  htmltools::browsable(htmltools::attachDependencies(page, deps))
}

#' The topics and terms an LDAvis JSON holds
#' @param json The JSON
#' @return A list: `map` and `terms`, data frames; `n`, how many terms a
#'   chart shows; `order`, the model's number of each topic; and the titles
#'   of the map's axes
#' @keywords internal
#' @noRd
ldavis_data <- function(json) {
  held <- tryCatch(jsonlite::fromJSON(json), error = function(e) NULL)
  map <- c("x", "y", "topics", "Freq")
  terms <- c("Term", "Category", "Freq", "Total", "logprob", "loglift")
  if (!is.list(held) || !all(map %in% names(held$mdsDat)) ||
        !all(terms %in% names(held$tinfo))) {
    stop(
      "`json` must be the JSON stm::toLDAvisJson() or LDAvis::createJSON() returns.",
      call. = FALSE
    )
  }
  list(
    map = as.data.frame(held$mdsDat[map]),
    terms = as.data.frame(held$tinfo[terms]),
    n = held$R,
    order = held$topic.order,
    x = held$plot.opts$xlab %||% "PC1",
    y = held$plot.opts$ylab %||% "PC2"
  )
}

#' A topic by LDAvis's number, and by the model's where it is another
#' @noRd
ldavis_topic_name <- function(vis, topic) {
  own <- vis$order[topic]
  name <- paste("topic", topic)
  if (length(own) == 1L && !is.na(own) && own != topic) {
    name <- paste0(name, " (topic ", own, " of the model)")
  }
  name
}

#' The map of the topics: a circle each, its area the topic's share
#' @noRd
ldavis_map <- function(vis, title) {
  map <- vis$map
  names <- vapply(map$topics, function(topic) ldavis_topic_name(vis, topic), character(1))
  layer <- biblio_points(
    map$x, map$y, vis$x, vis$y,
    label = sub("^t", "T", names), z = map$Freq, z_title = "Percent of tokens"
  )
  layer$selectors <- list("g#graphics-plot-1-symbols-circle-1\\.1 > circle")
  draw <- function() {
    # A circle stands clear of the frame, and of a map with one topic on it.
    room <- function(at) range(at) + c(-1, 1) * max(diff(range(at)) * 0.3, 0.01)
    graphics::symbols(
      map$x, map$y,
      circles = sqrt(map$Freq), inches = 0.4,
      xlim = room(map$x), ylim = room(map$y),
      xlab = vis$x, ylab = vis$y, main = title,
      bg = grDevices::adjustcolor("#1F77B4", 0.3), fg = "#1F77B4"
    )
    graphics::text(map$x, map$y, map$topics)
  }
  biblio_svg(draw, list(layer), title)
}

#' The bars of a topic's most relevant terms, or of the most salient ones
#' @importFrom rlang .data
#' @noRd
ldavis_terms <- function(vis, topic, lambda, title) {
  terms <- vis$terms
  terms <- terms[terms$Category == if (topic == 0) "Default" else paste0("Topic", topic), ]
  relevance <- lambda * terms$logprob + (1 - lambda) * terms$loglift
  terms <- utils::head(terms[order(relevance, decreasing = TRUE), ], vis$n)
  # A horizontal axis starts at the bottom, and the first term is on top.
  levels <- rev(terms$Term)
  overall <- "Overall term frequency"
  within <- "Estimated term frequency within the topic"
  bars <- data.frame(
    Term = factor(terms$Term, levels = levels),
    Frequency = terms$Total,
    Measure = factor(rep(overall, nrow(terms)), levels = c(overall, within))
  )
  if (topic != 0) {
    bars <- rbind(bars, transform(bars, Frequency = terms$Freq, Measure = within))
  }
  colours <- stats::setNames(c("#AEC7E8", "#D62728"), c(overall, within))
  mapping <- ggplot2::aes(x = .data[["Frequency"]], y = .data[["Term"]])
  plot <- ggplot2::ggplot(bars, mapping) +
    ggplot2::labs(title = title, x = "Frequency", y = "Term")
  if (topic == 0) {
    return(plot + ggplot2::geom_col(fill = "#1F77B4"))
  }
  plot +
    ggplot2::geom_col(ggplot2::aes(fill = .data[["Measure"]]), position = "dodge") +
    ggplot2::scale_fill_manual(name = "Measure", values = colours) +
    ggplot2::theme(legend.position = "bottom")
}
