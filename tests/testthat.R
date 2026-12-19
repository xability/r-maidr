library(testthat)
library(maidr)

results <- test_check("maidr")
# Diagnostic only: keep test selection and failure behavior unchanged.
if (identical(Sys.getenv("NOT_CRAN"), "false")) {
  timings <- as.data.frame(results)
  if (nrow(timings)) {
    files <- sort(tapply(timings$real, timings$file, sum, na.rm = TRUE), decreasing = TRUE)
    for (file in names(files)) {
      cat(sprintf("MAIDR_PROFILE %.3f %s\n", files[[file]], file))
    }
  }
}
