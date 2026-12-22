#' Base R Function Patching System
#'
#' This module provides function patching capabilities for Base R plotting functions.
#' It intercepts Base R plotting calls and records them for processing by the MAIDR system.
#'
#' @keywords internal

# Package-private environment for function patching state
# Uses emptyenv() as parent to avoid polluting the global environment
.maidr_patching_env <- new.env(parent = emptyenv())
.maidr_patching_env$.saved_graphics_fns <- list()
.maidr_patching_env$.temp_device_file <- NULL
.maidr_patching_env$.temp_device_id <- NULL
.maidr_patching_env$.patching_active <- FALSE
.maidr_patching_env$.auto_show_callback_id <- NULL

# The random state the Base R call being recorded started from, noted by
# `ensure_maidr_device()` and taken by `log_plot_call_to_device()`.
.maidr_call_start <- new.env(parent = emptyenv())

#' Schedule auto-show after the current top-level expression completes
#'
#' Uses R's task callback mechanism. When a HIGH-level plot function is called,
#' this schedules `show()` to run after the expression finishes. If another
#' HIGH-level function is called in the same expression, the previous callback
#' is replaced (only one auto-show fires per expression).
#'
#' @keywords internal
schedule_auto_show <- function() {
  # Cancel any existing callback
  cancel_auto_show()

  # Register a one-shot task callback
  callback_id <- addTaskCallback(function(expr, value, ok, visible) {
    .maidr_patching_env$.auto_show_callback_id <- NULL
    tryCatch(
      maidr::show(plot = NULL),
      error = function(e) {
        # Silently ignore errors (e.g., if device was already closed)
        NULL
      }
    )
    # Return FALSE to remove the callback after it fires once
    FALSE
  }, name = "maidr_auto_show")

  .maidr_patching_env$.auto_show_callback_id <- callback_id

  invisible(NULL)
}

#' Cancel a pending auto-show callback
#'
#' Removes by NAME rather than by the index `addTaskCallback()` returned:
#' that index is a position in R's callback list, and any other package
#' adding or removing a callback in the meantime shifts it. Removing a
#' stale index silently deletes an unrelated package's callback.
#'
#' @keywords internal
cancel_auto_show <- function() {
  if (!is.null(.maidr_patching_env$.auto_show_callback_id)) {
    tryCatch(
      removeTaskCallback("maidr_auto_show"),
      error = function(e) NULL
    )
    .maidr_patching_env$.auto_show_callback_id <- NULL
  }
  invisible(NULL)
}

#' Check if Base R patching is currently active
#'
#' Wrappers are installed once during .onLoad and remain in the namespace.
#' This flag controls whether they record calls or act as pass-through.
#'
#' @return TRUE if patching is active
#' @keywords internal
is_patching_enabled <- function() {
  isTRUE(.maidr_patching_env$.patching_active) && is_base_r_enabled()
}

#' Open a temporary device to suppress default graphics window
#'
#' Called by wrappers when no device is open to prevent R from
#' opening the default interactive graphics device.
#'
#' @return The device ID of the temp device
#' @keywords internal
open_maidr_temp_device <- function() {
  existing_id <- .maidr_patching_env$.temp_device_id
  if (!is.null(existing_id)) {
    open_devices <- grDevices::dev.list()
    if (existing_id %in% open_devices) {
      # Reuse the existing temp device instead of opening a duplicate
      if (grDevices::dev.cur() != existing_id) {
        grDevices::dev.set(existing_id)
      }
      return(existing_id)
    }
    # The tracked device was closed externally (e.g. dev.off()); its ID may
    # be recycled by an unrelated device later, so drop the stale tracking
    # and clean up the leaked temp file before opening a fresh device.
    if (!is.null(.maidr_patching_env$.temp_device_file)) {
      tryCatch(
        unlink(.maidr_patching_env$.temp_device_file),
        error = function(e) NULL
      )
    }
    .maidr_patching_env$.temp_device_file <- NULL
    .maidr_patching_env$.temp_device_id <- NULL
  }

  temp_file <- tempfile(fileext = ".pdf")
  # Nothing drawn here reaches the chart: the recorded calls are drawn again
  # on a page of the chart's own size when it is made (see
  # `base_r_drawing_grob()`), so this page is opened at maidr's default size.
  grDevices::pdf(temp_file, width = 7, height = 5)
  device_id <- grDevices::dev.cur()
  # A device just opened has drawn nothing. What is kept under its number
  # was recorded on a device that had it before, such as the last chunk of
  # a knit that stopped with an error.
  clear_device_storage(device_id)

  .maidr_patching_env$.temp_device_file <- temp_file
  .maidr_patching_env$.temp_device_id <- device_id

  device_id
}

#' Check if the current device is the MAIDR temp device
#'
#' @return TRUE if current device is the temp device
#' @keywords internal
is_maidr_temp_device <- function() {
  current_dev <- grDevices::dev.cur()
  !is.null(.maidr_patching_env$.temp_device_id) &&
    current_dev == .maidr_patching_env$.temp_device_id
}

#' Close and clean up the MAIDR temp device
#'
#' @return NULL (invisible)
#' @keywords internal
close_maidr_temp_device <- function() {
  if (!is.null(.maidr_patching_env$.temp_device_id)) {
    tryCatch(
      {
        open_devices <- grDevices::dev.list()
        temp_id <- .maidr_patching_env$.temp_device_id
        if (temp_id %in% open_devices) {
          # Only close the device if it is still a pdf device: after an
          # external dev.off() the ID can be recycled by a user device,
          # which we must not close.
          device_name <- names(open_devices)[match(temp_id, open_devices)]
          if (identical(device_name, "pdf")) {
            grDevices::dev.off(temp_id)
          }
        }
      },
      error = function(e) NULL
    )
  }

  if (!is.null(.maidr_patching_env$.temp_device_file)) {
    tryCatch(
      unlink(.maidr_patching_env$.temp_device_file),
      error = function(e) NULL
    )
  }

  .maidr_patching_env$.temp_device_file <- NULL
  .maidr_patching_env$.temp_device_id <- NULL

  invisible(NULL)
}

#' Ensure a device is open before plotting (suppress default window)
#'
#' @return The current device ID after ensuring one is open
#' @keywords internal
ensure_maidr_device <- function() {
  # Every recording wrapper calls this before it draws: in a knit, the call's
  # marker tells from the page count whether it drew several pages, and the
  # call is drawn again from the random state it starts from.
  note_knit_call_start()
  # The page the call draws on is counted (see base_r_page_tracking.R),
  # even where something took out the hook `.onLoad()` set.
  set_base_r_page_hook()
  note_call_random_state()
  if (grDevices::dev.cur() == 1) {
    # No device open - create temp PDF to prevent default window
    open_maidr_temp_device()
  }
  # And the panel and number of the plot it starts (`end_base_r_call()`),
  # known by the wrapper's frame, which `log_plot_call_to_device()` is
  # called from too.
  wrapper <- sys.parent()
  begin_base_r_call(grDevices::dev.cur(), wrapper)
  grDevices::dev.cur()
}

#' Replay Base R plot to native graphics device
#'
#' For unsupported plots, close the temp device and replay
#' the plot calls to the native graphics device.
#'
#' @param device_id The device ID to get plot calls from
#' @return NULL (invisible)
#' @keywords internal
replay_to_native_device <- function(device_id = grDevices::dev.cur()) {
  # Get all recorded calls (HIGH, LOW, and LAYOUT) before closing
  all_calls <- get_device_calls(device_id)

  # Close the temp device
  close_maidr_temp_device()

  # Open native graphics device
  open_default_device()

  # Replay every call in its original order using ORIGINAL functions
  # (not wrapped). Replaying in order preserves interleaved LAYOUT calls
  # (par(mfrow=...), layout(...)) so multi-panel plots reproduce correctly.
  for (call_entry in all_calls) {
    replay_plot_call(
      call_entry$function_name,
      call_entry$args,
      call_entry$call_env,
      call_entry$arg_text,
      call_entry$rng_state
    )
  }
  # A par() setting every parameter, as par(oldpar) does with a list saved
  # on the hidden device, takes away the mark the device is remembered by.
  remember_default_device()

  invisible(NULL)
}

#' Replay a recorded plot call with the original (unwrapped) function
#'
#' Strips maidr-internal arguments and re-executes the call. When the
#' recorded args contain unevaluated expressions (from non-standard
#' evaluation, e.g. `curve(sin(x))` or `plot(y ~ x, subset = g == 1)`),
#' the call is rebuilt and evaluated in the environment captured at record
#' time so those expressions resolve exactly as they did originally.
#'
#' Such a call's titles are recorded as the values R drew (see
#' `with_drawn_titles()`), and drawn as those values: evaluated again, a
#' title's code would run what it does again, and could give another value.
#' An expression vector among them is handed over quoted, as
#' `call_with_written_args()` hands it.
#'
#' Otherwise the recorded values are drawn, each argument `arg_text` names
#' passed under a symbol spelled as it was written (see
#' `call_with_written_args()`), so a title R derives from that text comes
#' out as it did in the user's own call.
#'
#' @param function_name Name of the recorded function
#' @param args Recorded argument list (values and/or expressions)
#' @param call_env Environment captured when NSE arguments could not be
#'   forced at record time, or NULL when all args are plain values
#' @param arg_text The text each argument was written as, NA where its
#'   value is replayed as it is, from `written_arg_text()`; or NULL
#' @param rng_state The `.Random.seed` the call started from, which the
#'   replay draws from and then puts the session's own state back (see
#'   `with_random_state()`); or NULL to draw from the session's state
#' @return The result of the replayed call (invisibly)
#' @keywords internal
replay_plot_call <- function(function_name, args, call_env = NULL,
                             arg_text = NULL, rng_state = NULL) {
  if (!is.null(rng_state)) {
    return(with_random_state(rng_state, replay_plot_call(
      function_name, args, call_env, arg_text
    )))
  }
  orig_fn <- get_original_function(function_name)
  args <- clean_maidr_args(args)

  has_language_args <- any(vapply(args, is.language, logical(1)))
  if (has_language_args && !is.null(call_env) && is.environment(call_env)) {
    quoted <- vapply(args, is.expression, logical(1))
    args[quoted] <- lapply(args[quoted], function(value) call("quote", value))
    replay_call <- as.call(c(list(orig_fn), args))
    return(invisible(eval(replay_call, envir = call_env)))
  }

  invisible(call_with_written_args(orig_fn, args, arg_text))
}

#' Call a function on recorded values, passed under the names they were
#' written as
#'
#' `deparse1(substitute(x))` of a symbol is the symbol's name, whatever
#' characters it holds, so binding the recorded value of `hist(mtcars$mpg)`
#' to a symbol named "mtcars$mpg" and passing that symbol gives `hist()` the
#' value that was recorded and the title it gave the user's call. Nothing
#' the user wrote is evaluated again: a loop variable, or `rnorm(10)`, is
#' read as the value it had when the chart was drawn.
#'
#' Two arguments written alike but holding different values, as in
#' `plot(rnorm(5), rnorm(5))`, cannot share a name in one environment. The
#' later one is bound in an environment of its own, and reaches `fn`
#' through the `...` of a function that environment encloses: `...` hands
#' an argument on as it was written, so `substitute()` gives "rnorm(5)" for
#' both axes and each draws its own values. Only such an argument goes that
#' way, since a function that rebuilds its call with `match.call()` sees it
#' as `..1`; and only one passed by name, since the `...` comes after every
#' other argument. An unnamed one is passed as its value.
#'
#' @param fn The function to call
#' @param args Recorded argument list, as `replay_plot_call()` passes it
#' @param arg_text The text each argument was written as, or NA; one entry
#'   per recorded argument, which maidr's own `.maidr_` entries only ever
#'   follow; or NULL
#' @return What `fn` returns
#' @keywords internal
call_with_written_args <- function(fn, args, arg_text) {
  free_for <- function(env, name, value) {
    !exists(name, envir = env, inherits = FALSE) ||
      identical(get(name, envir = env, inherits = FALSE), value)
  }

  env <- new.env(parent = environment())
  # The arguments written like an earlier one but holding another value:
  # each layer an environment binding at most one value to each name, and
  # the arguments it passes on by name.
  layers <- list()
  arg_names <- names(args) %||% character(length(args))
  forwarded <- logical(length(args))

  for (i in seq_along(arg_text)) {
    name <- arg_text[[i]]
    if (is.na(name) || i > length(args)) {
      next
    }
    value <- args[[i]]
    if (free_for(env, name, value)) {
      assign(name, value, envir = env)
      args[i] <- list(as.name(name))
      next
    }
    if (!nzchar(arg_names[i])) {
      next
    }
    at <- Position(function(layer) free_for(layer$env, name, value), layers)
    if (is.na(at)) {
      at <- length(layers) + 1L
      layers[[at]] <- list(env = new.env(parent = env), args = list())
    }
    assign(name, value, envir = layers[[at]]$env)
    layers[[at]]$args[[arg_names[i]]] <- as.name(name)
    forwarded[i] <- TRUE
  }

  # An expression vector is handed over quoted, which evaluates to it. A
  # function evaluates the arguments it is handed, but plot()'s formula
  # method evaluates its `...` again with eval(), which runs the expressions
  # an expression vector holds: `main = expression(alpha)` looked up alpha,
  # and the chart could not be drawn again.
  quoted <- vapply(args, is.expression, logical(1))
  args[quoted] <- lapply(args[quoted], function(value) call("quote", value))

  if (length(layers) == 0) {
    return(do.call(fn, args, envir = env))
  }

  # `fn(<the other arguments>, ...)`, called through one function per
  # layer, each enclosed by its layer's environment and adding the layer's
  # arguments to the `...` it hands on.
  caller <- function(...) NULL
  body(caller) <- as.call(c(list(fn), args[!forwarded], list(quote(...))))
  environment(caller) <- env
  for (layer in layers) {
    inner <- caller
    caller <- function(...) NULL
    body(caller) <- as.call(c(list(inner), layer$args, list(quote(...))))
    environment(caller) <- layer$env
  }
  caller()
}

#' Find the environment a name is bound in
#'
#' Walks the enclosing chain from \code{env} the way R's own lookup does,
#' stopping once the global environment has been checked: names that resolve
#' beyond it live in attached packages, which no plotting loop rebinds.
#'
#' @param name Name to look up
#' @param env Environment to start from
#' @return The environment holding \code{name}, or NULL when unbound
#' @keywords internal
locate_binding_env <- function(name, env) {
  while (!identical(env, emptyenv())) {
    if (exists(name, envir = env, inherits = FALSE)) {
      return(env)
    }
    if (identical(env, globalenv())) {
      return(NULL)
    }
    env <- parent.env(env)
  }
  NULL
}

#' Snapshot the bindings a recorded NSE call will need at replay time
#'
#' Recorded expressions are re-evaluated when the figure is rendered, long
#' after the caller has moved on -- and R reuses ONE frame for every
#' iteration of a `for` loop. Storing that frame therefore makes every
#' iteration replay with the LAST iteration's values:
#'
#' \preformatted{
#' par(mfrow = c(1, 2))
#' for (g in c("a", "b")) plot(y ~ x, data = d, subset = grp == g)
#' }
#'
#' Both panels drew `grp == "b"`, silently and without an error. Copying the
#' whole frame would fix that but brings its own problems (large objects,
#' active bindings, unforced promises, frames that are shared and mutated),
#' so only the names the recorded expressions actually mention are copied,
#' into a CHILD of the caller's frame. Everything else -- including anything
#' reached through the enclosing scopes -- still resolves exactly as before,
#' and the copies are references, so R's copy-on-write keeps them free.
#'
#' Active bindings are deliberately left behind: reading one is a side
#' effect, and re-reading it at replay time is the whole point of declaring
#' it active. Names that cannot be read are skipped for the same reason --
#' the fall-through to the caller's frame preserves today's behaviour.
#'
#' @param args Recorded argument list holding the unevaluated expressions
#' @param caller_env The frame the recorded call was made from
#' @return An environment whose parent is \code{caller_env}
#' @keywords internal
snapshot_call_env <- function(args, caller_env) {
  snapshot <- new.env(parent = caller_env)

  referenced <- unique(unlist(lapply(args, all.vars), use.names = FALSE))
  referenced <- setdiff(referenced, "...")

  for (name in referenced) {
    source_env <- locate_binding_env(name, caller_env)
    if (is.null(source_env)) {
      next
    }
    if (bindingIsActive(name, source_env)) {
      next
    }
    captured <- tryCatch(
      list(get(name, envir = source_env, inherits = FALSE)),
      error = function(e) NULL
    )
    if (is.null(captured)) {
      next
    }
    assign(name, captured[[1L]], envir = snapshot)
  }

  snapshot
}

#' Evaluate an expression, muffling the retry's promise-restart warning
#'
#' When a call fails part-way through forcing an argument, that argument's
#' promise is left interrupted. Forcing it again - which both the retry and
#' the argument recording do - makes R warn "restarting interrupted promise
#' evaluation". It is an artifact of retrying, not anything the user's call
#' did, so it is muffled; every other warning passes through untouched.
#'
#' @param expr Expression to evaluate (lazily, inside the handler)
#' @return The value of `expr`
#' @keywords internal
muffle_promise_restart <- function(expr) {
  withCallingHandlers(
    expr,
    warning = function(w) {
      if (grepl("interrupted promise evaluation", conditionMessage(w))) {
        invokeRestart("muffleWarning")
      }
    }
  )
}

#' Whether a formula call must be made from the caller's own frame
#'
#' R's formula methods read the arguments beside the formula within `data`:
#' `subset` in all of them, and `cex`, `col` and the rest too in `plot()`,
#' `points()`, `lines()` and `text()`. They read them as written, which a
#' wrapper's `...` hides from them: what they find is a promise, evaluated
#' where the caller is. With no such name there the call failed and was made
#' again (see `retry_call_in_caller_frame()`), but a variable of the caller's
#' with a column's name was taken in the column's place, silently:
#'
#' \preformatted{
#' x <- c(9, 9, 0, 0, 9)
#' d <- data.frame(x = 1:5, y = 5:1)
#' plot(y ~ x, data = d, subset = x > 1) # drew rows 1, 2 and 5
#' }
#'
#' So a call that gives a `subset`, or names a column of `data` in another
#' argument, is made from the caller's frame to begin with, and recorded as
#' written.
#'
#' Only the arguments every such method evaluates itself are forced: the
#' formula and `data`, and those only once the arguments as written may need
#' it. One that cannot be evaluated is left for the original to report.
#'
#' @param .function_name Name of the wrapped function. Dotted, as is the next,
#'   so that no argument of the call, `fun = max` say, matches it in part.
#' @param .original_function The unwrapped function
#' @param ... The call's arguments, passed on as promises
#' @return TRUE when the call is to be made from the caller's frame
#' @keywords internal
reads_within_data <- function(.function_name, .original_function, ...) {
  written <- as.list(substitute(list(...)))[-1L]
  tags <- names(written) %||% character(length(written))
  unnamed <- which(!nzchar(tags))
  formula_at <- c(which(tags %in% c("formula", "x")), unnamed)[1L]
  others <- setdiff(seq_along(written), formula_at)
  variables <- lapply(written[others], all.vars)
  if (is.na(formula_at) || !length(unlist(variables))) {
    return(FALSE)
  }
  if (!has_formula_method(.function_name, .original_function)) {
    return(FALSE)
  }

  given <- function(at) tryCatch(...elt(at), error = function(e) NULL)
  if (!inherits(given(formula_at), "formula")) {
    return(FALSE)
  }
  if ("subset" %in% tags) {
    return(TRUE)
  }
  data_at <- c(which(tags == "data"), setdiff(unnamed, formula_at))[1L]
  if (is.na(data_at)) {
    return(FALSE)
  }
  data <- given(data_at)
  columns <- if (is.matrix(data)) colnames(data) else names(data)
  any(unlist(variables[others != data_at]) %in% columns)
}

#' Whether a plotting function has a method for formulas
#'
#' @param function_name Name of the function
#' @param original_function The unwrapped function
#' @return TRUE or FALSE
#' @keywords internal
has_formula_method <- function(function_name, original_function) {
  !is.null(utils::getS3method(
    function_name, "formula",
    optional = TRUE,
    envir = environment(original_function) %||% asNamespace("graphics")
  ))
}

#' Retry a failed plot call from the caller's own frame
#'
#' The formula methods resolve non-standard arguments relative to
#' `parent.frame()`: `plot.formula()` evaluates `subset =` there, and
#' `boxplot.formula()` reaches into the caller's `...`. A wrapper puts its
#' own frame in that position, so calls that work in plain R fail through
#' maidr:
#'
#' \preformatted{
#' plot(y ~ x, data = d, subset = g == 1)   # object 'g' not found
#' boxplot(y ~ g, data = d, subset = x > 5) # ..3 used in an incorrect context
#' }
#'
#' Rebuilding the call and evaluating it in the caller's frame gives those
#' methods the frame they expect. This runs only after the direct call has
#' already failed, so working calls keep the single-evaluation fast path and
#' a genuinely invalid call still reports its original error.
#'
#' Known trade-off: on this retry path an argument can be evaluated more
#' than once. The failed first attempt already forced some promises, the
#' rebuilt call evaluates the argument expressions afresh, and the argument
#' recording that follows forces the interrupted promise again. An argument
#' carrying a side effect therefore runs it more than once here. The
#' alternative is the pre-existing behaviour, where the whole call simply
#' errored, so the retry is the better trade -- but it is a trade.
#'
#' The retried call draws the chart, so the titles it draws are the ones R
#' drew. Handed `drawn`, each `main`, `sub`, `xlab` and `ylab` written as
#' code is passed through a function that keeps its value there when the
#' call evaluates it, as the call evaluates it: `plot()`'s formula method
#' reads it within its `data`. See `forced_titles()` for a call that did not
#' need the retry.
#'
#' @param original_function The unwrapped plotting function
#' @param recorded_call `match.call()` captured by the wrapper
#' @param caller_env The wrapper's calling frame
#' @param original_error The error condition the direct call raised
#' @param drawn An environment the titles the retried call draws are kept
#'   in, under their names, or NULL to keep none
#' @return Result of the retried call
#' @keywords internal
retry_call_in_caller_frame <- function(original_function,
                                       recorded_call,
                                       caller_env,
                                       original_error,
                                       drawn = NULL) {
  tryCatch(
    muffle_promise_restart(
      call_in_caller_frame(original_function, recorded_call, caller_env, drawn)
    ),
    # The retry is a fallback, not a diagnosis: if it fails too, report the
    # error the user's actual call produced.
    error = function(e) stop(original_error)
  )
}

#' Make a wrapped call from the caller's own frame
#'
#' @inheritParams retry_call_in_caller_frame
#' @return Result of the call
#' @keywords internal
call_in_caller_frame <- function(original_function, recorded_call, caller_env,
                                 drawn = NULL) {
  args <- as.list(recorded_call)[-1L]
  if (is.environment(drawn)) {
    for (name in intersect(base_r_title_names, names(args))) {
      if (is.language(args[[name]])) {
        args[[name]] <- as.call(list(title_keeper(name, drawn), args[[name]]))
      }
    }
  }
  eval(as.call(c(list(original_function), args)), caller_env)
}

# The titles R draws a chart with, which a call recorded as written records
# as the values R drew rather than as their code.
base_r_title_names <- c("main", "sub", "xlab", "ylab")

#' A function that keeps the value of a title as the call evaluates it
#'
#' Put around a title's code in a call (see
#' `retry_call_in_caller_frame()`), it is called with that code as its
#' argument, which the call evaluates where and when it evaluates the title,
#' and once, as R does.
#'
#' @param name The title's name
#' @param drawn The environment the value is kept in
#' @return A function of one argument, returning it
#' @keywords internal
#' @noRd
title_keeper <- function(name, drawn) {
  force(name)
  force(drawn)
  function(value) {
    assign(name, value, envir = drawn)
    value
  }
}

#' The titles of a call that R evaluated drawing it, as it evaluated them
#'
#' A call whose arguments cannot all be evaluated where they were written,
#' `curve()` always, is recorded as written, and its `main`, `sub`, `xlab`
#' and `ylab` were recorded as their code. R evaluated each title it drew
#' once, when it drew it, and the value it got is still held by the
#' argument it was handed (`...` here). That value is read without
#' evaluating the title again: evaluating it again ran what it does a
#' second time -- the next random numbers, a counter -- and read another
#' value than the one R drew. A title R did not evaluate (`ann = FALSE`) is
#' left out, and stays as written.
#'
#' @param ... The arguments of the call, as the wrapper was handed them
#' @return A named list of the titles R evaluated, by their values
#' @keywords internal
#' @noRd
forced_titles <- function(...) {
  titles <- tryCatch(
    (function(..., main, sub, xlab, ylab) environment())(...),
    error = function(e) NULL
  )
  if (is.null(titles)) {
    return(list())
  }
  given <- Filter(
    function(name) !eval(call("missing", as.name(name)), titles),
    base_r_title_names
  )
  if (length(given) == 0) {
    return(list())
  }
  forced <- given[!rlang::env_binding_are_lazy(titles, given)]
  mget(forced, envir = titles)
}

#' A call recorded as written, with the titles R drew as their values
#'
#' The processors read the values, and the replay draws them, so the
#' chart is drawn and announced with the titles R drew, and drawing it
#' again does not evaluate them again.
#'
#' @param args The arguments of the call, as written
#' @param drawn The titles R drew, by name, from `forced_titles()` or from
#'   `retry_call_in_caller_frame()`
#' @return `args`, each title R drew replaced by its value (an expression
#'   vector for a plotmath call or symbol, as `calls_as_expressions()` gives
#'   one)
#' @keywords internal
#' @noRd
with_drawn_titles <- function(args, drawn) {
  for (name in intersect(names(drawn), names(args))) {
    args[name] <- calls_as_expressions(drawn[name])
  }
  args
}

#' Get original (unwrapped) function by name
#'
#' @param function_name Name of the function
#' @return The original function
#' @keywords internal
get_original_function <- function(function_name) {
  # First check saved original functions
  orig_fn <- .maidr_patching_env$.saved_graphics_fns[[function_name]]
  if (!is.null(orig_fn)) {
    return(orig_fn)
  }

  # Fall back to graphics namespace
  orig_fn <- tryCatch(
    get(function_name, envir = asNamespace("graphics")),
    error = function(e) NULL
  )
  if (!is.null(orig_fn)) {
    return(orig_fn)
  }

  # Try stats namespace (heatmap lives here)
  orig_fn <- tryCatch(
    get(function_name, envir = asNamespace("stats")),
    error = function(e) NULL
  )
  if (!is.null(orig_fn)) {
    return(orig_fn)
  }

  # Try the Suggests namespaces (chartSeries, vioplot, wordcloud) when loaded. These must
  # come before the generic get() fallback, which would otherwise resolve to
  # maidr's own recording wrapper and re-log calls during replay.
  for (suggested in c("quantmod", "vioplot", "wordcloud")) {
    if (!(suggested %in% loadedNamespaces())) {
      next
    }
    orig_fn <- tryCatch(
      get(function_name, envir = asNamespace(suggested)),
      error = function(e) NULL
    )
    if (!is.null(orig_fn)) {
      return(orig_fn)
    }
  }

  # Try base namespace
  tryCatch(
    get(function_name, envir = asNamespace("base")),
    error = function(e) get(function_name)
  )
}

#' Initialize Base R function patching
#'
#' This function sets up the function patching system by wrapping Base R
#' plotting functions (HIGH, LOW, and LAYOUT levels).
#' It should be called before any Base R plotting commands.
#'
#' Wrappers are installed once into the package namespace during .onLoad
#' (when the namespace is still open). Subsequent calls just activate the
#' patching flag; wrappers check this flag to decide whether to record calls
#' or simply pass through to the original function.
#'
#' @param include_low Include LOW-level functions (lines, points, etc.)
#' @param include_layout Include LAYOUT functions (par, layout, etc.)
#' @return NULL (invisible)
#' @keywords internal
initialize_base_r_patching <- function(include_low = TRUE, include_layout = TRUE) {
  fns_to_wrap <- get_functions_by_class("HIGH")

  if (include_low) {
    fns_to_wrap <- c(fns_to_wrap, get_functions_by_class("LOW"))
  }

  if (include_layout) {
    fns_to_wrap <- c(fns_to_wrap, get_functions_by_class("LAYOUT"))
  }

  # Wrap each function. wrap_function() is idempotent: if the original
  # has already been saved, find_original_function() returns it and we
  # simply re-install the wrapper (no-op for sealed namespaces).
  # Functions whose original is not yet available (e.g. chartSeries when
  # quantmod has not been attached) silently skip and may be wrapped on
  # a later call (e.g. via a packageEvent hook for quantmod).
  lapply(fns_to_wrap, wrap_function)

  # Special handling for S3 generics (lines, points) - only the first
  # call actually installs them (gated on .saved_graphics_fns).
  if (is.null(.maidr_patching_env$.saved_graphics_fns[["lines"]]) ||
      is.null(.maidr_patching_env$.saved_graphics_fns[["points"]])) {
    wrap_s3_generics()
  }

  # Activate patching (wrappers will start recording calls)
  .maidr_patching_env$.patching_active <- TRUE

  invisible(NULL)
}

#' Wrap a single function
#'
#' This is only called during .onLoad when the namespace is still open.
#' The wrapper checks is_patching_enabled() at runtime to decide whether
#' to record calls or pass through.
#'
#' @param function_name Name of the function to wrap
#' @return TRUE if successful, FALSE otherwise
#' @keywords internal
wrap_function <- function(function_name) {
  orig <- find_original_function(function_name)
  if (is.null(orig)) {
    return(FALSE)
  }

  if (is.null(.maidr_patching_env$.saved_graphics_fns[[function_name]])) {
    .maidr_patching_env$.saved_graphics_fns[[function_name]] <- orig
  }

  wrapper <- create_function_wrapper(function_name, orig)

  # Assign wrapper into the package namespace.
  # During .onLoad the namespace is not yet sealed, so assign() works directly.
  # After sealing (e.g., from tests or maidr_on()), the binding already exists
  # from .onLoad so we just skip the assignment silently.
  ns <- asNamespace("maidr")
  tryCatch(
    assign(function_name, wrapper, envir = ns),
    error = function(e) {
      # Namespace is sealed - wrapper was already installed during .onLoad
      NULL
    }
  )

  # Also update the package environment on the search path (if attached).
  # This ensures library(maidr) users get the wrapper, not the stub export.
  pkg_env_name <- "package:maidr"
  if (pkg_env_name %in% search()) {
    pkg_env <- as.environment(pkg_env_name)
    tryCatch(
      assign(function_name, wrapper, envir = pkg_env),
      error = function(e) NULL
    )
  }

  invisible(TRUE)
}

#' Wrap S3 generic functions (lines and points)
#'
#' Special handling for S3 generics that can't be traced normally.
#' Only called once during .onLoad when namespace is still open.
#' @keywords internal
wrap_s3_generics <- function() {
  ns <- asNamespace("maidr")

  # Wrap lines() function
  if (is.null(.maidr_patching_env$.saved_graphics_fns[["lines"]])) {
    .maidr_patching_env$.saved_graphics_fns[["lines"]] <- graphics::lines
  }

  lines_wrapper <- function(x, ...) {
    # If patching is disabled, pass through to original
    if (!is_patching_enabled()) {
      original_lines <- .maidr_patching_env$.saved_graphics_fns[["lines"]]
      return(original_lines(x, ...))
    }

    # Prepare for logging
    this_call <- match.call()
    caller_env <- parent.frame()

    # Ensure a device is open to suppress default graphics window
    ensure_maidr_device()

    # Call the original lines function and let S3 dispatch handle it
    original_lines <- .maidr_patching_env$.saved_graphics_fns[["lines"]]
    result <- original_lines(x, ...)

    # Force args only after the original call succeeded (NSE safety)
    args <- tryCatch(list(x, ...), error = function(e) NULL)
    call_env <- NULL
    if (is.null(args)) {
      args <- as.list(this_call)[-1L]
      call_env <- snapshot_call_env(args, caller_env)
    }

    device_id <- grDevices::dev.cur()
    # Log the call
    log_plot_call_to_device("lines", this_call, args, device_id, call_env = call_env)

    invisible(result)
  }

  tryCatch(
    assign("lines", lines_wrapper, envir = ns),
    error = function(e) NULL  # Already installed during .onLoad
  )

  # Also update the package environment on the search path (if attached)
  pkg_env_name <- "package:maidr"
  if (pkg_env_name %in% search()) {
    pkg_env <- as.environment(pkg_env_name)
    tryCatch(
      assign("lines", lines_wrapper, envir = pkg_env),
      error = function(e) NULL
    )
  }

  # Wrap points() function
  if (is.null(.maidr_patching_env$.saved_graphics_fns[["points"]])) {
    .maidr_patching_env$.saved_graphics_fns[["points"]] <- graphics::points
  }

  points_wrapper <- function(x, ...) {
    # If patching is disabled, pass through to original
    if (!is_patching_enabled()) {
      original_points <- .maidr_patching_env$.saved_graphics_fns[["points"]]
      return(original_points(x, ...))
    }

    # Prepare for logging
    this_call <- match.call()
    caller_env <- parent.frame()

    # Ensure a device is open to suppress default graphics window
    ensure_maidr_device()

    # Call the original generic so S3 dispatch works
    # (e.g. points(y ~ x), points(density_obj))
    original_points <- .maidr_patching_env$.saved_graphics_fns[["points"]]
    result <- original_points(x, ...)

    # Force args only after the original call succeeded (NSE safety)
    args <- tryCatch(list(x, ...), error = function(e) NULL)
    call_env <- NULL
    if (is.null(args)) {
      args <- as.list(this_call)[-1L]
      call_env <- snapshot_call_env(args, caller_env)
    }

    device_id <- grDevices::dev.cur()
    # Log the call
    log_plot_call_to_device(
      "points", this_call, args, device_id,
      call_env = call_env,
      clusters = written_clusters(this_call, caller_env)
    )

    invisible(result)
  }

  tryCatch(
    assign("points", points_wrapper, envir = ns),
    error = function(e) NULL  # Already installed during .onLoad
  )

  # Also update the package environment on the search path (if attached)
  if (pkg_env_name %in% search()) {
    pkg_env <- as.environment(pkg_env_name)
    tryCatch(
      assign("points", points_wrapper, envir = pkg_env),
      error = function(e) NULL
    )
  }

  invisible(TRUE)
}

#' Find the original function in loaded namespaces
#'
#' @param function_name Name of the function to find
#' @return Original function or NULL if not found
#' @keywords internal
find_original_function <- function(function_name) {
  # FIRST: Check if we already have the original saved (prevents double-wrapping)
  if (!is.null(.maidr_patching_env$.saved_graphics_fns[[function_name]])) {
    return(.maidr_patching_env$.saved_graphics_fns[[function_name]])
  }

  # `base` is in the chain because plot() lives there, not in graphics, since
  # R 4.0. quantmod is probed last and only when loaded; chartSeries is the
  # only HIGH function currently expected from it.
  #
  # `inherits = FALSE` below is load-bearing. A namespace environment's
  # parent chain ends at the SEARCH PATH, so the default lookup walks
  # straight out of `graphics` and into whatever is attached -- including
  # `package:maidr` itself. A name graphics does not own therefore resolved
  # to maidr's own recording wrapper, which then got stored as the
  # "original" and handed back to the replay as the function to call.
  # chartSeries hit this: the quantmod attach hook fires while quantmod is
  # loaded but NOT yet attached, so maidr was ahead of it on the path.
  namespaces <- c("graphics", "stats", "grDevices", "base")
  for (suggested in c("quantmod", "vioplot", "wordcloud")) {
    if (suggested %in% loadedNamespaces()) {
      namespaces <- c(namespaces, suggested)
    }
  }

  for (ns in namespaces) {
    orig <- tryCatch(
      get(function_name, envir = asNamespace(ns), inherits = FALSE),
      error = function(e) NULL
    )
    if (!is.null(orig)) {
      return(orig)
    }
  }

  NULL
}

#' Create a function wrapper
#'
#' @param function_name Name of the function
#' @param original_function Original function to wrap
#' @return Wrapped function
#' @keywords internal
create_function_wrapper <- function(function_name, original_function) {
  # barplot() is drawn from its forced arguments (create_barplot_wrapper())
  if (function_name == "barplot") {
    return(create_barplot_wrapper(original_function))
  }

  # Special handling for axis to capture scales:: format config
  if (function_name == "axis") {
    return(create_axis_wrapper(original_function))
  }

  # Functions whose primary argument is an unevaluated expression must
  # never have their arguments forced: curve(sin(x)) evaluates `sin(x)`
  # lazily with `x` bound inside curve(), so forcing either errors or
  # (worse) silently captures an unrelated `x` from the caller.
  if (function_name %in% c("curve")) {
    return(create_nse_wrapper(function_name, original_function))
  }

  is_high <- is_high_level_function(function_name)

  wrapper <- eval(substitute(
    function(...) {
      # If patching is disabled, pass through to original function
      if (!is_patching_enabled()) {
        if (reads_within_data(FNAME, ORIG, ...)) {
          return(call_in_caller_frame(ORIG, match.call(), parent.frame()))
        }
        return(ORIG(...))
      }

      # `plot()` of a lattice or ggplot2 object dispatches to that
      # package's own method, which draws with grid, not Base R graphics.
      # Recorded, it was read as an empty Base R scatter, and drawn onto
      # the hidden device the recording opens rather than the screen. With
      # that device already current, a lattice chart is drawn on a screen
      # of its own; see lattice_draw_on_screen().
      #
      # Only the argument the generic `plot(x, y, ...)` dispatches on is
      # forced: `x`, else the first unnamed one. The rest stay promises for
      # the method to force when it means to -- `panel.first` belongs on
      # the new plot, and the formula method evaluates `subset` within
      # `data`. `x` is forced uncaught, as the generic's own UseMethod()
      # forces it first, so one that fails to evaluate fails once, reported
      # against the reader's call; a missing one is left for the original
      # to report.
      if (identical(FNAME, "plot")) {
        dots <- as.list(substitute(list(...)))[-1L]
        tags <- names(dots) %||% character(length(dots))
        at <- match("x", tags)
        if (is.na(at)) {
          at <- match("", tags)
        }
        if (!is.na(at) && !eval(call("missing", as.name(paste0("..", at))))) {
          first <- ...elt(at)
          if (inherits(first, "trellis")) {
            return(draw_on_default_device(lattice_draw_on_screen(..., .draw = ORIG)))
          }
          if (is_maidr_plot_object(first)) {
            return(draw_on_default_device(ORIG(...)))
          }
          # stm draws its charts out of the wrappers' sight; see stm.R.
          method <- stm_plot_method(first)
          if (!is.null(method)) {
            return(stm_draw(method, ...))
          }
        }
      }

      this_call <- match.call()
      caller_env <- parent.frame()

      # Ensure a device is open to suppress default graphics window
      started_on <- ensure_maidr_device()

      # Fast path: forward the promises untouched, so each argument is
      # evaluated exactly once and lazily. `withVisible()` keeps the
      # original's own answer about printing: `par("mar")` and
      # `boxplot(x, plot = FALSE)` print their value at the console, and
      # `hist(x)` does not.
      #
      # A formula call whose arguments are read within its `data` is made
      # from the caller's frame instead; see reads_within_data().
      # The titles a call made there draws, kept as it draws them.
      retried <- new.env(parent = emptyenv())
      within_data <- reads_within_data(FNAME, ORIG, ...)
      call_failed <- FALSE
      result <- if (within_data) {
        withVisible(call_in_caller_frame(ORIG, this_call, caller_env, retried))
      } else {
        tryCatch(
          withVisible(ORIG(...)),
          error = function(e) {
            call_failed <<- TRUE
            e
          }
        )
      }
      if (call_failed) {
        result <- withVisible(
          retry_call_in_caller_frame(ORIG, this_call, caller_env, result, retried)
        )
      }

      # Force arguments only AFTER the original call succeeded. For
      # NSE arguments (e.g. curve(sin(x)), plot(y ~ x, subset = g == 1))
      # forcing fails; record the unevaluated expressions plus a snapshot of
      # the bindings they name so replay can re-evaluate them faithfully.
      # The snapshot rather than the caller frame itself: R reuses one frame
      # across loop iterations, so storing it by reference would make every
      # iteration replay the last one's values.
      args_list <- if (!within_data) {
        muffle_promise_restart(
          tryCatch(list(...), error = function(e) NULL)
        )
      }
      # `layout(m, , c(1, 3))` leaves an argument empty, which `list(...)`
      # cannot take. `layout()` has evaluated every other one, so their
      # values are read as it was given them; see given_argument_values().
      if (is.null(args_list) && identical(FNAME, "layout")) {
        args_list <- muffle_promise_restart(
          tryCatch(given_argument_values(FNAME, ORIG, ...), error = function(e) NULL)
        )
      }
      call_env <- NULL
      if (is.null(args_list)) {
        args_list <- as.list(this_call)[-1L]
        call_env <- snapshot_call_env(args_list, caller_env)
        # The titles as R drew them, read without evaluating them again.
        args_list <- with_drawn_titles(
          args_list,
          if (call_failed || within_data) as.list(retried) else forced_titles(...)
        )
      } else {
        # Give positionally supplied arguments the names R matched them to,
        # so every processor can read args[["breaks"]] / args[["type"]]
        # instead of re-deriving the match by hand. Only on this path: the
        # NSE branch above holds unevaluated expressions, and resolving the
        # dispatched method would have to force them.
        target <- dispatched_definition(FNAME, ORIG, args_list)
        args_list <- match_recorded_args(FNAME, ORIG, args_list, target)
      }

      # Computation-only calls (hist(x, plot = FALSE), boxplot(x,
      # plot = FALSE)) draw nothing: recording them would inject phantom
      # layers into the next render.
      #
      # `plot.it` is the same request under the spelling `qqnorm()` and
      # `qqplot()` use, and both are recorded. It matters as soon as a
      # function carrying it is recorded at all: `qqnorm(x, plot.it = FALSE)`
      # is the idiomatic way to *compute* theoretical quantiles, and a
      # recorded call with nothing drawn behind it sends the save down the
      # fallback path, which then stops with "Failed to create fallback
      # image" because the device is blank (#216).
      if (identical(args_list[["plot"]], FALSE) ||
          identical(args_list[["plot.it"]], FALSE)) {
        forget_base_r_call(started_on)
        return(as_drawn(result))
      }

      # The values alone no longer say how they were written, which is what
      # `hist()`, `plot()` and others title the chart after; see
      # written_arg_text(). The NSE branch replays the expressions themselves.
      arg_text <- NULL
      if (is.null(call_env)) {
        written <- as.list(substitute(list(...)))[-1L]
        arg_text <- written_arg_text(FNAME, target, args_list, written)
        # `plot()` of a function draws it with `curve()`, out of the
        # wrappers' sight; see plot_function_values().
        if (identical(target, graphics::plot.function)) {
          drawn <- plot_function_values(
            target, args_list, arg_text, written, result$value
          )
          args_list <- drawn$args
          arg_text <- drawn$arg_text
        }
      }

      device_id <- grDevices::dev.cur()
      log_plot_call_to_device(
        FNAME, this_call, args_list, device_id,
        call_env = call_env,
        arg_text = arg_text,
        clusters = if (FNAME %in% c("plot", "points")) {
          written_clusters(this_call, caller_env)
        }
      )

      # NOTE: auto-show is deliberately NOT scheduled here. show() ends the
      # Base R session (it clears the recorded calls and closes the temp
      # device), so firing it after every top-level expression breaks the
      # most basic Base R idiom: `plot(x, y)` followed by `abline(h = 1)`
      # fails with "plot.new has not been called yet". Auto-display needs a
      # non-destructive render path first; see NEWS.

      # Returned with the visibility the original gave it. Every drawing
      # function already returns invisibly, so nothing auto-prints in knitr
      # that did not before; what this restores is the console answer of
      # the calls that are queries.
      as_drawn(result)
    },
    list(FNAME = function_name, ORIG = original_function, IS_HIGH = is_high)
  ))

  wrapper
}

#' Return a `withVisible()` result with the visibility it recorded
#'
#' The wrappers used to return everything invisibly, so `par("mar")` printed
#' nothing once maidr was attached and `hist(x, plot = FALSE)` had to be
#' wrapped in `print()` to be seen.
#'
#' @param result A list from [withVisible()]
#' @return The value, invisibly when the original call made it so
#' @keywords internal
as_drawn <- function(result) {
  if (isTRUE(result$visible)) result$value else invisible(result$value)
}

#' Create a wrapper for functions taking unevaluated expressions
#'
#' Used for functions like curve() whose arguments must stay lazy. The
#' recorded args are the unevaluated call expressions together with the
#' caller environment, so replay evaluates them exactly as the user's
#' call did.
#'
#' @param function_name Name of the function
#' @param original_function Original function to wrap
#' @return Wrapped function
#' @keywords internal
create_nse_wrapper <- function(function_name, original_function) {
  force(function_name)
  force(original_function)

  function(...) {
    if (!is_patching_enabled()) {
      return(original_function(...))
    }

    this_call <- match.call()
    caller_env <- parent.frame()

    ensure_maidr_device()

    # curve() resolves the free variables of its expression against
    # parent.frame(), which from here is the wrapper's own frame rather
    # than the user's, so a variable the caller holds locally is invisible:
    # a function drawing `curve(sin(k * x))` dies with "object 'k' not
    # found" for its own argument k.
    #
    # It works at top level only because the global environment sits on
    # the namespace's search chain. Rebuilding the call in the caller's
    # frame gives curve() the frame it expects; as on the other retry
    # path, this runs only after the direct call has already failed, so
    # working calls keep the single-evaluation fast path.
    call_failed <- FALSE
    result <- tryCatch(
      original_function(...),
      error = function(e) {
        call_failed <<- TRUE
        e
      }
    )
    if (call_failed) {
      retried <- new.env(parent = emptyenv())
      result <- retry_call_in_caller_frame(
        original_function, this_call, caller_env, result, retried
      )
    }

    recorded_args <- as.list(this_call)[-1L]
    # Snapshot FIRST: the snapshot walks the recorded args with all.vars(),
    # which only accepts language objects, and the curve values appended
    # below are a plain list.
    call_env <- snapshot_call_env(recorded_args, caller_env)
    # The titles as R drew them, read without evaluating them again.
    recorded_args <- with_drawn_titles(
      recorded_args,
      if (call_failed) as.list(retried) else forced_titles(...)
    )

    if (identical(function_name, "curve")) {
      curve_values <- curve_recorded_values(recorded_args, result)
      if (!is.null(curve_values)) {
        recorded_args$.maidr_curve_data <- curve_values
      }
    }

    log_plot_call_to_device(
      function_name,
      this_call,
      recorded_args,
      grDevices::dev.cur(),
      call_env = call_env
    )

    invisible(result)
  }
}

#' Keep the points curve() itself evaluated
#'
#' curve() returns, invisibly, the exact x/y vectors it just drew. Keeping
#' them means the accessible data is read back from the user's own call --
#' evaluated once, at the moment it was made, in the frame that made it.
#'
#' The alternative -- re-deriving the points when the figure is emitted --
#' means running user code a second time, later, in a rebuilt frame. That
#' is the failure mode #59 fixed for `for` loops, where every panel
#' replayed the last iteration's bindings; snapshot_call_env() narrows the
#' window but cannot close it, and the recorded call alone is not enough
#' anyway: `from`/`to` arrive unevaluated too (`to = 2 * pi` is recorded as
#' a call), so emit time would have to redo curve()'s own seq/log/xname
#' handling on top of evaluating the expression. Reading back what was
#' drawn is neither. The SVG still comes from replaying the call, so a
#' deliberately non-deterministic expression can draw a second, different
#' curve -- that is true of every recorded call and is not made worse here.
#'
#' The values are stored under a `.maidr_` name, so clean_maidr_args()
#' drops them before the call is replayed.
#'
#' An expression of `TRUE` and `FALSE`, such as `curve(x > 0.5)`, is drawn
#' at 1 and 0, the numbers `xy.coords()` makes of them, and kept as those
#' numbers. Values of any other kind that are not numbers, such as dates,
#' are not kept: drawn on an axis of their own, they would be announced as
#' numbers that axis does not show.
#'
#' @param recorded_args Recorded (unevaluated) argument list of the call
#' @param result The value curve() returned
#' @return A list with `x`, `y` and `labels`, or NULL when the returned
#'   value is not a usable pair of coordinate vectors
#' @keywords internal
curve_recorded_values <- function(recorded_args, result) {
  if (!is.list(result) || !all(c("x", "y") %in% names(result))) {
    return(NULL)
  }

  x <- result$x
  y <- result$y
  if (is.logical(y)) {
    y <- as.numeric(y)
  }
  if (!is.numeric(x) || !is.numeric(y)) {
    return(NULL)
  }
  if (length(x) == 0 || length(x) != length(y)) {
    return(NULL)
  }

  list(x = x, y = y, labels = curve_default_labels(recorded_args))
}

#' Reproduce the axis labels curve() derives for itself
#'
#' curve() computes its default labels internally and does not return them:
#' the x label is `xname` ("x" unless the caller overrides it) and the y
#' label is the deparsed expression, with a bare function name rewritten as
#' `fname(xname)`. Reading them off the recorded call keeps the announced
#' axes matching the drawn ones; without them a visibly labelled plot would
#' be announced with two empty axis titles.
#'
#' An explicit `xlab`/`ylab` in the call wins over these defaults; the line
#' processor applies that precedence.
#'
#' @param recorded_args Recorded (unevaluated) argument list of the call
#' @return List with `x` and `y` label strings
#' @keywords internal
curve_default_labels <- function(recorded_args) {
  arg_names <- names(recorded_args)
  if (is.null(arg_names)) {
    arg_names <- rep("", length(recorded_args))
  }

  xname <- "x"
  if ("xname" %in% arg_names) {
    recorded_xname <- tryCatch(
      as.character(recorded_args[["xname"]])[1L],
      error = function(e) NA_character_
    )
    if (!is.na(recorded_xname) && nzchar(recorded_xname)) {
      xname <- recorded_xname
    }
  }

  expr <- if ("expr" %in% arg_names) {
    recorded_args[["expr"]]
  } else {
    unnamed <- which(!nzchar(arg_names))
    if (length(unnamed) > 0) recorded_args[[unnamed[1L]]] else NULL
  }

  if (is.null(expr)) {
    return(list(x = xname, y = ""))
  }

  # curve(sin, 0, 1) labels its y axis "sin(x)", not "sin".
  if (is.name(expr)) {
    expr <- call(as.character(expr), as.name(xname))
  }

  list(x = xname, y = paste(deparse(expr), collapse = ""))
}

#' Keep the points `plot()` drew a function at
#'
#' `plot(f)` dispatches to `graphics::plot.function()`, which draws `f` by
#' calling `curve()`. That call is made from inside graphics, where the
#' `curve()` wrapper never sees it, so only the `plot()` call is recorded,
#' and its first argument is the function rather than any coordinates. Read
#' as the data of a scatter, `plot(sin, -pi, pi)` stopped the save with
#' "object of type 'builtin' is not subsettable", and `plot(sin)` was
#' announced as a scatter with no points.
#'
#' `plot.function()` returns what `curve()` returned, the x and y it drew,
#' so they are kept as the `curve()` wrapper keeps its own
#' (`curve_recorded_values()`), and `detect_layer_type()` reads the call
#' as it reads `curve()`. Values that wrapper cannot read as numbers, such
#' as dates, are not kept, and the call is shown as a picture of the chart.
#'
#' The replay that draws maidr's chart, or that picture, is given, in place
#' of the function, one that returns the y values R drew
#' (`drawn_values_function()`): `curve()` evaluates it at the x it drew at,
#' so maidr draws what R drew and what is announced. Called again, the
#' function itself would be evaluated against whatever its free variables
#' hold by then: after `for (k in 1:2) plot(function(x) sin(k * x), 0, pi)`
#' both panels were drawn as `sin(2 * x)`, and once `k` was removed the
#' chart was drawn blank. Left in the recorded call, a function of dates was
#' read as the points of a scatter, which stopped the save with "object of
#' type 'closure' is not subsettable".
#'
#' The axis titles are `plot.function()`'s. The x axis is `xname`, which it
#' hands on to `curve()`. The y axis is the first line of the function as
#' written, `deparse(substitute(x))[1L]`: "sin" for `plot(sin)`, where
#' `curve(sin)` writes "sin(x)". The replay passes the function under a
#' symbol named by its `arg_text` entry, so that entry is set to the same
#' first line: a function written over several lines is titled as R titled
#' it, in the drawing and in the data, and so is one handed over as a
#' value, as `do.call()` does. A title no symbol can carry, "..1" for
#' `plot(..1)` in a function of `...`, is handed to the replay as its
#' `ylab` instead: passed as a value, the stand-in was drawn titled
#' "function (x)". Neither title is announced where R draws none
#' (`drawn_default_titles()`), as with `ylab = ""`, `ann = FALSE` or
#' `par(ann = FALSE)`, which is read here, on the device R drew on.
#'
#' @param target `graphics::plot.function()`, which the call dispatched to
#' @param args Recorded argument list, as `match_recorded_args()` names it
#' @param arg_text The text each argument was written as, from
#'   `written_arg_text()`
#' @param written The expressions the arguments were written as
#' @param value The value `plot()` returned
#' @return List with `args` and `arg_text`. When `value` is what `curve()`
#'   returns, `args` holds the function that returns its y values in place
#'   of the one plotted, R's y title as `ylab` when no symbol can carry it,
#'   and the points under `.maidr_curve_data` when they can be read.
#' @keywords internal
plot_function_values <- function(target, args, arg_text, written, value) {
  if (!is.list(value) || !all(c("x", "y") %in% names(value))) {
    return(list(args = args, arg_text = arg_text))
  }

  title <- NULL
  at <- match("x", matched_arg_formals("plot", target, args))
  if (!is.na(at) && at <= length(written)) {
    title <- deparse(written[[at]])[1L]
    arg_text[at] <- symbol_text(title)
    args[[at]] <- drawn_values_function(value$y)
  }

  values <- curve_recorded_values(args, value)
  if (!is.null(values)) {
    # `xname` is read as `curve()` reads it; the y title is not `curve()`'s.
    values$labels$y <- title
    values$labels <- drawn_default_titles(args, values$labels, device_par_ann())
  }
  # A title no symbol can carry is handed to the replay as `ylab`, where the
  # call draws it. The replay does not set `par(ann)`, so it draws the title
  # under `par(ann = FALSE)` as it draws `plot(sqrt)`'s "sqrt".
  drawn_title <- drawn_default_titles(args, list(y = title))$y
  if (!is.null(drawn_title) && is.na(arg_text[at])) {
    args$ylab <- drawn_title
  }
  if (!is.null(values)) {
    args$.maidr_curve_data <- values
  }
  list(args = args, arg_text = arg_text)
}

#' A function that returns the values a plotted function was drawn at
#'
#' Stands in for the function in a recorded `plot(f)` call; see
#' `plot_function_values()`. Its environment holds those values alone, not
#' the frame it was made in.
#'
#' @param y The y values `curve()` drew
#' @return A function of `x` returning `y`
#' @keywords internal
drawn_values_function <- function(y) {
  force(y)
  function(x) y
}

#' Create the wrapper that records barplot()
#'
#' Draws the bars from the arguments the author wrote, in their order, and
#' records those same arguments: the chart maidr exports is drawn again from
#' the record, and the bars are read from it. The wrapper used to sort the
#' categories and the series alphabetically first, so the chart was drawn
#' and read in an order the author had not chosen, and `legend.text` and
#' `col`, which it left as they were, named and coloured another row's bars.
#'
#' @param original_function Original barplot function
#' @return Wrapped function
#' @keywords internal
create_barplot_wrapper <- function(original_function) {
  wrapper <- function(...) {
    # If patching is disabled, pass through to original function
    within_data <- reads_within_data("barplot", original_function, ...)
    if (!is_patching_enabled()) {
      if (within_data) {
        return(call_in_caller_frame(original_function, match.call(), parent.frame()))
      }
      return(original_function(...))
    }

    this_call <- match.call()
    caller_env <- parent.frame()

    # Ensure a device is open to suppress default graphics window
    started_on <- ensure_maidr_device()

    # Force args defensively: barplot(y ~ x, subset = ...) style NSE
    # arguments cannot be forced outside the original call.
    args <- if (!within_data) tryCatch(list(...), error = function(e) NULL)

    if (is.null(args)) {
      # NSE arguments: record expressions + a snapshot of the caller
      # bindings they name so replay evaluates them in the right context,
      # with the values they had when the call was made.
      drawn <- new.env(parent = emptyenv())
      result <- if (within_data) {
        call_in_caller_frame(original_function, this_call, caller_env, drawn)
      } else {
        original_function(...)
      }
      recorded_args <- as.list(this_call)[-1L]
      call_env <- snapshot_call_env(recorded_args, caller_env)
      log_plot_call_to_device(
        "barplot",
        this_call,
        with_drawn_titles(
          recorded_args,
          if (within_data) as.list(drawn) else forced_titles(...)
        ),
        grDevices::dev.cur(),
        call_env = call_env
      )
    } else {
      args <- match_recorded_args("barplot", original_function, args)
      # As recorded, so a plotmath title survives `do.call()` here too.
      drawn_args <- calls_as_expressions(args)

      result <- do.call(original_function, drawn_args)

      # Computation-only calls (barplot(x, plot = FALSE) returns the bar
      # midpoints without drawing) must not be recorded, or they inject a
      # phantom bar layer into the next render, and are no longer followed
      # (`forget_base_r_call()`). The generic wrapper applies the same rule;
      # barplot has its own path and needs it too.
      if (identical(args[["plot"]], FALSE)) {
        forget_base_r_call(started_on)
        return(invisible(result))
      }

      # Record the arguments drawn with: replay (both the exported SVG and
      # the native fallback) draws again from the record, and the bars are
      # read from it, so both follow the chart on the author's screen.
      log_plot_call_to_device(
        "barplot",
        this_call,
        drawn_args,
        grDevices::dev.cur()
      )
    }

    # Return invisibly to prevent auto-printing in knitr
    invisible(result)
  }

  wrapper
}

#' Create enhanced wrapper for axis to capture scales:: format config
#'
#' This wrapper intercepts axis() calls and checks if the labels argument
#' is a scales:: label function (closure). If so, it extracts the format
#' configuration before applying the function to get the actual labels.
#'
#' @param original_function Original axis function
#' @return Enhanced wrapped function
#' @keywords internal
create_axis_wrapper <- function(original_function) {
  wrapper <- function(side, at = NULL, labels = TRUE, ...) {
    # If patching is disabled, pass through to original function
    if (!is_patching_enabled()) {
      return(original_function(side, at = at, labels = labels, ...))
    }

    this_call <- match.call()

    # Check if labels is a function (scales:: label function)
    format_config <- NULL
    actual_labels <- labels

    if (is.function(labels)) {
      # Extract format config from scales:: closure
      format_config <- extract_from_scales_closure(labels)

      # If no 'at' was provided, compute the default tick positions so the
      # label function can still be applied (axTicks() reproduces the
      # positions axis() would choose). Without this, the drawn axis would
      # silently fall back to unformatted default labels.
      if (is.null(at)) {
        at <- tryCatch(graphics::axTicks(side), error = function(e) NULL)
      }

      # Apply the function to get actual string labels
      if (!is.null(at)) {
        actual_labels <- labels(at)
      } else {
        # No plot yet - let axis() handle it with TRUE
        actual_labels <- TRUE
      }
    }

    # Build args for logging - use actual_labels (resolved strings) for replay
    # This ensures grob generation works correctly when replaying axis() calls
    args <- list(side = side, at = at, labels = actual_labels, ...)

    # Store format config in the args for later extraction
    if (!is.null(format_config)) {
      args$.maidr_format_config <- format_config
      args$.maidr_axis_side <- side  # 1=bottom, 2=left, 3=top, 4=right
    }

    # Ensure a device is open to suppress default graphics window
    ensure_maidr_device()

    # Call original axis with actual labels (strings, not function)
    result <- original_function(side, at = at, labels = actual_labels, ...)

    device_id <- grDevices::dev.cur()
    log_plot_call_to_device("axis", this_call, args, device_id)

    invisible(result)
  }

  wrapper
}

#' Clean MAIDR internal arguments from args list
#'
#' Removes internal arguments (starting with .maidr_) from an args list
#' before passing to original functions during replay.
#'
#' @param args List of arguments
#' @return Cleaned args list without .maidr_* entries
#' @keywords internal
clean_maidr_args <- function(args) {
  if (is.null(args) || length(args) == 0) {
    return(args)
  }

  # Remove args that start with .maidr_
  maidr_args <- grepl("^\\.maidr_", names(args))
  if (any(maidr_args)) {
    args <- args[!maidr_args]
  }

  args
}


#' Restore original functions
#'
#' Deactivates patching by flipping the active flag. Wrappers remain in the
#' namespace but act as pass-through (calling the original function directly).
#' This avoids modifying the locked namespace or the search path.
#'
#' @return NULL (invisible)
#' @keywords internal
restore_original_functions <- function() {
  # Deactivate patching - wrappers will pass through to originals

  .maidr_patching_env$.patching_active <- FALSE

  invisible(NULL)
}

#' Get recorded plot calls
#'
#' @param device_id Graphics device ID (defaults to current device)
#' @return List of recorded plot calls
#' @keywords internal
get_plot_calls <- function(device_id = grDevices::dev.cur()) {
  get_device_calls(device_id)
}

#' Clear recorded plot calls
#'
#' @param device_id Graphics device ID (defaults to current device)
#' @return NULL (invisible)
#' @keywords internal
clear_plot_calls <- function(device_id = grDevices::dev.cur()) {
  clear_device_storage(device_id)
  invisible(NULL)
}

#' Check if patching is active
#'
#' @return TRUE if patching is active, FALSE otherwise
#' @keywords internal
is_patching_active <- function() {
  isTRUE(.maidr_patching_env$.patching_active)
}


#' Note the random state a Base R call starts from
#'
#' Called by every recording wrapper before it draws (`ensure_maidr_device()`),
#' as `note_knit_call_start()` is, and read by `log_plot_call_to_device()`
#' once the call has drawn: the one place every wrapper passes through before
#' the original function runs, so none can record a call without it.
#'
#' @return NULL (invisible)
#' @keywords internal
#' @noRd
note_call_random_state <- function() {
  .maidr_call_start$rng_state <- recorded_random_state()
  invisible(NULL)
}

#' The state of R's random number generator, if it has one
#'
#' `.Random.seed` in the global environment, or NULL before anything in the
#' session has drawn a random number.
#'
#' @return An integer vector, or NULL
#' @keywords internal
#' @noRd
recorded_random_state <- function() {
  get0(".Random.seed", envir = globalenv(), inherits = FALSE)
}

#' Evaluate an expression from a recorded random state, then put the
#' caller's back
#'
#' A chart that draws random numbers -- `wordcloud()` places its words at
#' random angles, `stripchart(method = "jitter")` jitters its points -- is
#' drawn again when maidr exports it. Drawn from whatever state the session
#' had by then, it came out differently from the chart the reader was shown,
#' and differently again on each save. From the state the call started from,
#' it is the same chart.
#'
#' The caller's state is restored afterwards, so exporting a chart does not
#' move the session's random numbers on, which would change what a script's
#' `set.seed()` gives every call after it.
#'
#' A call made before anything in the session drew a random number has no
#' state to record: R makes one, from the clock, as the call draws its first.
#' Such a call is drawn again from whatever state the session has then, as
#' every call was before; `set.seed()` before it makes it reproducible.
#'
#' A call whose own arguments draw random numbers, `wordcloud(w, rpois(5,
#' 9))`, drew them before the chart did; replayed, those arguments are the
#' values already drawn, so the chart starts a few draws earlier than it did
#' and may differ, as before.
#'
#' @param state The recorded `.Random.seed`
#' @param expr The expression, evaluated lazily
#' @return The value of `expr`
#' @keywords internal
#' @noRd
with_random_state <- function(state, expr) {
  previous <- recorded_random_state()
  on.exit(
    if (is.null(previous)) {
      if (exists(".Random.seed", envir = globalenv(), inherits = FALSE)) {
        rm(".Random.seed", envir = globalenv())
      }
    } else {
      assign(".Random.seed", previous, envir = globalenv())
    },
    add = TRUE
  )
  assign(".Random.seed", state, envir = globalenv())
  expr
}
