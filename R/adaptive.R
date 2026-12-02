#' OpenStreetMap features that offer relief from heat
#'
#' Downloads from OpenStreetMap (Overpass API, through the suggested package
#' `osmdata`) the features that help people cope with heat: drinking
#' fountains, supermarkets, pharmacies, single trees, parks.
#'
#' Preset types and OSM tags:
#'
#' | `what` | OSM tags |
#' |---|---|
#' | `"drinking_water"` | `amenity=drinking_water` |
#' | `"supermarket"` | `shop=supermarket` |
#' | `"pharmacy"` | `amenity=pharmacy` |
#' | `"tree"` | `natural=tree` |
#' | `"park"` | `leisure=park` |
#'
#' Other features can be requested with `tags`, a named list of
#' `c(key, value)` pairs, e.g.
#' `list(library = c("amenity", "library"), church = c("amenity", "place_of_worship"))`.
#'
#' OSM completeness varies between Italian cities (fountains, for example,
#' are well mapped in Rome and much less elsewhere): check the result before
#' using it in the index.
#'
#' @param aoi Area of interest (`sf`, `sfc` or [terra::SpatVector]).
#' @param what Preset feature types, see Details.
#' @param tags Optional named list of extra `c(key, value)` OSM tags.
#' @param timeout Overpass timeout in seconds.
#' @return An `sf` object in EPSG:3035 with columns `type`, `osm_id` and
#'   point or polygon geometries, clipped to `aoi`.
#' @export
#' @examples
#' \dontrun{
#' fi <- mhr_boundaries("firenze")
#' relief <- mhr_osm_features(fi, c("drinking_water", "supermarket", "pharmacy"))
#' table(relief$type)
#' }
mhr_osm_features <- function(aoi,
                             what = c("drinking_water", "supermarket", "pharmacy"),
                             tags = NULL, timeout = 300) {
  presets <- list(drinking_water = c("amenity", "drinking_water"),
                  supermarket = c("shop", "supermarket"),
                  pharmacy = c("amenity", "pharmacy"),
                  tree = c("natural", "tree"),
                  park = c("leisure", "park"))
  what <- if (length(what)) match.arg(what, names(presets), several.ok = TRUE) else character()
  req <- c(presets[what], tags)
  if (!length(req)) stop("Nothing to download: give `what` or `tags`.", call. = FALSE)

  aoi_sf <- sf::st_as_sf(as_spatvector(aoi))
  aoi_ll <- sf::st_union(sf::st_transform(aoi_sf, 4326))
  bbox <- sf::st_bbox(aoi_ll)

  out <- lapply(names(req), function(type) {
    kv <- req[[type]]
    f <- osm_fetch(bbox, kv[1], kv[2], timeout = timeout)
    if (is.null(f) || nrow(f) == 0) {
      warning("No OSM features found for ", type, " (", kv[1], "=", kv[2], ").", call. = FALSE)
      return(NULL)
    }
    f <- f[lengths(sf::st_intersects(f, aoi_ll)) > 0, ]
    if (nrow(f) == 0) return(NULL)
    sf::st_sf(type = type, osm_id = as.character(f$osm_id), geometry = sf::st_geometry(f))
  })
  out <- do.call(rbind, out[!vapply(out, is.null, logical(1))])
  if (is.null(out)) {
    return(sf::st_sf(type = character(), osm_id = character(),
                     geometry = sf::st_sfc(crs = 3035)))
  }
  sf::st_transform(out, 3035)
}

# One Overpass query: features with key=value, as sf (points and polygons).
# Kept separate so that it can be mocked in tests.
osm_fetch <- function(bbox, key, value, timeout = 300) {
  if (!requireNamespace("osmdata", quietly = TRUE)) {
    stop("Package 'osmdata' is needed to download OpenStreetMap data:\n",
         "  install.packages('osmdata')", call. = FALSE)
  }
  q <- osmdata::opq(bbox = as.numeric(bbox), timeout = timeout)
  q <- osmdata::add_osm_feature(q, key = key, value = value)
  r <- osmdata::osmdata_sf(q)
  keep <- function(x) {
    if (is.null(x) || nrow(x) == 0 || !key %in% names(x)) return(NULL)
    x <- x[!is.na(x[[key]]) & x[[key]] == value, ]
    if (nrow(x) == 0) return(NULL)
    sf::st_sf(osm_id = x$osm_id, geometry = sf::st_geometry(x))
  }
  parts <- list(keep(r$osm_points), keep(r$osm_polygons), keep(r$osm_multipolygons))
  parts <- parts[!vapply(parts, is.null, logical(1))]
  if (!length(parts)) return(NULL)
  parts <- lapply(parts, sf::st_transform, 4326)
  do.call(rbind, parts)
}

#' Accessibility score from distance to features
#'
#' For each cell of `template`, computes the straight-line distance to the
#' nearest feature and turns it into a score between 1 (feature within
#' `full` metres) and 0 (nearest feature farther than `zero` metres), with a
#' linear decrease in between. The defaults (200 m and 800 m) reflect short
#' walks for an elderly person; adapt them to the feature and to the city.
#'
#' Distances are straight-line (Euclidean): walking distances along the
#' street network are longer, so the score is optimistic where the network
#' is sparse.
#'
#' @param features `sf` points or polygons (e.g. from [mhr_osm_features()]).
#'   For polygons, the distance is to the polygon edge (0 inside).
#' @param template Target grid ([terra::SpatRaster]), e.g. an LST raster or
#'   [mhr_grid()].
#' @param full Distance (m) up to which access is full (score 1).
#' @param zero Distance (m) from which there is no access (score 0).
#' @param name Name of the output layer, used as weight name in
#'   [heri_index()].
#' @param distance If `TRUE`, the distance in metres is returned as a second
#'   layer `<name>_distance`.
#' @return A [terra::SpatRaster] with the score (and optionally the
#'   distance).
#' @export
#' @examples
#' g <- terra::rast(terra::ext(0, 2000, 0, 1000), resolution = 100, crs = "EPSG:3035")
#' fountains <- sf::st_sf(geometry = sf::st_sfc(sf::st_point(c(250, 550)),
#'                                              sf::st_point(c(1650, 450)), crs = 3035))
#' a <- access_layer(fountains, g, name = "fountains")
#' terra::plot(a)
access_layer <- function(features, template, full = 200, zero = 800,
                         name = "access", distance = FALSE) {
  template <- as_spatraster(template)[[1]]
  if (!(zero > full && full >= 0)) stop("Need 0 <= full < zero.", call. = FALSE)
  base <- terra::rast(template)
  n <- if (inherits(features, "sf") || inherits(features, "sfc")) length(sf::st_geometry(features)) else nrow(features)
  if (n == 0) {
    warning("No features: access score is 0 everywhere.", call. = FALSE)
    d <- terra::init(base, Inf)
  } else {
    d <- feature_distance(features, base)
  }
  score <- terra::clamp((zero - d) / (zero - full), lower = 0, upper = 1)
  names(score) <- name
  if (distance) {
    names(d) <- paste0(name, "_distance")
    score <- c(score, d)
  }
  score
}

# Distance (m) from each cell to the nearest feature: exact for points,
# via rasterization (cells touched by the feature are at distance 0) for
# lines and polygons.
feature_distance <- function(features, base) {
  f <- if (inherits(features, c("sf", "sfc"))) sf::st_as_sf(features) else sf::st_as_sf(features)
  f <- sf::st_transform(f, terra::crs(base))
  gt <- as.character(sf::st_geometry_type(f))
  is_pt <- gt %in% c("POINT", "MULTIPOINT")
  out <- NULL
  if (any(is_pt)) {
    pts <- sf::st_cast(sf::st_geometry(f[is_pt, ]), "POINT")
    out <- terra::distance(base, terra::vect(pts))
  }
  if (any(!is_pt)) {
    r <- terra::rasterize(terra::vect(sf::st_geometry(f[!is_pt, ])), base, touches = TRUE)
    if (all(is.na(terra::values(r, mat = FALSE)))) {
      pts <- sf::st_point_on_surface(sf::st_geometry(f[!is_pt, ]))
      dp <- terra::distance(base, terra::vect(pts))
    } else {
      dp <- terra::distance(r)
    }
    out <- if (is.null(out)) dp else min(out, dp)
  }
  out
}

#' Tree-cover score
#'
#' Share of each grid cell (or of a neighbourhood around it) covered by
#' trees, as a 0-1 adaptive-capacity score for [heri_index()] (shade on the
#' walk). Sources:
#' * `x = "worldcover"`: ESA WorldCover 10 m (class 10, tree cover),
#'   read directly from the public cloud-optimised GeoTIFFs on AWS
#'   (2021 v200 by default; 2020 v100 with `year = 2020`);
#' * a raster of tree-cover density in percent (e.g. Copernicus
#'   High Resolution Layer Tree Cover Density, 0-100, 255 = no data), with
#'   `values = "percent"`;
#' * a land-cover raster where trees are class `tree_class`, with
#'   `values = "class"`.
#'
#' Trees also lower the land surface temperature, so they are already
#' partly accounted for in the hazard: give this layer a modest weight.
#'
#' @param x `"worldcover"`, a [terra::SpatRaster] or a file path.
#' @param template Target grid ([terra::SpatRaster]).
#' @param values How to read `x` when it is a raster: `"class"`,
#'   `"percent"` or `"fraction"`.
#' @param tree_class Tree class code when `values = "class"` (10 for
#'   WorldCover).
#' @param radius Optional radius (m) of a circular neighbourhood: the score
#'   is then the mean tree cover within `radius` of each cell.
#' @param year WorldCover year, 2021 (default) or 2020.
#' @param name Name of the output layer.
#' @return A single-layer [terra::SpatRaster] with values 0-1.
#' @export
#' @examples
#' \dontrun{
#' lst <- mhr_rast("lst_summer", "firenze")
#' trees <- tree_cover_layer("worldcover", lst, radius = 200)
#' }
tree_cover_layer <- function(x = "worldcover", template,
                             values = c("class", "percent", "fraction"),
                             tree_class = 10, radius = 0, year = 2021,
                             name = "trees") {
  template <- as_spatraster(template)[[1]]
  values <- match.arg(values)
  if (identical(x, "worldcover")) {
    x <- worldcover_read(template, year = year)
    values <- "class"
    tree_class <- 10
  }
  x <- as_spatraster(x)[[1]]
  frac <- switch(values,
    class = x == tree_class,
    percent = terra::classify(x, rbind(c(100.5, Inf, NA))) / 100,
    fraction = x)
  frac <- to_grid_average(frac * 1, template)
  if (radius > 0) {
    w <- terra::focalMat(frac, radius, type = "circle")
    w[w == 0] <- NA
    w[!is.na(w)] <- 1
    frac <- terra::focal(frac, w = w, fun = "mean", na.rm = TRUE)
  }
  frac <- terra::clamp(frac, 0, 1)
  names(frac) <- name
  frac
}

# ESA WorldCover tiles (3x3 degrees, named after their lower-left corner)
worldcover_tiles <- function(e) {
  lat <- seq(floor(e$ymin / 3) * 3, floor(e$ymax / 3) * 3, by = 3)
  lon <- seq(floor(e$xmin / 3) * 3, floor(e$xmax / 3) * 3, by = 3)
  g <- expand.grid(lat = lat, lon = lon)
  sprintf("%s%02d%s%03d", ifelse(g$lat >= 0, "N", "S"), abs(g$lat),
          ifelse(g$lon >= 0, "E", "W"), abs(g$lon))
}

worldcover_url <- function(tile, year = 2021) {
  pattern <- getOption("mapheatrisk.worldcover_url", switch(as.character(year),
    "2021" = "/vsicurl/https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_%s_Map.tif",
    "2020" = "/vsicurl/https://esa-worldcover.s3.eu-central-1.amazonaws.com/v100/2020/map/ESA_WorldCover_10m_2020_v100_%s_Map.tif",
    stop("WorldCover is available for 2020 and 2021.", call. = FALSE)))
  sprintf(pattern, tile)
}

worldcover_read <- function(template, year = 2021) {
  e <- terra::ext(terra::project(terra::as.polygons(terra::ext(template), crs = terra::crs(template)),
                                 "EPSG:4326"))
  e <- terra::extend(e, 0.01)
  parts <- lapply(worldcover_tiles(e), function(tile) {
    r <- tryCatch(terra::rast(worldcover_url(tile, year)), error = function(err) NULL)
    if (is.null(r)) return(NULL)
    terra::crop(r, e)
  })
  parts <- parts[!vapply(parts, is.null, logical(1))]
  if (!length(parts)) stop("Could not read ESA WorldCover for this area.", call. = FALSE)
  if (length(parts) == 1) parts[[1]] else do.call(terra::merge, parts)
}

# Average a fine raster onto a coarser template. Uses exact aggregation when
# the grids share CRS and the resolutions are integer multiples, otherwise
# terra::project(method = "average").
to_grid_average <- function(x, template) {
  if (terra::same.crs(x, template)) {
    f <- terra::res(template) / terra::res(x)
    if (all(abs(f - round(f)) < 1e-6) && all(f >= 1)) {
      a <- terra::aggregate(x, fact = round(f), fun = "mean", na.rm = TRUE)
      return(terra::resample(a, template, method = "near"))
    }
  }
  terra::project(x, template, method = "average")
}
