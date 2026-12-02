.mhr_state <- new.env(parent = emptyenv())

.onAttach <- function(libname, pkgname) {
  .mhr_state$set_pal <- FALSE
  if (isFALSE(getOption("mapheatrisk.terra_pal"))) return(invisible())
  if (!is.null(getOption("terra.pal"))) return(invisible())
  options(terra.pal = mhr_palette("heat"))
  .mhr_state$set_pal <- TRUE
  invisible()
}

.onDetach <- function(libpath) {
  # restore terra's default only if we set it and nobody changed it since
  if (isTRUE(.mhr_state$set_pal) && identical(getOption("terra.pal"), mhr_palette("heat"))) {
    options(terra.pal = NULL)
  }
  invisible()
}
