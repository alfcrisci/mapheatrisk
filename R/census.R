#' Regular grid for an area of interest
#'
#' Creates an empty raster aligned to multiples of `res`, in ETRS89-LAEA
#' (EPSG:3035) by default, the grid system of the original study and of the
#' European statistical grids.
#'
#' @param aoi An `sf`/`sfc` polygon or a [terra::SpatVector].
#' @param res Cell size in CRS units (metres). Default 100.
#' @param crs Target CRS. Default `"EPSG:3035"`.
#' @return An empty [terra::SpatRaster].
#' @export
#' @examples
#' aoi <- sf::st_as_sfc(sf::st_bbox(c(xmin = 11.2, ymin = 43.75, xmax = 11.3, ymax = 43.8),
#'                                  crs = 4326))
#' mhr_grid(aoi)
mhr_grid <- function(aoi, res = 100, crs = "EPSG:3035") {
  v <- terra::project(as_spatvector(aoi), crs)
  e <- terra::ext(v)
  e <- terra::ext(floor(e$xmin / res) * res, ceiling(e$xmax / res) * res,
                  floor(e$ymin / res) * res, ceiling(e$ymax / res) * res)
  terra::rast(e, resolution = res, crs = crs)
}

#' ISTAT census sections with total and elderly population
#'
#' Downloads (once, then cached in [mhr_data_dir()]) the ISTAT 2021
#' territorial bases (census-section polygons) and the census-section data
#' of the permanent population census, keeps the sections intersecting
#' `aoi` and returns, for each section, the resident population and the
#' elderly population (aged 65 and over, or 75 and over).
#'
#' ISTAT files (CC BY 4.0):
#' * polygons: `https://www.istat.it/storage/cartografia/basi_territoriali/2021/Rxx_21.zip`
#' * data: `https://esploradati.istat.it/databrowser/DWL/PERMPOP/SUBCOM/Dati_regionali_<year>.zip`
#'
#' The data files (CSV or Excel, one per region) follow the record layout of
#' previous censuses: `P1`
#' resident population, `P27`, `P28`, `P29` population aged 65-69, 70-74
#' and over 74. The elderly population is `P27 + P28 + P29` for
#' `elderly = "65+"` and `P29` for `elderly = "75+"`. Use `pop_var` /
#' `age65_vars` if ISTAT changes the codes.
#'
#' @param aoi Area of interest (`sf`, `sfc` or [terra::SpatVector]).
#' @param regions ISTAT region codes (1-20) covering `aoi`.
#' @param year Census year of the population data: `2021` or `2023` (both on
#'   the 2021 territorial bases).
#' @param pop_var Column with the total resident population.
#' @param elderly `"65+"` (default, as in the original study) or `"75+"`.
#' @param age65_vars Columns summed to obtain the elderly population.
#'   Default: chosen from `elderly`.
#' @param sections_zip,data_zip Optional local paths of already downloaded
#'   ISTAT archives (useful behind a proxy or offline).
#' @return An `sf` object (EPSG:32632, as distributed by ISTAT) with columns
#'   `SEZ21_ID`, `PRO_COM`, `pop` and `pop65` (or `pop75`).
#' @export
#' @examples
#' \dontrun{
#' fi <- mhr_boundaries("firenze")
#' sez <- istat_census_sections(fi, regions = 9)
#' }
istat_census_sections <- function(aoi, regions, year = c(2021, 2023),
                                  pop_var = "P1", elderly = c("65+", "75+"),
                                  age65_vars = NULL,
                                  sections_zip = NULL, data_zip = NULL) {
  year <- as.integer(match.arg(as.character(year[1]), c("2021", "2023")))
  elderly <- match.arg(elderly)
  ecol <- elderly_col(elderly)
  age65_vars <- age65_vars %||% switch(elderly, "65+" = c("P27", "P28", "P29"), "75+" = "P29")
  regions <- as.integer(regions)
  aoi_sf <- sf::st_as_sf(as_spatvector(aoi))

  # polygons ---------------------------------------------------------------
  secs <- do.call(rbind, lapply(seq_along(regions), function(i) {
    r <- regions[i]
    zip <- if (!is.null(sections_zip)) sections_zip[i] else
      istat_fetch(sprintf("https://www.istat.it/storage/cartografia/basi_territoriali/2021/R%02d_21.zip", r))
    shp <- unzip_find(zip, "\\.shp$")
    s <- sf::st_read(shp, quiet = TRUE)
    names(s)[tolower(names(s)) == "sez21_id"] <- "SEZ21_ID"
    names(s)[tolower(names(s)) == "pro_com"] <- "PRO_COM"
    a <- sf::st_transform(sf::st_geometry(aoi_sf), sf::st_crs(s))
    s <- s[lengths(sf::st_intersects(s, sf::st_union(a))) > 0, c("SEZ21_ID", "PRO_COM")]
    s
  }))
  if (nrow(secs) == 0) stop("No census section intersects `aoi`: check `regions`.", call. = FALSE)

  # population data ----------------------------------------------------------
  dzip <- data_zip %||% istat_fetch(sprintf(
    "https://esploradati.istat.it/databrowser/DWL/PERMPOP/SUBCOM/Dati_regionali_%d.zip", year))
  dat <- do.call(rbind, lapply(regions, function(r) read_istat_section_data(dzip, r)))

  need <- c(pop_var, age65_vars)
  miss <- setdiff(need, names(dat))
  if (length(miss)) {
    stop("Columns not found in the ISTAT data: ", paste(miss, collapse = ", "),
         ".\nAvailable: ", paste(utils::head(names(dat), 60), collapse = ", "),
         "\nSet `pop_var` / `age65_vars`.", call. = FALSE)
  }
  num <- function(x) suppressWarnings(as.numeric(gsub(",", ".", as.character(x))))
  dat$pop <- num(dat[[pop_var]])
  dat[[ecol]] <- rowSums(sapply(dat[age65_vars], num), na.rm = TRUE)

  secs$key <- num(secs$SEZ21_ID)
  out <- merge(secs, dat[c(".key", "pop", ecol)], by.x = "key", by.y = ".key", all.x = TRUE)
  out$key <- NULL
  out$pop[is.na(out$pop)] <- 0
  out[[ecol]][is.na(out[[ecol]])] <- 0
  out
}

#' Rasterize census counts on a regular grid
#'
#' Distributes the counts of each polygon (e.g. census section) over the
#' grid cells it covers, proportionally to the covered area, and returns
#' densities. Totals are preserved: polygons smaller than a sub-cell are
#' assigned to the cell containing their centroid.
#'
#' @param x `sf` polygons with count columns, e.g. from
#'   [istat_census_sections()].
#' @param fields Names of the count columns.
#' @param template Target grid ([terra::SpatRaster]), e.g. from [mhr_grid()]
#'   or an LST raster.
#' @param unit `"km2"` (inhabitants per km², as the 2001 study grids) or
#'   `"cell"` (inhabitants per cell).
#' @param factor Sub-sampling factor used to compute covered areas
#'   (default 10, i.e. 10 m sub-cells for a 100 m grid).
#' @return A [terra::SpatRaster] with one layer per field.
#' @export
#' @examples
#' p <- sf::st_sf(pop = c(100, 50),
#'                geometry = sf::st_sfc(
#'                  sf::st_polygon(list(rbind(c(0, 0), c(200, 0), c(200, 100), c(0, 100), c(0, 0)))),
#'                  sf::st_polygon(list(rbind(c(0, 100), c(200, 100), c(200, 200), c(0, 200), c(0, 100)))),
#'                  crs = 3035))
#' g <- terra::rast(terra::ext(0, 200, 0, 200), resolution = 100, crs = "EPSG:3035")
#' terra::values(census_to_grid(p, "pop", g, unit = "cell"))
census_to_grid <- function(x, fields, template, unit = c("km2", "cell"), factor = 10L) {
  unit <- match.arg(unit)
  template <- as_spatraster(template)[[1]]
  v <- terra::project(as_spatvector(x), template)
  v$.id <- seq_len(nrow(v))
  fine <- terra::disagg(terra::rast(template), fact = factor)
  idr <- terra::rasterize(v, fine, field = ".id")
  ids <- terra::values(idr, mat = FALSE)
  ncell_poly <- tabulate(ids[!is.na(ids)], nbins = nrow(v))

  # polygons too small to own a sub-cell: put them on their centroid's cell
  small <- which(ncell_poly == 0)
  cen_cell <- rep(NA_integer_, nrow(v))
  if (length(small)) {
    cen <- terra::centroids(v[small], inside = TRUE)
    cen_cell[small] <- terra::cellFromXY(template, terra::crds(cen))
  }

  out <- lapply(fields, function(f) {
    cnt <- as.numeric(v[[f]][, 1])
    cnt[is.na(cnt)] <- 0
    per_sub <- ifelse(ncell_poly > 0, cnt / pmax(ncell_poly, 1), 0)
    sub <- terra::setValues(fine, per_sub[ids])
    agg <- terra::aggregate(sub, fact = factor, fun = "sum", na.rm = TRUE)
    agg <- terra::resample(agg, template, method = "near")
    vals <- terra::values(agg, mat = FALSE)
    vals[is.na(vals)] <- 0
    if (length(small)) {
      ok <- !is.na(cen_cell[small])
      add <- tapply(cnt[small][ok], cen_cell[small][ok], sum)
      idx <- as.integer(names(add))
      vals[idx] <- vals[idx] + add
    }
    if (unit == "km2") vals <- vals / (terra::res(template)[1] * terra::res(template)[2] / 1e6)
    vals[vals == 0] <- NA
    terra::setValues(template, vals)
  })
  out <- do.call(c, out)
  names(out) <- fields
  out
}

#' Total and elderly population on a grid
#'
#' Returns the exposure (`pop`) and vulnerability (`pop65`, or `pop75`)
#' layers used by [heri_index()], from one of two sources:
#' * `"istat"`: ISTAT census sections (2021 or 2023) rasterized with
#'   [census_to_grid()];
#' * `"study2001"`: the 2001 census grids of the original study (only for
#'   the 11 study cities; needs [mhr_download_study_data()]).
#'
#' @param city A study city ([mhr_cities()]); alternatively give `aoi` and
#'   `regions`.
#' @param aoi,regions Area of interest and ISTAT region codes, for areas
#'   outside the study cities.
#' @param template Target grid. Default: the study LST grid for a study city,
#'   otherwise `mhr_grid(aoi)`.
#' @param source `"istat"` or `"study2001"`.
#' @param year ISTAT census year (2021 or 2023).
#' @param elderly `"65+"` (default) or `"75+"` (ISTAT only: the 2001 study
#'   grids have only the population aged 65 and over).
#' @param ... Passed to [istat_census_sections()].
#' @return A two-layer [terra::SpatRaster] (`pop` and `pop65` or `pop75`),
#'   inhabitants/km².
#' @export
#' @examples
#' \dontrun{
#' p <- mhr_population("firenze", source = "istat", year = 2023)
#' p75 <- mhr_population("firenze", source = "istat", year = 2023, elderly = "75+")
#' }
mhr_population <- function(city = NULL, aoi = NULL, regions = NULL, template = NULL,
                           source = c("istat", "study2001"), year = 2021,
                           elderly = c("65+", "75+"), ...) {
  source <- match.arg(source)
  elderly <- match.arg(elderly)
  if (!is.null(city)) city <- match.arg(tolower(city), mhr_cities())

  if (source == "study2001") {
    if (is.null(city)) stop("source = 'study2001' is available only for the study cities.", call. = FALSE)
    if (elderly != "65+") {
      stop("The 2001 study grids have only the population aged 65+: ",
           "use source = 'istat' for elderly = '75+'.", call. = FALSE)
    }
    out <- c(mhr_rast("pop", city), mhr_rast("pop65", city))
    names(out) <- c("pop", "pop65")
    if (!is.null(template)) out <- terra::resample(out, template, method = "near")
    return(out)
  }

  if (!is.null(city)) {
    aoi <- aoi %||% mhr_boundaries(city, "areas")
    regions <- regions %||% mhr_city_region(city)
    template <- template %||% mhr_rast("lst_summer", city)
  }
  if (is.null(aoi) || is.null(regions)) {
    stop("Give a study `city`, or both `aoi` and `regions`.", call. = FALSE)
  }
  template <- template %||% mhr_grid(aoi)
  secs <- istat_census_sections(aoi, regions, year = year, elderly = elderly, ...)
  out <- census_to_grid(secs, c("pop", elderly_col(elderly)), template, unit = "km2")
  terra::mask(out, terra::project(as_spatvector(aoi), template))
}

# helpers --------------------------------------------------------------------

elderly_col <- function(elderly) switch(elderly, "65+" = "pop65", "75+" = "pop75")

# vulnerability layer of a population raster: pop75, pop65, or the 2nd layer
elderly_layer <- function(pop) {
  nm <- intersect(c("pop75", "pop65"), names(pop))
  if (length(nm)) pop[[nm[1]]] else pop[[2]]
}

`%||%` <- function(a, b) if (is.null(a)) b else a

as_spatvector <- function(x) {
  if (inherits(x, "SpatVector")) return(x)
  if (inherits(x, c("sf", "sfc"))) return(terra::vect(x))
  stop("Expected an sf/sfc object or a terra::SpatVector.", call. = FALSE)
}

istat_fetch <- function(url, timeout = 3600) {
  dir <- file.path(mhr_data_dir(), "istat")
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  dest <- file.path(dir, basename(url))
  if (!file.exists(dest)) {
    old <- options(timeout = max(timeout, getOption("timeout")))
    on.exit(options(old), add = TRUE)
    message("Downloading ", url)
    ok <- tryCatch(utils::download.file(url, dest, mode = "wb", quiet = TRUE),
                   error = function(e) { unlink(dest); stop(e) })
  }
  dest
}

unzip_find <- function(zip, pattern, region = NULL, exclude = NULL) {
  files <- utils::unzip(zip, list = TRUE)$Name
  hits <- grep(pattern, files, value = TRUE, ignore.case = TRUE)
  if (!is.null(exclude)) hits <- hits[!grepl(exclude, basename(hits), ignore.case = TRUE)]
  if (!is.null(region) && length(hits) > 1) {
    r <- grep(sprintf("(^|[^0-9])R?%02d([^0-9]|$)", region), basename(hits), ignore.case = TRUE)
    if (length(r)) hits <- hits[r]
  }
  if (length(hits) == 0) stop("No file matching '", pattern, "' in ", zip, call. = FALSE)
  exdir <- file.path(dirname(zip), sub("\\.zip$", "", basename(zip)))
  want <- hits[1]
  if (grepl("shp", pattern, fixed = TRUE)) {
    stem <- sub("\\.shp$", "", hits[1], ignore.case = TRUE)
    want <- grep(paste0("^", stem, "\\."), files, value = TRUE)
  }
  todo <- want[!file.exists(file.path(exdir, want))]
  if (length(todo)) utils::unzip(zip, files = todo, exdir = exdir)
  file.path(exdir, hits[1])
}

read_istat_section_data <- function(zip, region) {
  # ISTAT ships one file per region: CSV in some releases, Excel (.xlsx) in
  # others (e.g. 2023: "R09_Toscana_2023_sezioni.xlsx"), plus a record-layout
  # file ("TRACCIATO ...") that is skipped.
  f <- unzip_find(zip, "\\.(csv|txt|xlsx)$", region = region, exclude = "^tracciato")
  if (grepl("\\.xlsx$", f, ignore.case = TRUE)) {
    d <- as.data.frame(readxl::read_excel(f, sheet = 1, col_types = "text",
                                          .name_repair = "minimal"))
  } else {
    first <- readLines(f, n = 1, warn = FALSE, encoding = "latin1")
    sep <- if (lengths(regmatches(first, gregexpr(";", first))) >=
               lengths(regmatches(first, gregexpr(",", first)))) ";" else ","
    d <- utils::read.csv(f, sep = sep, check.names = FALSE, fileEncoding = "latin1",
                         colClasses = "character")
  }
  names(d) <- trimws(names(d))
  if ("COD_REG" %in% names(d)) d <- d[as.integer(d$COD_REG) == region, , drop = FALSE]
  if ("CODREG" %in% names(d)) d <- d[as.integer(d$CODREG) == region, , drop = FALSE]
  idcol <- intersect(c("SEZ21_ID", "SEZ2021_ID", "SEZ_ID", "SEZ2021"), names(d))
  if (length(idcol)) {
    d$.key <- suppressWarnings(as.numeric(d[[idcol[1]]]))
  } else {
    pc <- intersect(c("PRO_COM", "PROCOM", "CODCOM"), names(d))
    sz <- intersect(c("SEZ21", "SEZ", "NSEZ"), names(d))
    if (!length(pc) || !length(sz)) {
      stop("Cannot find the census-section code in ", basename(f),
           ". Columns: ", paste(utils::head(names(d), 30), collapse = ", "), call. = FALSE)
    }
    d$.key <- as.numeric(d[[pc[1]]]) * 1e7 + as.numeric(d[[sz[1]]])
  }
  d
}
