test_that("mhr_get_modis composites AppEEARS outputs", {
  skip_if_not_installed("urbanheatisland")
  out <- tempfile(); dir.create(out)
  g <- terra::rast(terra::ext(11.2, 11.3, 43.7, 43.8), nrows = 4, ncols = 4, crs = "EPSG:4326")
  w <- function(val, name) {
    f <- file.path(out, name)
    terra::writeRaster(terra::setValues(g, val), f, overwrite = TRUE)
    f
  }
  files <- c(
    w(15000, "MOD11A2.061_LST_Day_1km_doy2005145_aid0001.tif"),   # 25 May: 26.85 C
    w(15500, "MOD11A2.061_LST_Day_1km_doy2005177_aid0001.tif"),   # 26 Jun: 36.85 C
    w(14000, "MOD11A2.061_LST_Day_1km_doy2005305_aid0001.tif"),   # Nov: excluded
    w(0, "MOD11A2.061_QC_Day_doy2005145_aid0001.tif"),
    w(c(rep(2, 8), rep(0, 8)), "MOD11A2.061_QC_Day_doy2005177_aid0001.tif"),  # half cloudy
    w(0, "MOD11A2.061_QC_Day_doy2005305_aid0001.tif"),
    w(14500, "MOD11A2.061_LST_Night_1km_doy2005145_aid0001.tif"),
    w(0, "MOD11A2.061_QC_Night_doy2005145_aid0001.tif"),
    w(5000, "MOD13Q1.061__250m_16_days_NDVI_doy2005145_aid0001.tif"),
    w(-3000, "MOD13Q1.061__250m_16_days_NDVI_doy2005161_aid0001.tif"),  # fill value
    w(13, "MCD12Q1.061_LC_Type1_doy2005001_aid0001.tif"))

  testthat::local_mocked_bindings(check_geojsonsf = function() TRUE)
  testthat::local_mocked_bindings(
    lst_appeears_login = function(...) list(token = "t"),
    lst_appeears_submit_task = function(...) "task",
    lst_appeears_wait = function(...) "done",
    lst_appeears_download = function(...) files,
    .package = "urbanheatisland")

  aoi <- sf::st_as_sfc(sf::st_bbox(g))
  res <- mhr_get_modis(aoi, years = 2005, months = 5:9, outdir = out)
  expect_setequal(names(res), c("lst_day", "lst_night", "ndvi", "landcover"))
  day <- terra::values(res$lst_day, mat = FALSE)
  expect_equal(day[1], 26.85, tolerance = 1e-6)                 # June masked by QC
  expect_equal(day[16], mean(c(26.85, 36.85)), tolerance = 1e-6)
  expect_equal(unique(terra::values(res$ndvi, mat = FALSE)), 0.5)
  expect_equal(unique(terra::values(res$landcover, mat = FALSE)), 13)

  monthly <- mhr_get_modis(aoi, years = 2005, what = "lst", composite = "monthly", outdir = out)
  expect_equal(names(monthly$lst_day), c("May", "Jun"))

  tpl <- mhr_grid(aoi, res = 1000)
  proj <- mhr_get_modis(aoi, years = 2005, what = "landcover", template = tpl, outdir = out)
  expect_true(terra::compareGeom(proj$landcover, tpl))
})
