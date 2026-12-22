# Explore an LDAvis topic browser with MAIDR

LDAvis, which
[`stm::toLDAvis()`](https://rdrr.io/pkg/stm/man/toLDAvis.html) opens,
draws its topic browser in the web page itself: a map of the topics and,
for the topic pointed at, its most relevant terms. This draws the same
views from the same data, all on one page, each under a heading. Tab to
a chart to explore it with the MAIDR keyboard commands.

## Usage

``` r
maidr_ldavis(json, topics = NULL, lambda = 1, use_cdn = FALSE)
```

## Arguments

- json:

  The browser's data: what
  [`stm::toLDAvisJson()`](https://rdrr.io/pkg/stm/man/toLDAvisJson.html)
  or
  [`LDAvis::createJSON()`](https://rdrr.io/pkg/LDAvis/man/createJSON.html)
  returns.

- topics:

  The topics to draw the terms of, by the numbers LDAvis gives them.
  Defaults to every topic.

- lambda:

  The weight of a term's probability in a topic, from 0 to 1, against
  its lift, in ranking the terms by relevance: LDAvis's slider, which
  starts at 1.

- use_cdn:

  Use the MAIDR script from the CDN as in
  [`maidr_htmlwidget()`](https://r.maidr.ai/reference/maidr_htmlwidget.md).
  Defaults to the bundled script.

## Value

A browsable HTML object. Print it to view the charts or save the page
and its dependencies with
[`htmltools::save_html()`](https://rstudio.github.io/htmltools/reference/save_html.html).

## Details

The page holds:

- the intertopic distance map: a point per topic, with the percentage of
  tokens it accounts for;

- the most salient terms overall, by their frequency;

- for each topic, its most relevant terms, with the frequency of each
  overall and its estimated frequency within the topic.

LDAvis numbers the topics from the most frequent down, so its topic 1
may be another topic of the model. Where the numbers differ, both are
given.

## See also

[stm-charts](https://r.maidr.ai/reference/stm-charts.md) for the charts
stm draws in R.

## Examples

``` r
if (FALSE) { # \dontrun{
library(stm)
fit <- stm(poliblog5k.docs, poliblog5k.voc, K = 5, max.em.its = 2)
maidr_ldavis(toLDAvisJson(fit, poliblog5k.docs))
} # }
```
