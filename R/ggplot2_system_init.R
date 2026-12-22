#' ggplot2 System Initialization
#'
#' Initialize and register the ggplot2 system with the global registry.
#' This function sets up the ggplot2 adapter and processor factory.
#'
#' @keywords internal
#' @return NULL (invisible)

initialize_ggplot2_system <- function() {
  registry <- get_global_registry()

  if (registry$is_system_registered("ggplot2")) {
    return(invisible(NULL))
  }

  ggplot2_adapter <- Ggplot2Adapter$new()

  ggplot2_factory <- Ggplot2ProcessorFactory$new()

  # Register the system
  registry$register_system("ggplot2", ggplot2_adapter, ggplot2_factory)

  invisible(NULL)
}

# Hook run when quantmod is loaded after maidr, so maidr can wrap quantmod's
# HIGH-level chartSeries() and record candlestick calls. Named (not anonymous)
# so .onUnload can remove exactly this hook on unload.
.maidr_quantmod_onload_hook <- function(...) {
  tryCatch(wrap_function("chartSeries"), error = function(e) NULL)
}

#' The Suggests packages whose plotting entry point maidr wraps
#'
#' Named by package, valued by the function. Each is wrapped into maidr's
#' own namespace when the package loads (the `onLoad` hooks below), so a
#' bare call reaches the wrapper only while `package:maidr` sits ahead of
#' the package on the search path. Attached after maidr, the package masks
#' the wrapper and its calls go unrecorded; see [package_masks_maidr()].
#'
#' @keywords internal
WRAPPED_SUGGESTS <- c(
  quantmod = "chartSeries",
  vioplot = "vioplot",
  wordcloud = "wordcloud"
)

#' The Suggests packages whose S4 `plot()` generic masks maidr's wrapper
#'
#' ROCR exports an S4 generic for `plot()` (`exportMethods(plot)` in its
#' NAMESPACE, ROCR 1.0.11) so that `plot()` of a `performance` object draws
#' its curve. Attached after maidr, that generic sits ahead of maidr's
#' `plot()` wrapper on the search path, and every bare `plot()` -- of a
#' `performance` object or of anything else, since the generic's default is
#' base `plot()` -- goes around the wrapper unrecorded. Measured:
#' `library(maidr); library(ROCR); plot(1:10); save_html()` stopped with
#' "No Base R plots detected". Attached before maidr, maidr's wrapper is
#' found first and hands a `performance` object on to the S3 method ROCR
#' also registers (`S3method(plot, performance)`), so the call is recorded.
#'
#' Named by package, valued by the function it masks, as [WRAPPED_SUGGESTS]
#' is; maidr wraps nothing of these packages, so they are kept apart from it.
#'
#' @keywords internal
PLOT_MASKING_SUGGESTS <- c(ROCR = "plot")

#' The Suggests packages maidr exports recording copies of functions of
#'
#' Named by package, valued by one of the functions, for the advice to name.
#' Attached after maidr, stm masks maidr's copies of `topicQuality()` and the
#' rest (`STM_FUNCTIONS`), but not `plot()`, which draws most of its charts.
#'
#' @keywords internal
COPIED_SUGGESTS <- c(stm = "topicQuality")

#' Is a package attached ahead of maidr on the search path?
#'
#' `library(quantmod)` after `library(maidr)` puts `package:quantmod` in
#' front of `package:maidr`, so an unqualified `chartSeries()` binds to
#' quantmod's own function and maidr's recording wrapper is never entered.
#' `library(vioplot)` and `library(wordcloud)` after maidr do the same to
#' `vioplot()` and `wordcloud()`: the "No Base R plots detected" error that
#' follows a bare call to either was measured with maidr 0.5.0 (#320).
#'
#' maidr deliberately does not reach into another package's namespace to
#' win this race: overwriting a foreign package's binding would also
#' redirect the package's *internal* calls through maidr's `...`-forwarding
#' wrapper, which for quantmod corrupts the `match.call(expand.dots = TRUE)`
#' it relies on. maidr reports the condition instead.
#'
#' @param package Name of the package, as in [WRAPPED_SUGGESTS],
#'   [PLOT_MASKING_SUGGESTS] or [COPIED_SUGGESTS].
#' @return `TRUE` when both packages are attached and `package` comes first.
#' @keywords internal
package_masks_maidr <- function(package) {
  path <- search()
  package_pos <- match(paste0("package:", package), path, nomatch = 0L)
  maidr_pos <- match("package:maidr", path, nomatch = 0L)
  package_pos > 0L && maidr_pos > 0L && package_pos < maidr_pos
}

#' Is quantmod attached ahead of maidr on the search path?
#'
#' [package_masks_maidr()] for quantmod, the first package this was noticed
#' with (#97).
#'
#' @return `TRUE` when both packages are attached and quantmod comes first.
#' @keywords internal
quantmod_masks_maidr <- function() {
  package_masks_maidr("quantmod")
}

#' The wrapped Suggests packages attached ahead of maidr right now
#'
#' @return Package names, in [WRAPPED_SUGGESTS] order; empty when none masks.
#' @keywords internal
packages_masking_maidr <- function() {
  packages <- c(
    names(WRAPPED_SUGGESTS), names(PLOT_MASKING_SUGGESTS), names(COPIED_SUGGESTS)
  )
  packages[vapply(packages, package_masks_maidr, logical(1))]
}

#' Advice shown when an attached package masks one of maidr's wrappers
#'
#' Shared by `.onAttach`, the attach hooks and the "No Base R plots
#' detected" errors so the wording stays in one place.
#'
#' @param package Name of the package, as in [WRAPPED_SUGGESTS],
#'   [PLOT_MASKING_SUGGESTS] or [COPIED_SUGGESTS].
#' @return A single advice string.
#' @keywords internal
mask_advice <- function(package) {
  if (package %in% names(PLOT_MASKING_SUGGESTS)) {
    return(paste0(
      "'", package, "' is attached ahead of 'maidr' on the search path, and ",
      "its plot() generic masks maidr's, so no bare plot() call is recorded, ",
      "whatever it draws. Attach '", package, "' before 'maidr', or call ",
      "maidr::plot() explicitly."
    ))
  }
  if (package %in% names(COPIED_SUGGESTS)) {
    return(paste0(
      "'", package, "' is attached ahead of 'maidr' on the search path, so its ",
      "own ", paste0(STM_FUNCTIONS, "()", collapse = ", "), " are called and ",
      "not recorded; plot() is. Attach '", package, "' before 'maidr', or call ",
      "maidr::", COPIED_SUGGESTS[[package]], "() explicitly."
    ))
  }
  fn <- WRAPPED_SUGGESTS[[package]]
  paste0(
    "'", package, "' is attached ahead of 'maidr' on the search path, so a ",
    "bare ", fn, "() call goes straight to ", package, " and is not ",
    "recorded. Attach '", package, "' before 'maidr', or call maidr::", fn,
    "() explicitly."
  )
}

#' Advice shown when quantmod masks maidr's chartSeries() wrapper
#'
#' [mask_advice()] for quantmod.
#'
#' @return A single advice string.
#' @keywords internal
quantmod_mask_advice <- function() {
  mask_advice("quantmod")
}

#' Message for show()/save_html()/maidr_widget() with nothing recorded
#'
#' Names every masking case that applies: the bare "create a plot first"
#' wording is actively misleading there, because the user *did* draw a
#' chart - it just went to the other package unrecorded.
#'
#' @return The error message string.
#' @keywords internal
no_base_r_plots_message <- function() {
  message_text <- paste0(
    "No Base R plots detected. Please create a plot first ",
    "(e.g., barplot(), plot())."
  )

  for (package in packages_masking_maidr()) {
    message_text <- paste0(message_text, "\n", mask_advice(package))
  }

  message_text
}

#' Say, as a package is attached, that it now masks a maidr wrapper
#'
#' Run from the attach hooks below. By then the package sits ahead of maidr
#' on the search path, so this is the moment to tell the user that bare
#' calls to its entry point will no longer be recorded. Silent when the
#' package does not mask, and under `maidr.startup_message = FALSE`.
#'
#' @param package Name of the package, as in [WRAPPED_SUGGESTS],
#'   [PLOT_MASKING_SUGGESTS] or [COPIED_SUGGESTS].
#' @keywords internal
announce_masking <- function(package) {
  tryCatch(
    {
      announce <- package_masks_maidr(package) &&
        isTRUE(getOption("maidr.startup_message", TRUE))
      if (announce) {
        packageStartupMessage("maidr: ", mask_advice(package))
      }
    },
    error = function(e) NULL
  )
  invisible(NULL)
}

# The attach hooks, one per wrapped package. Named (not anonymous) so
# .onUnload can remove exactly these hooks on unload.
.maidr_quantmod_attach_hook <- function(...) {
  announce_masking("quantmod")
}

.maidr_vioplot_attach_hook <- function(...) {
  announce_masking("vioplot")
}

.maidr_wordcloud_attach_hook <- function(...) {
  announce_masking("wordcloud")
}

.maidr_rocr_attach_hook <- function(...) {
  announce_masking("ROCR")
}

.maidr_stm_attach_hook <- function(...) {
  announce_masking("stm")
}

#' Wrap vioplot's entry point once its namespace is available
#'
#' vioplot is in Suggests, so if it loads after maidr its `vioplot()` has not
#' been wrapped yet and user calls would go unrecorded. Same shape as the
#' quantmod hook above, and registered beside it in `.onLoad`.
#'
#' @keywords internal
.maidr_vioplot_onload_hook <- function(...) {
  tryCatch(wrap_function("vioplot"), error = function(e) NULL)
}

#' Wrap wordcloud's entry point once its namespace is available
#'
#' Same shape and same reason as the vioplot hook above: `wordcloud` is in
#' Suggests, so a call made after a late `library(wordcloud)` would otherwise
#' go unrecorded entirely.
#'
#' @keywords internal
.maidr_wordcloud_onload_hook <- function(...) {
  tryCatch(wrap_function("wordcloud"), error = function(e) NULL)
}

# Auto-initialize systems when package is loaded
.onLoad <- function(libname, pkgname) {
  # Before anything here can load systemfonts: see the function.
  tryCatch(
    maidr_webr_load_xml2_first(),
    error = function(e) {
      warning("Failed to load xml2 under webR: ", e$message)
    }
  )

  # Set default options (respects user's .Rprofile settings)
  initialize_maidr_options()

  tryCatch(
    {
      initialize_ggplot2_system()
    },
    error = function(e) {
      warning("Failed to initialize ggplot2 system: ", e$message)
    }
  )

  # Before Base R: the Base R adapter used to claim any object while the
  # device held a recorded call, and it still claims a NULL plot that way.
  tryCatch(
    {
      initialize_lattice_system()
    },
    error = function(e) {
      warning("Failed to initialize lattice system: ", e$message)
    }
  )

  tryCatch(
    initialize_pheatmap_system(),
    error = function(e) {
      warning("Failed to initialize pheatmap system: ", e$message)
    }
  )

  tryCatch(
    initialize_complexheatmap_system(),
    error = function(e) {
      warning("Failed to initialize ComplexHeatmap system: ", e$message)
    }
  )

  tryCatch(
    {
      initialize_base_r_system()
    },
    error = function(e) {
      warning("Failed to initialize Base R system: ", e$message)
    }
  )

  # Install Base R wrappers (always, so exports exist).
  # Whether they intercept or pass through is controlled by
  # is_patching_enabled() which checks the runtime options.
  tryCatch(
    {
      initialize_base_r_patching()
    },
    error = function(e) {
      warning("Failed to initialize Base R patching: ", e$message)
    }
  )

  # The page R draws each recorded call on, so that a Base R chart is the
  # page R's device shows (see base_r_page_tracking.R).
  tryCatch(set_base_r_page_hook(), error = function(e) NULL)

  # Register custom print.ggplot method for interactive auto-display
  tryCatch(
    {
      register_ggplot2_print_method()
    },
    error = function(e) {
      # Not critical - ggplot2 may not be installed
      NULL
    }
  )

  # Printing a trellis object opens it in the viewer through lattice's own
  # print hook, set once lattice's namespace is loaded -- now, or when it is.
  tryCatch(
    .maidr_lattice_onload_hook(),
    error = function(e) NULL
  )
  tryCatch(
    setHook(
      packageEvent("lattice", "onLoad"),
      .maidr_lattice_onload_hook
    ),
    error = function(e) NULL
  )

  # Late-binding wrapper installation for optional Suggests packages.
  # quantmod is in Suggests; if it is loaded AFTER maidr we still need
  # to wrap its HIGH-level chartSeries() so user calls get recorded.
  tryCatch(
    setHook(
      packageEvent("quantmod", "onLoad"),
      .maidr_quantmod_onload_hook
    ),
    error = function(e) NULL
  )

  # Attaching quantmod after maidr masks maidr's chartSeries() wrapper.
  # maidr cannot win that race without patching quantmod's own bindings,
  # so it says so out loud instead of failing silently at export time.
  tryCatch(
    setHook(
      packageEvent("quantmod", "attach"),
      .maidr_quantmod_attach_hook
    ),
    error = function(e) NULL
  )

  # vioplot and wordcloud are in Suggests for the same reason and need the
  # same late binding, and attaching either after maidr masks its wrapper
  # on the search path exactly as quantmod does (#320), so each gets the
  # same attach hook.
  for (package in c("vioplot", "wordcloud")) {
    tryCatch(
      setHook(
        packageEvent(package, "onLoad"),
        get(paste0(".maidr_", package, "_onload_hook"), envir = asNamespace("maidr"))
      ),
      error = function(e) NULL
    )
    tryCatch(
      setHook(
        packageEvent(package, "attach"),
        get(paste0(".maidr_", package, "_attach_hook"), envir = asNamespace("maidr"))
      ),
      error = function(e) NULL
    )
  }

  # ROCR's S4 plot() generic masks maidr's plot() wrapper when ROCR is
  # attached after maidr (`PLOT_MASKING_SUGGESTS`); said as it happens.
  tryCatch(
    setHook(packageEvent("ROCR", "attach"), .maidr_rocr_attach_hook),
    error = function(e) NULL
  )

  # stm attached after maidr masks maidr's copies of its functions
  # (`COPIED_SUGGESTS`); said as it happens.
  tryCatch(
    setHook(packageEvent("stm", "attach"), .maidr_stm_attach_hook),
    error = function(e) NULL
  )

  # pheatmap attached after maidr masks maidr's pheatmap(), which keeps the
  # matrix a chart was drawn from; said as it happens.
  tryCatch(
    setHook(packageEvent("pheatmap", "attach"), .maidr_pheatmap_attach_hook),
    error = function(e) NULL
  )

  # A document's own library(maidr): installed into the running knit now.
  # A later render in this session, which loads nothing, installs it from the
  # first plot it draws instead (see ensure_knitr_integration()).
  if (isTRUE(getOption("knitr.in.progress"))) {
    tryCatch(
      ensure_knitr_integration(),
      error = function(e) {
        warning(
          "maidr could not set up its knitr hooks: ", conditionMessage(e),
          call. = FALSE
        )
      }
    )
  }
}

# Remove the quantmod onLoad hook installed in .onLoad so the package unloads
# cleanly without leaving global session state behind (CRAN policy).
.onUnload <- function(libpath) {
  drop_hook <- function(event, fn, package = "quantmod") {
    tryCatch(
      {
        ev <- packageEvent(package, event)
        hooks <- getHook(ev)
        if (length(hooks)) {
          keep <- !vapply(hooks, identical, logical(1), fn)
          setHook(ev, hooks[keep], action = "replace")
        }
      },
      error = function(e) NULL
    )
  }

  drop_hook("onLoad", .maidr_quantmod_onload_hook)
  drop_hook("attach", .maidr_quantmod_attach_hook)
  drop_hook("onLoad", .maidr_vioplot_onload_hook, package = "vioplot")
  drop_hook("attach", .maidr_vioplot_attach_hook, package = "vioplot")
  drop_hook("onLoad", .maidr_wordcloud_onload_hook, package = "wordcloud")
  drop_hook("attach", .maidr_wordcloud_attach_hook, package = "wordcloud")
  drop_hook("onLoad", .maidr_lattice_onload_hook, package = "lattice")
  drop_hook("attach", .maidr_rocr_attach_hook, package = "ROCR")
  drop_hook("attach", .maidr_stm_attach_hook, package = "stm")
  drop_hook("attach", .maidr_pheatmap_attach_hook, package = "pheatmap")

  # lattice outlives maidr, and would otherwise keep printing through a
  # function from a namespace that is gone.
  tryCatch(restore_lattice_print_method(), error = function(e) NULL)

  # And R and grid would count pages, and markers report them, into it, and
  # a knit that stopped with an error would keep maidr's knitr hooks.
  tryCatch(remove_knit_page_hooks(), error = function(e) NULL)
  tryCatch(remove_base_r_page_hook(), error = function(e) NULL)
  if (identical(getOption("maidr.knit.replayed"), knit_page_replayed)) {
    options(maidr.knit.replayed = NULL)
  }
  if (isNamespaceLoaded("knitr")) {
    tryCatch(uninstall_knitr_integration(), error = function(e) NULL)
  }
}

# Show startup message when package is attached via library()
.onAttach <- function(libname, pkgname) {
  if (!isTRUE(getOption("maidr.startup_message", TRUE))) {
    return(invisible(NULL))
  }

  # Not in a document being knitted, where it would be printed into the page,
  # and where plots do not open the viewer it describes.
  if (!isTRUE(getOption("knitr.in.progress"))) {
    packageStartupMessage(
      "maidr ", utils::packageVersion(pkgname), " loaded\n",
      "- ggplot2 plots open in the maidr interactive viewer automatically\n",
      "- lattice plots open in it too when printed at the console\n",
      "- Base R plots are recorded; call show() to open the viewer\n",
      "- Use maidr_off() to disable interception\n",
      "- Use options(maidr.auto_show = FALSE) to disable permanently\n",
      "- See ?maidr_off for more details"
    )
  }

  # maidr is normally attached at position 2, ahead of anything loaded
  # earlier, so this only fires for an explicit library(maidr, pos = ...).
  # The common ordering problem - quantmod, vioplot or wordcloud attached
  # *after* maidr - is caught by their attach hooks instead.
  for (package in packages_masking_maidr()) {
    packageStartupMessage("maidr: ", mask_advice(package))
  }
}
