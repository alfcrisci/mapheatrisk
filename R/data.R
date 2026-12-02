#' Cities included in the study
#'
#' The 11 Italian cities with more than 200,000 inhabitants analysed in
#' Morabito et al. (2015).
#'
#' @return A character vector of lower-case city names.
#' @export
#' @examples
#' mhr_cities()
mhr_cities <- function() {
  c("bari", "bologna", "catania", "firenze", "genova", "milano",
    "napoli", "padova", "palermo", "roma", "torino")
}

# ISTAT region code of each study city
mhr_city_region <- function(city) {
  codes <- c(bari = 16L, bologna = 8L, catania = 19L, firenze = 9L, genova = 7L,
             milano = 3L, napoli = 15L, padova = 5L, palermo = 19L, roma = 12L,
             torino = 1L)
  unname(codes[city])
}

#' Where mapheatrisk keeps downloaded data
#'
#' The package does not ship data. Study data (2001-2013 rasters, 2001
#' census grids, boundaries) and ISTAT census files are downloaded on demand
#' into a data directory. Its location is, in order of precedence:
#' the option `mapheatrisk.data_dir`, the environment variable
#' `MAPHEATRISK_DATA`, or the user cache directory
#' (`tools::R_user_dir("mapheatrisk", "cache")`).
#'
#' @param path Directory to use for the current session. It can also be a
#'   folder that already contains the unzipped study data (e.g. a local copy
#'   of the `studydata/` folder).
#' @return `mhr_data_dir()` returns the directory path.
#'   `mhr_set_data_dir()` returns the previous value invisibly.
#' @export
#' @examples
#' mhr_data_dir()
mhr_data_dir <- function() {
  d <- getOption("mapheatrisk.data_dir", Sys.getenv("MAPHEATRISK_DATA", ""))
  if (!nzchar(d)) d <- tools::R_user_dir("mapheatrisk", which = "cache")
  normalizePath(d, winslash = "/", mustWork = FALSE)
}

#' @rdname mhr_data_dir
#' @export
mhr_set_data_dir <- function(path) {
  old <- options(mapheatrisk.data_dir = normalizePath(path, winslash = "/", mustWork = FALSE))
  invisible(old$mapheatrisk.data_dir)
}

#' URL of the study-data archives
#'
#' The study data are published as assets of a GitHub Release of the
#' package repository. The URLs can be overridden with the options
#' `mapheatrisk.studydata_url` and `mapheatrisk.legacydata_url`.
#'
#' @param what `"study"` (rasters and boundaries used by the package
#'   functions, about 50 MB zipped) or `"legacy"` (intermediate RDS files of the
#'   original 2015 scripts, about 90 MB zipped).
#' @return A URL.
#' @export
#' @examples
#' mhr_studydata_url()
mhr_studydata_url <- function(what = c("study", "legacy")) {
  what <- match.arg(what)
  base <- "https://github.com/alfcrisci/mapheatrisk/releases/download/studydata-v1/"
  switch(what,
    study = getOption("mapheatrisk.studydata_url",
                      paste0(base, "mapheatrisk_studydata_v1.zip")),
    legacy = getOption("mapheatrisk.legacydata_url",
                       paste0(base, "mapheatrisk_legacydata_v1.zip")))
}

#' Download the study data
#'
#' Downloads and unzips the data used in Morabito et al. (2015) into
#' [mhr_data_dir()]: summer LST at 100 m, 2001 census population grids
#' (total and >= 65), published HERI classes, monthly MODIS LST and NDVI,
#' GlobCover, and the study-area / municipality boundaries.
#'
#' @param what `"study"`, `"legacy"` or both, see [mhr_studydata_url()].
#' @param dir Destination directory.
#' @param overwrite Download again even if the data are already present.
#' @param timeout Download timeout in seconds.
#' @return The data directory, invisibly.
#' @export
#' @examples
#' \dontrun{
#' mhr_download_study_data()
#' }
mhr_download_study_data <- function(what = "study", dir = mhr_data_dir(),
                                    overwrite = FALSE, timeout = 3600) {
  what <- match.arg(what, c("study", "legacy"), several.ok = TRUE)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  marker <- c(study = "boundaries.gpkg", legacy = "legacy_data")
  for (w in what) {
    if (!overwrite && file.exists(file.path(dir, marker[[w]]))) {
      message("Study data (", w, ") already in ", dir)
      next
    }
    zip <- file.path(tempdir(), basename(mhr_studydata_url(w)))
    old <- options(timeout = max(timeout, getOption("timeout")))
    on.exit(options(old), add = TRUE)
    message("Downloading ", mhr_studydata_url(w))
    utils::download.file(mhr_studydata_url(w), zip, mode = "wb", quiet = FALSE)
    utils::unzip(zip, exdir = dir)
    unlink(zip)
  }
  invisible(dir)
}

has_study_data <- function() {
  file.exists(file.path(mhr_data_dir(), "boundaries.gpkg"))
}

study_path <- function(rel) {
  path <- file.path(mhr_data_dir(), rel)
  if (!file.exists(path)) {
    if (!has_study_data()) {
      stop("Study data not found in ", mhr_data_dir(), ".\n",
           "Run mhr_download_study_data() or point mhr_set_data_dir() to a ",
           "local copy.", call. = FALSE)
    }
    stop("File not found in the study data: ", rel, call. = FALSE)
  }
  path
}

#' Path to a study raster
#'
#' Builds the path of one of the GeoTIFF files of the study data (see
#' [mhr_download_study_data()]), so that users do not need to know the
#' original file naming conventions.
#'
#' @param layer One of:
#'   * `"lst_summer"`: summer (May-September 2001-2013) LST at 100 m, LAEA (EPSG:3035);
#'   * `"pop"`: total population density at 100 m (2001 census, JRC grid);
#'   * `"pop65"`: population aged >= 65 at 100 m (2001 census, JRC grid);
#'   * `"heri_class"`: published HERI risk classes at 100 m;
#'   * `"lst_monthly"`: monthly MODIS LST at 250 m, WGS84;
#'   * `"ndvi"`: monthly MODIS NDVI at 250 m, WGS84;
#'   * `"landcover"`: ESA GlobCover at 250 m, WGS84.
#' @param city City name, see [mhr_cities()].
#' @param period `"day"` or `"night"`, for `lst_summer`, `lst_monthly`
#'   and `heri_class`.
#' @param month Italian three-letter month abbreviation (`"mag"`, `"giu"`,
#'   `"lug"`, `"ago"`, `"set"`), for `lst_monthly` and `ndvi`.
#' @return A file path. An error is raised if the file does not exist.
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' mhr_file("lst_summer", "firenze", period = "night")
mhr_file <- function(layer = c("lst_summer", "pop", "pop65", "heri_class",
                               "lst_monthly", "ndvi", "landcover"),
                     city,
                     period = c("day", "night"),
                     month = c("mag", "giu", "lug", "ago", "set")) {
  layer <- match.arg(layer)
  city <- match.arg(tolower(city), mhr_cities())
  period <- match.arg(period)
  month <- match.arg(month)
  p3 <- if (period == "day") "day" else "nig"

  rel <- switch(layer,
    lst_summer  = file.path("summer_LST_layer_100m",
                            sprintf("%s_summer_%s_LST_100m.tif", city, p3)),
    pop         = file.path("pop_city_layers", sprintf("pop_%s.masked.tif", city)),
    pop65       = file.path("pop_city_layers", sprintf("popover65%s.masked.tif", city)),
    heri_class  = file.path("class_risk_layers",
                            sprintf("r_classrisk_summer_%s_%s.tif", p3, city)),
    lst_monthly = file.path("monthly_lst_city_layers",
                            sprintf("r_%s_lst_%s_%s.tif", city, period, month)),
    ndvi        = file.path("ndvi_city_layers", sprintf("%s_ndvi_%s_n.tif", city, month)),
    landcover   = file.path("land_cover_layers", sprintf("r_globcover_%s.tif", city))
  )
  study_path(rel)
}

#' Read a study raster
#'
#' Convenience wrapper around [mhr_file()] and [terra::rast()].
#'
#' @inheritParams mhr_file
#' @param ... Passed to [mhr_file()] (`period`, `month`).
#' @return A [terra::SpatRaster].
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' mhr_rast("lst_summer", "bari")
mhr_rast <- function(layer, city, ...) {
  terra::rast(mhr_file(layer, city, ...))
}

#' Study-area and municipality boundaries
#'
#' @param city Optional city name; if `NULL` all cities are returned.
#' @param layer `"areas"` (one polygon per study area / Functional Urban
#'   Area) or `"comuni"` (municipalities inside each study area).
#' @return An `sf` object in ETRS89-LAEA (EPSG:3035).
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' mhr_boundaries("firenze", "comuni")
mhr_boundaries <- function(city = NULL, layer = c("areas", "comuni")) {
  layer <- match.arg(layer)
  x <- sf::st_read(study_path("boundaries.gpkg"), layer = layer, quiet = TRUE)
  if (!is.null(city)) {
    city <- match.arg(tolower(city), mhr_cities(), several.ok = TRUE)
    x <- x[x$city %in% city, ]
  }
  x
}
