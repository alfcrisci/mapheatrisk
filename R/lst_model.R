#' Model land surface temperature from NDVI by land-cover class
#'
#' For each land-cover class a Generalized Additive Model
#' `lst ~ s(ndvi)` ([mgcv::gam()]) is fitted on the cells of that class;
#' if the GAM cannot be fitted a linear model is used instead. The fitted
#' values give an LST field driven by vegetation and land cover, which is
#' the first step used in the paper to bring MODIS LST to finer scales.
#'
#' @param ndvi NDVI raster ([terra::SpatRaster]).
#' @param lst LST raster (degrees Celsius) on the same grid.
#' @param cover Land-cover raster (e.g. ESA GlobCover classes) on the same grid.
#' @param min_lst LST values below this threshold are treated as missing
#'   (cloud contamination). Default 10.
#' @param min_pixels Minimum number of valid cells needed to fit a model for
#'   a class. Classes with fewer cells are left empty. Default 150.
#' @param exclude_classes Land-cover classes not modelled. Default: GlobCover
#'   classes >= 200 (bare areas, water, snow, no data). For MODIS MCD12Q1
#'   IGBP classes (see [mhr_get_modis()]) use `c(15, 17, 255)`.
#' @param fill_gaps If `FALSE` (default, as in the original analysis)
#'   predictions are returned only where LST was observed. If `TRUE`
#'   predictions are also made where LST is missing but NDVI and cover are
#'   available.
#' @param filename Optional output file (GeoTIFF) for the two layers.
#' @param overwrite Overwrite `filename` if it exists.
#' @return A two-layer [terra::SpatRaster] (`lst_fit`, `lst_residual`).
#'   The fitted models are attached as attribute `"models"`: a named list
#'   (one element per land-cover class).
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' res <- lst_ndvi_model(mhr_rast("ndvi", "bari", month = "ago"),
#'                       mhr_rast("lst_monthly", "bari", period = "day", month = "ago"),
#'                       mhr_rast("landcover", "bari"))
#' res
#' names(attr(res, "models"))
lst_ndvi_model <- function(ndvi, lst, cover,
                           min_lst = 10,
                           min_pixels = 150,
                           exclude_classes = 200:255,
                           fill_gaps = FALSE,
                           filename = NULL,
                           overwrite = FALSE) {
  ndvi <- as_spatraster(ndvi)
  lst <- as_spatraster(lst)
  cover <- as_spatraster(cover)
  terra::compareGeom(ndvi, lst, cover)

  d <- data.frame(ndvi = terra::values(ndvi, mat = FALSE),
                  lst = terra::values(lst, mat = FALSE),
                  cover = terra::values(cover, mat = FALSE))
  d$lst[!is.na(d$lst) & d$lst < min_lst] <- NA
  d$cell <- seq_len(nrow(d))

  ok_fit <- stats::complete.cases(d)
  ok_pred <- if (fill_gaps) stats::complete.cases(d[c("ndvi", "cover")]) else ok_fit

  fit <- rep(NA_real_, nrow(d))
  resid <- rep(NA_real_, nrow(d))
  models <- list()

  classes <- sort(unique(d$cover[ok_fit]))
  classes <- setdiff(classes, exclude_classes)

  for (k in classes) {
    train <- d[ok_fit & d$cover == k, ]
    if (nrow(train) <= min_pixels) next
    m <- tryCatch(mgcv::gam(lst ~ s(ndvi), data = train),
                  error = function(e) stats::lm(lst ~ ndvi, data = train))
    models[[as.character(k)]] <- m
    target <- d[ok_pred & d$cover == k, ]
    fit[target$cell] <- as.vector(stats::predict(m, newdata = target))
    resid[train$cell] <- train$lst - as.vector(stats::fitted(m))
  }

  if (length(models) == 0) {
    warning("No land-cover class had enough valid cells to fit a model.", call. = FALSE)
  }

  out <- c(terra::setValues(ndvi, fit), terra::setValues(ndvi, resid))
  names(out) <- c("lst_fit", "lst_residual")
  if (!is.null(filename)) {
    out <- terra::writeRaster(out, filename, overwrite = overwrite)
  }
  attr(out, "models") <- models
  out
}
