#' Sensitivity of HERI classes to the weights
#'
#' The weights of [heri_index()] are an expert choice. This function
#' recomputes the risk classes `n` times, each time multiplying every weight
#' by a random factor between `1 - variation` and `1 + variation` (then
#' rescaling so that they keep the same sum), and measures how often each
#' cell keeps the class it has with the reference weights.
#'
#' @inheritParams heri_index
#' @inheritParams heri_classify
#' @param n Number of random weight sets.
#' @param variation Maximum relative change of each weight (0.2 = +-20%).
#' @param seed Optional random seed, for reproducible results.
#' @return A list with:
#'   * `stability`: [terra::SpatRaster], share of runs (0-1) in which the cell
#'     keeps its reference class;
#'   * `runs`: `data.frame` with the weights of each run and the percentage
#'     of cells whose class changed;
#'   * `reference`: the reference classes ([heri_classify()] output).
#' @export
#' @examples
#' set.seed(1)
#' g <- terra::rast(nrows = 20, ncols = 20, xmin = 0, xmax = 2000, ymin = 0, ymax = 2000,
#'                  crs = "EPSG:3035")
#' lst <- terra::init(g, "x") / 100 + terra::init(g, stats::runif) * 5
#' pop <- terra::init(g, "y")
#' p65 <- pop * terra::init(g, stats::runif)
#' s <- heri_sensitivity(lst, pop, p65, n = 20)
#' summary(s$runs$pct_changed)
#' terra::plot(s$stability)
heri_sensitivity <- function(hazard, exposure, vulnerability, adaptive = NULL,
                             weights = c(hazard = 0.5, exposure = 0.25, vulnerability = 0.25),
                             breaks = c(0, 0.2, 0.4, 0.6, 0.8, 1),
                             n = 100, variation = 0.2, seed = NULL) {
  hazard <- as_spatraster(hazard)[[1]]
  adaptive_names <- if (!is.null(adaptive)) names(as_spatraster(adaptive)) else NULL
  check_weights(weights, adaptive_names)
  if (variation < 0 || variation >= 1) stop("`variation` must be in [0, 1).", call. = FALSE)
  if (!is.null(seed)) set.seed(seed)

  # normalised components as columns of a matrix (one pass on the rasters)
  comp <- cbind(
    hazard = terra::values(normalize_minmax(hazard), mat = FALSE),
    exposure = terra::values(normalize_minmax(as_spatraster(exposure)[[1]]), mat = FALSE),
    vulnerability = terra::values(normalize_minmax(as_spatraster(vulnerability)[[1]]), mat = FALSE))
  comp[is.na(comp[, "exposure"]) | is.na(comp[, "vulnerability"]), c("exposure", "vulnerability")] <- 0
  if (!is.null(adaptive)) {
    a <- terra::values(as_spatraster(adaptive), mat = TRUE)
    a[is.na(a)] <- 0
    colnames(a) <- adaptive_names
    comp <- cbind(comp, 1 - a)
  }
  wn <- colnames(comp)
  w0 <- weights[wn]
  ok <- !is.na(comp[, "hazard"])

  classes <- function(w) {
    x <- as.vector(comp[ok, , drop = FALSE] %*% w)
    findInterval(x, breaks, rightmost.closed = TRUE, all.inside = TRUE)
  }
  ref <- classes(w0)
  same <- numeric(sum(ok))
  runs <- vector("list", n)
  for (i in seq_len(n)) {
    w <- w0 * stats::runif(length(w0), 1 - variation, 1 + variation)
    w <- w / sum(w) * sum(w0)
    eq <- classes(w) == ref
    same <- same + eq
    runs[[i]] <- c(run = i, w, pct_changed = 100 * mean(!eq))
  }
  stab <- rep(NA_real_, length(ok))
  stab[ok] <- same / n
  stability <- terra::setValues(terra::rast(hazard), stab)
  names(stability) <- "stability"

  h <- terra::setValues(terra::rast(hazard), {
    v <- rep(NA_real_, length(ok)); v[ok] <- as.vector(comp[ok, , drop = FALSE] %*% w0); v
  })
  list(stability = stability,
       runs = as.data.frame(do.call(rbind, runs)),
       reference = heri_classify(h, breaks = breaks))
}
