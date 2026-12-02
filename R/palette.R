#' Colour palettes for mapheatrisk maps
#'
#' Continuous palettes suited to the layers of the package:
#' * `"heat"`: pale yellow to dark red (LST, continuous HERI). Default palette
#'   set for [terra::plot()] when the package is attached;
#' * `"population"`: pale to dark purple (population, elderly population);
#' * `"access"`: white to dark blue (access scores, tree cover);
#' * `"stability"`: red (unstable) to green (stable), for [heri_sensitivity()].
#'
#' @param type Palette name, see above.
#' @param n Number of colours.
#' @return A character vector of colours.
#' @seealso [mhr_set_terra_palette()], [heri_palette()] for the risk classes.
#' @export
#' @examples
#' mhr_palette("heat", 5)
#' r <- terra::rast(matrix(1:100, 10))
#' terra::plot(r, col = mhr_palette("population"))
mhr_palette <- function(type = c("heat", "population", "access", "stability"), n = 100) {
  type <- match.arg(type)
  switch(type,
    heat = grDevices::hcl.colors(n, "YlOrRd", rev = TRUE),
    population = grDevices::hcl.colors(n, "Purples 3", rev = TRUE),
    access = grDevices::hcl.colors(n, "Blues 3", rev = TRUE),
    stability = grDevices::hcl.colors(n, "RdYlGn"))
}

#' Set the default palette of terra::plot()
#'
#' Sets the `terra.pal` option, used by [terra::plot()] for continuous
#' rasters when no `col` is given. When mapheatrisk is attached
#' (`library(mapheatrisk)`) the `"heat"` palette is set automatically, unless
#' the user has already set `terra.pal` or has set
#' `options(mapheatrisk.terra_pal = FALSE)`; the previous value is restored
#' when the package is detached.
#'
#' The `terra.pal` option is supported by recent versions of terra
#' (about 1.7-78 and later); with older versions it has no effect.
#'
#' @param pal A vector of colours, or a palette name for [mhr_palette()].
#'   `NULL` restores the terra default (viridis).
#' @return The previous value of the option, invisibly.
#' @export
#' @examples
#' old <- mhr_set_terra_palette("population")
#' terra::plot(terra::rast(matrix(1:100, 10)))
#' mhr_set_terra_palette(old)
mhr_set_terra_palette <- function(pal = "heat") {
  if (is.character(pal) && length(pal) == 1 &&
      pal %in% c("heat", "population", "access", "stability")) {
    pal <- mhr_palette(pal)
  }
  old <- options(terra.pal = pal)
  if (!terra_supports_pal()) {
    message("This version of terra ignores the 'terra.pal' option: ",
            "update terra, or pass col = mhr_palette() to terra::plot().")
  }
  invisible(old$terra.pal)
}

terra_supports_pal <- function() {
  exists(".default.pal", envir = asNamespace("terra"), inherits = FALSE)
}
