library(testthat)
library(maidr)

results <- test_check("maidr")
checks <- as.data.frame(results)
target <- checks[checks$file == "test-base-r-step-layer-processor.R" &
  checks$test == "A positionally supplied type = 's' reaches the payload as step", ]
stopifnot(nrow(target) == 1L, !target$skipped, !target$error,
  target$failed == 0L, target$passed == 6L)
cat("MAIDR_POSITIONAL_STEP_FULL_SUITE: 6 assertions passed\n")
