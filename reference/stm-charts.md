# Draw the charts of the stm package accessibly

maidr reads every chart the stm package (Structural Topic Models) draws.
[`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) of its
objects is recorded as any other
[`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) call is:
draw the chart, then call
[`show()`](https://r.maidr.ai/reference/show.md) or
[`save_html()`](https://r.maidr.ai/reference/save_html.md). stm's charts
with a function of their own are drawn by the functions here, which take
the arguments of the stm function of the same name, draw what it draws
and return what it returns. With interception off
([`maidr_off()`](https://r.maidr.ai/reference/maidr_off.md)) they call
it and nothing more.

## Usage

``` r
plotQuote(...)

plotModels(...)

plotRemoved(...)

plotTopicLoess(...)

topicQuality(...)

topicLasso(...)

cloud(...)
```

## Arguments

- ...:

  The arguments of the stm function of the same name.

## Value

What the stm function returns.

## Details

stm is a suggested package. Attach it *before* maidr, so that a bare
`topicQuality()` or `cloud()` is maidr's; attached after it, call
`maidr::topicQuality()`.
[`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) is recorded
in either order. A call that names stm, as
[`stm::topicQuality()`](https://rdrr.io/pkg/stm/man/topicQuality.html),
is not recorded, nor is one of a
[`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) method by
its own name, as `plot.STM(fit)`: call `plot(fit)`.

What each chart is read as:

- [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) of an
  `stm` model: the expected topic proportions as horizontal bars;
  `type = "labels"` as the ranked words of each topic;
  `type = "perspectives"` as words placed by which topic uses them more;
  `type = "hist"` as a histogram per topic, with its median.

- [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) of an
  [`estimateEffect()`](https://rdrr.io/pkg/stm/man/estimateEffect.html):
  point estimates with their intervals; `method = "difference"` as a
  forest plot against zero; `method = "continuous"` as a line per topic
  with its interval, as `plotTopicLoess()` is.

- [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) of a
  [`searchK()`](https://rdrr.io/pkg/stm/man/searchK.html), and
  `plotRemoved()`: a line per panel.

- [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) of a
  [`topicCorr()`](https://rdrr.io/pkg/stm/man/topicCorr.html): a network
  of topics.

- [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) of a
  [`permutationTest()`](https://rdrr.io/pkg/stm/man/permutationTest.html):
  a forest plot of the effect in each model.

- [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) of a
  [`multiSTM()`](https://rdrr.io/pkg/stm/man/multiSTM.html): its
  histograms and scatter plots.

- `plotQuote()` and
  [`plot()`](https://r.maidr.ai/reference/base-r-wrappers.md) of a
  [`findThoughts()`](https://rdrr.io/pkg/stm/man/findThoughts.html):
  each passage, with its length.

- `plotModels()` and `topicQuality()`: a point per topic, by its
  semantic coherence and exclusivity.

- `topicLasso()`: a dot per term, by its effect.

- `cloud()`: the word cloud of a topic.

- [`toLDAvis()`](https://rdrr.io/pkg/stm/man/toLDAvis.html), which opens
  a page of its own: see
  [`maidr_ldavis()`](https://r.maidr.ai/reference/maidr_ldavis.md).

## `cloud()` and lattice

lattice also has a function named `cloud()`, a 3D scatter plot. Given a
formula or a matrix, maidr's `cloud()` calls lattice's.

## Examples

``` r
if (FALSE) { # \dontrun{
library(stm)
library(maidr)

prep <- estimateEffect(1:3 ~ treatment, gadarianFit, gadarian)
plot(prep, "treatment", method = "pointestimate")
show()

plot(gadarianFit, type = "perspectives", topics = c(1, 2))
show()

cloud(gadarianFit, topic = 1)
show()
} # }
```
