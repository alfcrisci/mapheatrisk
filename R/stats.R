#' Area of each HERI class
#'
#' Computes the surface (km^2) and percentage of each risk class, for the
#' whole raster or for each zone (e.g. municipality).
#'
#' @param x A categorical raster, e.g. the `heri_class` layer returned by
#'   [heri_city()] or [heri_classify()].
#' @param zones Optional `sf` polygons (or [terra::SpatVector]) defining
#'   zones; areas are then computed per zone.
#' @param zone_field Name of the attribute of `zones` used as zone label.
#' @return A `data.frame` with columns `zone` (if `zones` is given),
#'   `class`, `area_km2`, `percent`.
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' x <- heri_city("firenze", "day")
#' heri_area(x$heri_class)
#' head(heri_area(x$heri_class, mhr_boundaries("firenze", "comuni"), "comune"))
heri_area <- function(x, zones = NULL, zone_field = "comune") {
  x <- as_spatraster(x)[[1]]
  cs <- terra::cellSize(x, unit = "km")
  vals <- terra::values(x, mat = FALSE)
  area <- terra::values(cs, mat = FALSE)

  cls <- vals
  lv <- terra::levels(x)[[1]]
  if (is.data.frame(lv) && nrow(lv) > 0) {
    cls <- factor(vals, levels = lv[[1]], labels = lv[[2]])
  }

  if (is.null(zones)) {
    keep <- !is.na(cls)
    out <- stats::aggregate(list(area_km2 = area[keep]),
                            by = list(class = cls[keep]), FUN = sum)
    out$percent <- 100 * out$area_km2 / sum(out$area_km2)
    return(out)
  }

  if (inherits(zones, "sf")) zones <- terra::vect(zones)
  zones <- terra::project(zones, x)
  zones$.zone_id <- seq_len(nrow(zones))
  zr <- terra::rasterize(zones, x, field = ".zone_id")
  zid <- terra::values(zr, mat = FALSE)
  labels <- as.character(zones[[zone_field]][, 1])

  keep <- !is.na(cls) & !is.na(zid)
  out <- stats::aggregate(list(area_km2 = area[keep]),
                          by = list(zone = labels[zid[keep]], class = cls[keep]),
                          FUN = sum)
  tot <- stats::ave(out$area_km2, out$zone, FUN = sum)
  out$percent <- 100 * out$area_km2 / tot
  out[order(out$zone, out$class), , drop = FALSE]
}
