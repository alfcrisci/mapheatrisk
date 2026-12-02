# Converts the legacy `sp` objects / shapefiles into a single GeoPackage
# shipped in studydata/boundaries.gpkg (layers "areas" and "comuni").
# Run from the package root: Rscript data-raw/convert_boundaries.R
# Needs the legacy packages `sp` and `hash` only for reading the old RDS files.

library(sf)

cities <- readRDS("studydata/legacy_data/gis_city_resources/city.rds")

# Study areas (FUA polygons), one per city ---------------------------------
areas <- do.call(rbind, lapply(cities, function(cty) {
  f <- file.path("studydata/legacy_data/shape_file_areas", sprintf("poligono_%s_3035.shp", cty))
  s <- st_read(f, quiet = TRUE)
  s <- st_sf(city = cty, fua = s$FUA, n_comuni = s$COUNT, geometry = st_geometry(s))
  st_set_crs(s, 3035)
}))

# Municipalities (ADM2) inside each study area ------------------------------
shn2comune <- readRDS("studydata/legacy_data/final_data/shn2comune.rds")
list_comuni <- readRDS("studydata/legacy_data/gis_city_resources/list_comuni.rds")

comuni <- do.call(rbind, lapply(seq_along(list_comuni), function(i) {
  s <- st_as_sf(list_comuni[[i]])
  st_crs(s) <- 3035
  shn <- as.character(s$SHN)
  st_sf(city = cities[i],
        shn = shn,
        comune = vapply(shn, function(k) shn2comune[[k]], character(1), USE.NAMES = FALSE),
        geometry = st_geometry(s))
}))

out <- "studydata/boundaries.gpkg"
if (file.exists(out)) file.remove(out)
st_write(areas, out, layer = "areas", quiet = TRUE)
st_write(comuni, out, layer = "comuni", quiet = TRUE, append = TRUE)
