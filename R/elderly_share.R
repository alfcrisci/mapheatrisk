#' Share of elderly residents
#'
#' Percentage of residents aged 65+ (or 75+) on the total resident
#' population, on the 100 m grid or by ISTAT census section. Cells or sections
#' with fewer than `min_pop` residents are set to `NA`, because percentages
#' on a handful of people are not meaningful.
#'
#' @param city A study city ([mhr_cities()]); alternatively `aoi` and
#'   `regions`.
#' @param aoi,regions Area of interest and ISTAT region codes.
#' @param level `"grid"` (100 m cells, via [mhr_population()]) or `"section"`
#'   (ISTAT census-section polygons, via [istat_census_sections()]).
#' @param source `"istat"` or, for `level = "grid"` and the study cities,
#'   `"study2001"`.
#' @param year ISTAT census year (2021 or 2023).
#' @param elderly `"65+"` or `"75+"` (ISTAT only).
#' @param template Grid for `level = "grid"` (default: the study LST grid for
#'   a study city, otherwise `mhr_grid(aoi)`).
#' @param min_pop Minimum number of residents for a cell or section to get a
#'   value.
#' @param ... Passed to [istat_census_sections()] (e.g. `sections_zip`,
#'   `data_zip`).
#' @return For `level = "grid"` a [terra::SpatRaster] with layer
#'   `elderly_pct`; for `level = "section"` an `sf` object with columns
#'   `pop`, `pop65`/`pop75` and `elderly_pct`. The age group is stored in
#'   the attribute `"elderly"`.
#' @seealso [plot_elderly_share()]
#' @export
#' @examples
#' \dontrun{
#' s <- mhr_elderly_share("firenze", year = 2023)
#' plot_elderly_share(s, mhr_boundaries("firenze", "comuni"))
#'
#' sez <- mhr_elderly_share("firenze", level = "section", year = 2023, elderly = "75+")
#' plot_elderly_share(sez)
#' }
mhr_elderly_share <- function(city = NULL, aoi = NULL, regions = NULL,
                              level = c("grid", "section"), source = c("istat", "study2001"),
                              year = 2021, elderly = c("65+", "75+"), template = NULL,
                              min_pop = 20, ...) {
  level <- match.arg(level)
  source <- match.arg(source)
  elderly <- match.arg(elderly)
  ecol <- elderly_col(elderly)
  if (!is.null(city)) {
    city <- match.arg(tolower(city), mhr_cities())
    aoi <- aoi %||% mhr_boundaries(city, "areas")
    regions <- regions %||% mhr_city_region(city)
  }

  if (level == "section") {
    if (source != "istat") stop("level = 'section' needs source = 'istat'.", call. = FALSE)
    if (is.null(aoi) || is.null(regions)) {
      stop("Give a study `city`, or both `aoi` and `regions`.", call. = FALSE)
    }
    s <- istat_census_sections(aoi, regions, year = year, elderly = elderly, ...)
    s$elderly_pct <- ifelse(s$pop >= min_pop, 100 * s[[ecol]] / s$pop, NA_real_)
    attr(s, "elderly") <- elderly
    return(s)
  }

  p <- mhr_population(city = city, aoi = aoi, regions = regions, template = template,
                      source = source, year = year, elderly = elderly, ...)
  cell_km2 <- terra::cellSize(p[[1]], unit = "km")
  if (terra::crs(p) == "") cell_km2 <- terra::init(terra::rast(p[[1]]), prod(terra::res(p)) / 1e6)
  tot <- p[["pop"]] * cell_km2
  eld <- elderly_layer(p) * cell_km2
  out <- terra::ifel(tot >= min_pop, 100 * eld / tot, NA)
  names(out) <- "elderly_pct"
  attr(out, "elderly") <- elderly
  out
}

#' Map of the share of elderly residents
#'
#' Choropleth map of [mhr_elderly_share()] (grid or census sections), in
#' percentage classes.
#'
#' @param x Output of [mhr_elderly_share()]: a raster or `sf` sections.
#' @param boundaries Optional `sf` polygons drawn on top (e.g. municipalities).
#' @param breaks Class limits in percent. Default: suited to the age group
#'   (65+: 0, 15, 20, 25, 30, 35, 40, 100; 75+: 0, 7.5, 10, 12.5, 15, 17.5,
#'   20, 100).
#' @param col Colours, one per class (default: `mhr_palette("population")`).
#' @param main Title.
#' @param lang `"en"` or `"it"`, for the default title.
#' @param ... Passed to [terra::plot()].
#' @return `x`, invisibly.
#' @export
#' @examples
#' g <- terra::rast(terra::ext(0, 1000, 0, 1000), resolution = 100, crs = "EPSG:3035")
#' s <- terra::init(g, function(n) stats::runif(n, 5, 45))
#' names(s) <- "elderly_pct"
#' attr(s, "elderly") <- "65+"
#' plot_elderly_share(s)
plot_elderly_share <- function(x, boundaries = NULL, breaks = NULL, col = NULL,
                               main = NULL, lang = c("en", "it"), ...) {
  lang <- match.arg(lang)
  elderly <- attr(x, "elderly") %||% "65+"
  breaks <- breaks %||% switch(elderly,
    "65+" = c(0, 15, 20, 25, 30, 35, 40, 100),
    "75+" = c(0, 7.5, 10, 12.5, 15, 17.5, 20, 100))
  k <- length(breaks) - 1
  col <- col %||% mhr_palette("population", k)
  labs <- sprintf("%s-%s%%", format(breaks[-length(breaks)], trim = TRUE),
                  format(breaks[-1], trim = TRUE))
  labs[k] <- sprintf("> %s%%", format(breaks[k], trim = TRUE))
  main <- main %||% if (lang == "it") sprintf("Residenti con %s anni (%% sul totale)", elderly) else
    sprintf("Residents aged %s (%% of total)", elderly)

  if (inherits(x, "sf")) {
    v <- terra::vect(x)
    cls <- cut(x$elderly_pct, breaks, include.lowest = TRUE, labels = FALSE)
    terra::plot(v, col = ifelse(is.na(cls), "grey90", col[cls]), border = NA, main = main,
                axes = FALSE, ...)
    graphics::legend("topright", legend = c(labs, if (lang == "it") "n.d." else "n.a."),
                     fill = c(col, "grey90"), bty = "n", cex = 0.8, inset = c(-0.02, 0), xpd = NA)
    ref <- v
  } else {
    r <- as_spatraster(x)[["elderly_pct"]]
    terra::plot(r, type = "interval", breaks = breaks, col = col, main = main, axes = FALSE,
                plg = list(legend = labs), ...)
    ref <- r
  }
  if (!is.null(boundaries)) {
    terra::lines(terra::project(as_spatvector(boundaries), terra::crs(ref)), col = "grey30", lwd = 0.6)
  }
  invisible(x)
}
