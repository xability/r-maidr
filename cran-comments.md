## Resubmission of maidr 0.6.0

The incoming Windows R-devel pretest archived the previous submission for the
overall check time (15 minutes versus 10 minutes). Its testthat.R phase
took 511 seconds. Debian and the individual check summaries reported OK.

This revision keeps a measured set of quick unit tests and representative
end-to-end checks on CRAN Windows, while the larger combinations still run
with NOT_CRAN=true in GitHub Actions and developer checks. Linux's existing
CRAN selection and the package's runtime code are unchanged.

## Update to maidr 0.6.0

This is an update to 0.5.0. Changes include native code for SVG and payload
processing, improved in-document rendering for R Markdown and Quarto, additional
chart support, and an updated bundled MAIDR JavaScript library (5.1.0).

This release changes the license from GPL (>= 3) to MIT + file LICENSE.
The repository records the relicensing in pull request #433 and documents
the provenance of bundled assets in inst/COPYRIGHTS. The maintainer is unchanged.

GitHub Actions passed on the underlying source commit, including the R-release
checks on Linux, Windows, and macOS and R-oldrel-1 on Linux. The submitted
source package will be checked separately with the release version.
