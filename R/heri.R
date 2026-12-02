#' Min-max normalisation of a raster
#'
#' Rescales the non-missing values of a raster to the 0-1 range:
#' `(x - min(x)) / (max(x) - min(x))`.
#'
#' @param x A [terra::SpatRaster].
#' @return A [terra::SpatRaster] with values in `[0, 1]`.
#' @export
#' @examples
#' r <- terra::rast(matrix(c(10, 20, 30, NA), 2))
#' terra::values(normalize_minmax(r))
normalize_minmax <- function(x) {
  x <- as_spatraster(x)
  rng <- terra::global(x, range, na.rm = TRUE)
  out <- x
  for (i in seq_len(terra::nlyr(x))) {
    lo <- rng[i, 1]
    span <- rng[i, 2] - lo
    out[[i]] <- if (is.finite(span) && span > 0) (x[[i]] - lo) / span else x[[i]] * 0
  }
  out
}

#' Heat-related Elderly Risk Index (HERI)
#'
#' Computes the HERI following the risk triangle of Crichton (1999) as
#' implemented in Morabito et al. (2015): each component is min-max
#' normalised within the city and combined as a weighted sum.
#'
#' With the default weights the index is
#' \deqn{HERI = 0.5 \cdot H + 0.25 \cdot E + 0.25 \cdot V}
#' where `H` is the normalised land surface temperature (hazard), `E` the
#' normalised total population density (exposure) and `V` the normalised
#' density of people aged 65 and over (vulnerability). Cells where the
#' population is missing (uninhabited areas) get `E = V = 0`, so their risk
#' depends on the hazard only, as in the original analysis.
#'
#' **Adaptive capacity.** Factors that *reduce* the risk, such as nearby
#' drinking fountains, supermarkets, pharmacies or tree shade, can be added
#' with `adaptive`: a raster with one layer per factor, scored from 0 (no
#' access) to 1 (good access), e.g. from [access_layer()] or
#' [tree_cover_layer()]. Each factor `k` enters as a lack of access,
#' \deqn{HERI = w_H H + w_E E + w_V V + \sum_k w_k (1 - A_k)}
#' so that being far from relief raises the risk. `weights` must then contain
#' one element per layer of `adaptive`, named as the layer. Missing values in
#' `adaptive` are treated as no access (`A = 0`).
#'
#' @param hazard Land surface temperature, a [terra::SpatRaster].
#' @param exposure Total population density on the same grid.
#' @param vulnerability Elderly (>= 65) population density on the same grid.
#' @param adaptive Optional [terra::SpatRaster] of adaptive-capacity scores
#'   (0-1, 1 = good access), one named layer per factor, on the same grid.
#' @param weights Named numeric vector with elements `hazard`, `exposure`,
#'   `vulnerability` and, if `adaptive` is given, one element per layer of
#'   `adaptive`. They should sum to 1 for the index to stay in `[0, 1]`.
#' @param normalize If `TRUE` (default) `hazard`, `exposure` and
#'   `vulnerability` are min-max normalised first; set to `FALSE` if they
#'   already are. `adaptive` is never rescaled.
#' @return A single-layer [terra::SpatRaster] named `"heri"`.
#' @references
#' Morabito M., Crisci A., Gioli B., Gualtieri G., Toscano P., Di Stefano V.,
#' Orlandini S., Gensini G.F. (2015). Urban-hazard risk analysis: mapping of
#' heat-related risks in the elderly in major Italian cities.
#' PLoS ONE 10(5): e0127277. \doi{10.1371/journal.pone.0127277}
#' @seealso [heri_classify()], [heri_city()], [access_layer()],
#'   [tree_cover_layer()], [heri_sensitivity()]
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' h <- heri_index(mhr_rast("lst_summer", "padova"),
#'                 mhr_rast("pop", "padova"),
#'                 mhr_rast("pop65", "padova"))
#' h
heri_index <- function(hazard, exposure, vulnerability, adaptive = NULL,
                       weights = c(hazard = 0.5, exposure = 0.25, vulnerability = 0.25),
                       normalize = TRUE) {
  hazard <- as_spatraster(hazard)
  exposure <- as_spatraster(exposure)
  vulnerability <- as_spatraster(vulnerability)
  if (!is.null(adaptive)) adaptive <- as_spatraster(adaptive)
  check_weights(weights, if (!is.null(adaptive)) names(adaptive))
  same <- function(x) terra::compareGeom(hazard, x, stopOnError = FALSE)
  if (!same(exposure) || !same(vulnerability) || (!is.null(adaptive) && !same(adaptive))) {
    stop("`hazard`, `exposure`, `vulnerability` (and `adaptive`) must share the same grid ",
         "(extent, resolution and CRS). Use terra::resample() or terra::project().",
         call. = FALSE)
  }
  if (normalize) {
    hazard <- normalize_minmax(hazard)
    exposure <- normalize_minmax(exposure)
    vulnerability <- normalize_minmax(vulnerability)
  }
  people <- weights[["exposure"]] * exposure + weights[["vulnerability"]] * vulnerability
  people <- terra::classify(people, cbind(NA, 0))
  out <- weights[["hazard"]] * hazard + people
  if (!is.null(adaptive)) {
    for (k in names(adaptive)) {
      lack <- 1 - terra::classify(adaptive[[k]], cbind(NA, 0))
      out <- out + weights[[k]] * lack
    }
  }
  names(out) <- "heri"
  out
}

#' Classify HERI into risk levels
#'
#' @param x A HERI raster, see [heri_index()].
#' @param breaks Class limits. The default gives the five equal-width
#'   classes used in the paper.
#' @param labels Labels for the classes.
#' @return A categorical [terra::SpatRaster] with integer values
#'   `1:(length(breaks) - 1)`.
#' @export
#' @examples
#' r <- terra::rast(matrix(c(0.1, 0.3, 0.5, 0.7, 0.9, 1), 2))
#' terra::values(heri_classify(r))
heri_classify <- function(x,
                          breaks = c(0, 0.2, 0.4, 0.6, 0.8, 1),
                          labels = c("very low", "low", "moderate", "high", "very high")) {
  x <- as_spatraster(x)
  n <- length(breaks) - 1L
  if (length(labels) != n) {
    stop("`labels` must have length(breaks) - 1 elements.", call. = FALSE)
  }
  rcl <- cbind(breaks[-length(breaks)], breaks[-1], seq_len(n))
  out <- terra::classify(x, rcl, include.lowest = TRUE, right = FALSE)
  # values exactly equal to the upper limit go in the last class
  out <- terra::ifel(x == max(breaks), n, out)
  levels(out) <- data.frame(value = seq_len(n), heri_class = labels)
  names(out) <- "heri_class"
  out
}

#' HERI for one of the study cities
#'
#' Computes the index and its classes for a study city, using the summer
#' 2001-2013 LST of the study and population from either the 2001 census
#' grids of the original paper or the ISTAT census sections.
#'
#' @param city City name, see [mhr_cities()].
#' @param period `"day"` or `"night"`.
#' @param population `"study2001"` (default, reproduces the paper) or
#'   `"istat"` (ISTAT permanent census, see [mhr_population()]), or a
#'   two-layer raster (`pop` and `pop65` or `pop75`) on the LST grid.
#' @param year ISTAT census year when `population = "istat"`.
#' @param elderly Vulnerable population when `population = "istat"`: `"65+"`
#'   (default) or `"75+"`.
#' @param adaptive Optional adaptive-capacity layers, see [heri_index()];
#'   projected to the LST grid if needed.
#' @inheritParams heri_index
#' @inheritParams heri_classify
#' @return A two-layer [terra::SpatRaster]: `heri` (continuous) and
#'   `heri_class` (categorical).
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' x <- heri_city("bari", "night")
#' terra::freq(x$heri_class)
heri_city <- function(city, period = c("day", "night"),
                      population = "study2001", year = 2021, elderly = "65+",
                      adaptive = NULL,
                      weights = c(hazard = 0.5, exposure = 0.25, vulnerability = 0.25),
                      breaks = c(0, 0.2, 0.4, 0.6, 0.8, 1)) {
  period <- match.arg(period)
  lst <- mhr_rast("lst_summer", city, period = period)
  pop <- if (inherits(population, "SpatRaster")) population else
    mhr_population(city, template = lst, source = population, year = year, elderly = elderly)
  if (!is.null(adaptive)) adaptive <- align_adaptive(adaptive, lst)
  h <- heri_index(lst, pop[["pop"]], elderly_layer(pop), adaptive = adaptive, weights = weights)
  c(h, heri_classify(h, breaks = breaks))
}

align_adaptive <- function(adaptive, template) {
  adaptive <- as_spatraster(adaptive)
  if (terra::compareGeom(adaptive, template, stopOnError = FALSE)) return(adaptive)
  terra::project(adaptive, template, method = "bilinear")
}

check_weights <- function(weights, adaptive_names = NULL) {
  need <- c("hazard", "exposure", "vulnerability", adaptive_names)
  if (!is.null(adaptive_names) && (any(adaptive_names == "") ||
      any(adaptive_names %in% c("hazard", "exposure", "vulnerability")) ||
      anyDuplicated(adaptive_names))) {
    stop("Layers of `adaptive` need unique names different from ",
         "hazard/exposure/vulnerability, e.g. names(adaptive) <- c('fountains', 'trees').",
         call. = FALSE)
  }
  if (!is.numeric(weights) || !all(need %in% names(weights))) {
    stop("`weights` must be a named numeric vector with elements ",
         paste(need, collapse = ", "), ".", call. = FALSE)
  }
  if (any(weights[need] < 0)) stop("`weights` must be non-negative.", call. = FALSE)
  if (abs(sum(weights[need]) - 1) > 1e-8) {
    warning("`weights` do not sum to 1: HERI will not be in [0, 1].", call. = FALSE)
  }
  invisible(TRUE)
}

as_spatraster <- function(x) {
  if (inherits(x, "SpatRaster")) return(x)
  if (is.character(x)) return(terra::rast(x))
  if (inherits(x, c("RasterLayer", "RasterStack", "RasterBrick"))) return(terra::rast(x))
  stop("Expected a terra::SpatRaster (or a file path).", call. = FALSE)
}
