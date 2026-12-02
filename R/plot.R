#' Colour palette for HERI classes
#'
#' @param n Number of classes (default 5).
#' @param alpha Opacity, between 0 and 1.
#' @return A character vector of colours, from very low (green) to very
#'   high (dark red) risk.
#' @export
#' @examples
#' heri_palette()
heri_palette <- function(n = 5, alpha = 1) {
  base <- c("#1a9641", "#a6d96a", "#ffffbf", "#fdae61", "#d7191c")
  cols <- if (n == 5) base else grDevices::colorRampPalette(base)(n)
  add_alpha(cols, alpha)
}

#' Add transparency to colours
#'
#' @param col Vector of colours (names or hex codes).
#' @param alpha Opacity, between 0 and 1.
#' @return Hex colours with alpha channel.
#' @export
#' @examples
#' add_alpha(c("red", "blue"), 0.5)
add_alpha <- function(col, alpha = 1) {
  if (missing(col)) stop("Please provide a vector of colours.", call. = FALSE)
  m <- grDevices::col2rgb(col) / 255
  grDevices::rgb(m[1, ], m[2, ], m[3, ], alpha = alpha)
}

#' Map of HERI classes
#'
#' Quick map of a HERI class raster, optionally with municipality
#' boundaries. For interactive maps with a background (OpenStreetMap etc.)
#' see the packages `tmap`, `mapview` or `leaflet`.
#'
#' @param x A categorical HERI raster, e.g. `heri_city(...)$heri_class`.
#' @param boundaries Optional `sf` polygons drawn on top.
#' @param main Title.
#' @param ... Passed to [terra::plot()].
#' @return Called for its side effect; returns `x` invisibly.
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' x <- heri_city("bologna", "night")
#' plot_heri(x$heri_class, mhr_boundaries("bologna", "comuni"),
#'           main = "Bologna - night HERI")
plot_heri <- function(x, boundaries = NULL, main = NULL, ...) {
  x <- as_spatraster(x)[[1]]
  n <- nrow(terra::levels(x)[[1]])
  if (is.null(n) || n == 0) n <- 5
  terra::plot(x, col = heri_palette(n), main = main, ...)
  if (!is.null(boundaries)) {
    b <- terra::project(terra::vect(boundaries), x)
    terra::lines(b, col = "grey30", lwd = 0.6)
  }
  invisible(x)
}
