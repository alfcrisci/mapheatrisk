#' Download MODIS LST, NDVI and land cover with urbanheatisland
#'
#' Uses the NASA AppEEARS client of the
#' [urbanheatisland](https://github.com/alfcrisci/urbanheatisland) package
#' to download, for an area of interest, the inputs of the HERI workflow:
#' MODIS land surface temperature (day and night, QC-filtered), NDVI and
#' land cover, and composites them over the chosen months and years (by
#' default the summers of the original study, May-September 2001-2013).
#'
#' Requires the suggested package `urbanheatisland` (and `httr2`) and
#' NASA Earthdata credentials, passed as arguments or in the environment
#' variables `EARTHDATA_USER` / `EARTHDATA_PASS`.
#'
#' One AppEEARS task per product and year is submitted, then all are
#' awaited; large areas or many years can take hours on the AppEEARS side.
#'
#' @param aoi Area of interest (`sf`, `sfc` or [terra::SpatVector]).
#' @param years Years to download.
#' @param months Months (1-12) to keep.
#' @param what Products to download: any of `"lst"`, `"ndvi"`, `"landcover"`.
#' @param composite `"summer"` (one composite over all months and years) or
#'   `"monthly"` (one layer per month, over all years).
#' @param template Optional grid ([terra::SpatRaster]) to which outputs are
#'   projected (bilinear for LST/NDVI, nearest for land cover), e.g.
#'   `mhr_grid(aoi)`.
#' @param lst_product,ndvi_product,landcover_product AppEEARS product IDs.
#'   Defaults: MOD11A2 (8-day LST, 1 km), MOD13Q1 (16-day NDVI, 250 m),
#'   MCD12Q1 (yearly IGBP land cover, 500 m).
#' @param landcover_year Year of the land-cover map (default: the median of
#'   `years`, minimum 2001).
#' @param outdir Directory for the downloaded files.
#' @param username,password Earthdata credentials.
#' @param keep_qc_classes MODIS LST QC classes to keep, see
#'   `urbanheatisland::decode_modis_qc()`.
#' @return A named list of [terra::SpatRaster]: `lst_day`, `lst_night`
#'   (degrees Celsius), `ndvi`, `landcover`, according to `what`.
#'   MCD12Q1 uses IGBP classes: with [lst_ndvi_model()] set
#'   `exclude_classes = c(15, 17, 255)` (snow/ice, water, fill).
#' @export
#' @examples
#' \dontrun{
#' aoi <- mhr_boundaries("firenze")
#' modis <- mhr_get_modis(aoi, years = 2019:2023, template = mhr_grid(aoi))
#' pop <- mhr_population("firenze", template = modis$lst_day, year = 2023)
#' h <- heri_index(modis$lst_night, pop$pop, pop$pop65)
#' }
mhr_get_modis <- function(aoi,
                          years = 2001:2013,
                          months = 5:9,
                          what = c("lst", "ndvi", "landcover"),
                          composite = c("summer", "monthly"),
                          template = NULL,
                          lst_product = "MOD11A2.061",
                          ndvi_product = "MOD13Q1.061",
                          landcover_product = "MCD12Q1.061",
                          landcover_year = max(2001L, as.integer(stats::median(years))),
                          outdir = file.path(mhr_data_dir(), "modis"),
                          username = NULL, password = NULL,
                          keep_qc_classes = c("good", "marginal")) {
  if (!requireNamespace("urbanheatisland", quietly = TRUE)) {
    stop("Package 'urbanheatisland' is needed for downloads:\n",
         "  remotes::install_github('alfcrisci/urbanheatisland')", call. = FALSE)
  }
  check_geojsonsf()
  what <- match.arg(what, several.ok = TRUE)
  composite <- match.arg(composite)
  uhi <- asNamespace("urbanheatisland")
  aoi_ll <- sf::st_transform(sf::st_union(sf::st_as_sf(as_spatvector(aoi))), 4326)

  auth <- uhi$lst_appeears_login(username, password)
  first <- min(months)
  last <- max(months)
  span <- function(y) {
    end <- seq(as.Date(sprintf("%d-%02d-01", y, last)), by = "month", length.out = 2)[2] - 1
    c(sprintf("%02d-01-%d", first, y), format(end, "%m-%d-%Y"))
  }

  # 1. submit all tasks -------------------------------------------------------
  jobs <- list()
  add_job <- function(key, product, layers, start, end) {
    id <- uhi$lst_appeears_submit_task(auth$token, aoi_ll, start, end,
                                       product = product, layers = layers,
                                       task_name = paste0("mapheatrisk_", key))
    jobs[[key]] <<- list(id = id, dir = file.path(outdir, key))
  }
  for (y in years) {
    s <- span(y)
    if ("lst" %in% what) {
      add_job(paste0("lst_", y), lst_product,
              c("LST_Day_1km", "QC_Day", "LST_Night_1km", "QC_Night"), s[1], s[2])
    }
    if ("ndvi" %in% what) {
      add_job(paste0("ndvi_", y), ndvi_product, "_250m_16_days_NDVI", s[1], s[2])
    }
  }
  if ("landcover" %in% what) {
    add_job(paste0("landcover_", landcover_year), landcover_product, "LC_Type1",
            sprintf("01-01-%d", landcover_year), sprintf("12-31-%d", landcover_year))
  }

  # 2. wait and download ------------------------------------------------------
  files <- unlist(lapply(jobs, function(j) {
    status <- uhi$lst_appeears_wait(j$id, auth$token)
    if (!identical(status, "done")) stop("AppEEARS task ", j$id, " ended with status ", status, call. = FALSE)
    uhi$lst_appeears_download(j$id, auth$token, j$dir)
  }), use.names = FALSE)

  in_months <- function(f) {
    doy <- regmatches(basename(f), regexpr("doy[0-9]{7}", basename(f)))
    d <- as.Date(sprintf("%s-01-01", substr(doy, 4, 7))) + as.integer(substr(doy, 8, 10)) - 1
    list(keep = as.integer(format(d, "%m")) %in% months, month = as.integer(format(d, "%m")),
         key = doy)
  }
  # urbanheatisland::composite_lst() fails on single-layer inputs
  comp <- function(r) if (terra::nlyr(r) == 1) r else uhi$composite_lst(r, fun = "mean")
  reduce <- function(r, month) {
    if (composite == "summer") return(comp(r))
    out <- lapply(sort(unique(month)), function(m) comp(r[[which(month == m)]]))
    out <- do.call(c, out)
    names(out) <- month.abb[sort(unique(month))]
    out
  }
  to_template <- function(r, method) {
    if (is.null(template)) r else terra::project(r, template, method = method)
  }

  res <- list()
  if ("lst" %in% what) {
    for (p in c("Day", "Night")) {
      lf <- grep(paste0("LST_", p, "_1km"), files, value = TRUE)
      qf <- grep(paste0("QC_", p), files, value = TRUE)
      im <- in_months(lf)
      lf <- lf[im$keep]
      mon <- im$month[im$keep]
      qmatch <- qf[match(in_months(lf)$key, in_months(qf)$key)]
      layers <- lapply(seq_along(lf), function(i) {
        uhi$read_lst_local(lf[i], qc_path = if (is.na(qmatch[i])) NULL else qmatch[i],
                           keep_qc_classes = keep_qc_classes)
      })
      r <- reduce(terra::rast(layers), mon)
      res[[paste0("lst_", tolower(p))]] <- to_template(r, "bilinear")
    }
  }
  if ("ndvi" %in% what) {
    nf <- grep("_250m_16_days_NDVI", files, value = TRUE)
    im <- in_months(nf)
    r <- terra::rast(nf[im$keep])
    r <- terra::classify(r, cbind(-Inf, -2000, NA)) * 1e-4
    res$ndvi <- to_template(reduce(r, im$month[im$keep]), "bilinear")
  }
  if ("landcover" %in% what) {
    lc <- terra::rast(grep("LC_Type1", files, value = TRUE)[1])
    res$landcover <- to_template(lc, "near")
  }
  res
}

#' HERI for any Italian area
#'
#' Computes HERI for an area of interest from an LST raster (e.g. from
#' [mhr_get_modis()]) and ISTAT census population ([mhr_population()]).
#'
#' @param lst Land surface temperature raster (the grid of the result).
#' @param aoi Area of interest.
#' @param regions ISTAT region codes covering `aoi`.
#' @param year ISTAT census year (2021 or 2023).
#' @param elderly Vulnerable population: `"65+"` (default) or `"75+"`.
#' @param population Optional two-layer raster (`pop` and `pop65` or `pop75`) already on the
#'   `lst` grid; if given, ISTAT data are not downloaded.
#' @param adaptive Optional adaptive-capacity layers, see [heri_index()];
#'   projected to the `lst` grid if needed.
#' @inheritParams heri_index
#' @inheritParams heri_classify
#' @return A two-layer [terra::SpatRaster]: `heri`, `heri_class`.
#' @export
#' @examples
#' \dontrun{
#' aoi <- sf::st_read("my_city.gpkg")
#' grid <- mhr_grid(aoi)
#' modis <- mhr_get_modis(aoi, years = 2019:2023, what = "lst", template = grid)
#' x <- heri_aoi(modis$lst_night, aoi, regions = 9, year = 2023)
#' plot_heri(x$heri_class)
#' }
heri_aoi <- function(lst, aoi, regions, year = 2021, population = NULL, elderly = "65+",
                     adaptive = NULL,
                     weights = c(hazard = 0.5, exposure = 0.25, vulnerability = 0.25),
                     breaks = c(0, 0.2, 0.4, 0.6, 0.8, 1)) {
  lst <- as_spatraster(lst)[[1]]
  pop <- population %||% mhr_population(aoi = aoi, regions = regions,
                                        template = lst, source = "istat", year = year,
                                        elderly = elderly)
  if (!is.null(adaptive)) adaptive <- align_adaptive(adaptive, lst)
  h <- heri_index(lst, pop[["pop"]], elderly_layer(pop), adaptive = adaptive, weights = weights)
  c(h, heri_classify(h, breaks = breaks))
}

# urbanheatisland converts the area of interest to GeoJSON with 'geojsonsf';
# without it its fallback does not return GeoJSON, so we require it here.
check_geojsonsf <- function() {
  if (!requireNamespace("geojsonsf", quietly = TRUE)) {
    stop("Package 'geojsonsf' is needed to send the area of interest to AppEEARS:\n",
         "  install.packages('geojsonsf')", call. = FALSE)
  }
  invisible(TRUE)
}
