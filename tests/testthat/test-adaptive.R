r1 <- function(v) terra::rast(matrix(v, nrow = 1))

test_that("heri_index adds adaptive capacity as lack of access", {
  lst <- r1(c(20, 30, 40))
  pop <- r1(c(0, 100, 50))
  p65 <- r1(c(0, 10, 20))
  acc <- c(r1(c(1, 0, 0.5)), r1(c(0, 0, NA)))
  names(acc) <- c("fountains", "trees")
  w <- c(hazard = 0.4, exposure = 0.2, vulnerability = 0.2, fountains = 0.1, trees = 0.1)
  h <- terra::values(heri_index(lst, pop, p65, adaptive = acc, weights = w), mat = FALSE)
  # cell 1: 0 + 0 + 0 + 0.1*(1-1) + 0.1*(1-0)        = 0.1
  # cell 2: 0.2 + 0.2 + 0.1 + 0.1*1 + 0.1*1          = 0.7
  # cell 3: 0.4 + 0.1 + 0.2 + 0.1*0.5 + 0.1*(NA -> 1) = 0.85
  expect_equal(h, c(0.1, 0.7, 0.85))
})

test_that("heri_index without adaptive is unchanged and checks names", {
  lst <- r1(c(20, 30, 40)); pop <- r1(c(0, 100, 50)); p65 <- r1(c(0, 10, 20))
  expect_equal(terra::values(heri_index(lst, pop, p65), mat = FALSE),
               c(0, 0.25 + 0.25 + 0.125, 0.5 + 0.125 + 0.25))
  acc <- r1(c(1, 1, 1)); names(acc) <- "fountains"
  expect_error(heri_index(lst, pop, p65, adaptive = acc), "fountains")
  names(acc) <- "hazard"
  expect_error(heri_index(lst, pop, p65, adaptive = acc,
                          weights = c(hazard = 1, exposure = 0, vulnerability = 0)),
               "unique names")
})

test_that("access_layer scores distance linearly between full and zero", {
  g <- terra::rast(terra::ext(0, 1000, 0, 100), resolution = 100, crs = "EPSG:3035")
  p <- sf::st_sf(geometry = sf::st_sfc(sf::st_point(c(50, 50)), crs = 3035))
  a <- access_layer(p, g, full = 200, zero = 600, name = "fountains", distance = TRUE)
  d <- terra::values(a$fountains_distance, mat = FALSE)
  s <- terra::values(a$fountains, mat = FALSE)
  expect_equal(d, seq(0, 900, 100))
  expect_equal(s, c(1, 1, 1, 0.75, 0.5, 0.25, 0, 0, 0, 0))
  expect_warning(z <- access_layer(p[0, ], g), "No features")
  expect_true(all(terra::values(z, mat = FALSE) == 0))
})

test_that("access_layer handles polygons (distance 0 inside)", {
  g <- terra::rast(terra::ext(0, 1000, 0, 1000), resolution = 100, crs = "EPSG:3035")
  park <- sf::st_sf(geometry = sf::st_sfc(sf::st_polygon(list(
    rbind(c(400, 400), c(600, 400), c(600, 600), c(400, 600), c(400, 400)))), crs = 3035))
  d <- access_layer(park, g, distance = TRUE)$access_distance
  expect_equal(terra::extract(d, cbind(500, 500))[1, 1], 0)
  expect_gt(terra::extract(d, cbind(50, 50))[1, 1], 300)
})

test_that("tree_cover_layer aggregates classes, percent and neighbourhoods", {
  fine <- terra::rast(terra::ext(0, 200, 0, 100), resolution = 10, crs = "EPSG:3035")
  cls <- terra::init(fine, function(n) ifelse(seq_len(n) %% 20 <= 5 & seq_len(n) %% 20 > 0, 10, 50))
  tpl <- terra::rast(terra::ext(0, 200, 0, 100), resolution = 100, crs = "EPSG:3035")
  t1 <- tree_cover_layer(cls, tpl, values = "class")
  expect_equal(terra::values(t1, mat = FALSE), c(0.5, 0))
  pct <- terra::init(fine, 40); pct[1] <- 255
  t2 <- tree_cover_layer(pct, tpl, values = "percent")
  expect_equal(terra::values(t2, mat = FALSE), c(0.4, 0.4))
  big <- terra::rast(terra::ext(0, 1000, 0, 1000), resolution = 10, crs = "EPSG:3035")
  big <- terra::init(big, function(n) ifelse(seq_len(n) %% 2 == 0, 10, 50))
  t3 <- tree_cover_layer(big, terra::rast(terra::ext(0, 1000, 0, 1000), resolution = 100,
                                          crs = "EPSG:3035"), values = "class", radius = 150)
  v3 <- terra::values(t3, mat = FALSE)
  expect_true(all(abs(v3 - 0.5) < 1e-9, na.rm = TRUE))
})

test_that("tree_cover_layer reads WorldCover tiles", {
  dir <- tempfile(); dir.create(dir)
  wc <- terra::rast(terra::ext(11.1, 11.4, 43.7, 43.9), resolution = 0.001, crs = "EPSG:4326")
  wc <- terra::init(wc, function(n) rep(c(10, 50), length.out = n))
  terra::writeRaster(wc, file.path(dir, "WC_N42E009.tif"))
  withr::local_options(mapheatrisk.worldcover_url = file.path(dir, "WC_%s.tif"))
  tpl <- mhr_grid(sf::st_as_sfc(sf::st_bbox(c(xmin = 11.2, ymin = 43.75, xmax = 11.3, ymax = 43.8),
                                            crs = 4326)), res = 1000)
  t <- tree_cover_layer("worldcover", tpl)
  v <- terra::values(t, mat = FALSE)
  expect_true(all(v > 0.3 & v < 0.7, na.rm = TRUE))
})

test_that("mhr_osm_features combines presets and clips to the area", {
  fake <- function(bbox, key, value, timeout) {
    if (value == "pharmacy") return(NULL)
    sf::st_sf(osm_id = c("1", "2"),
              geometry = sf::st_sfc(sf::st_point(c(11.25, 43.77)), sf::st_point(c(13, 45)),
                                    crs = 4326))
  }
  testthat::local_mocked_bindings(osm_fetch = fake)
  aoi <- sf::st_as_sfc(sf::st_bbox(c(xmin = 11.2, ymin = 43.75, xmax = 11.3, ymax = 43.8), crs = 4326))
  expect_warning(f <- mhr_osm_features(aoi, c("drinking_water", "supermarket", "pharmacy")),
                 "pharmacy")
  expect_equal(sort(f$type), c("drinking_water", "supermarket"))
  expect_equal(sf::st_crs(f)$epsg, 3035L)
})

test_that("heri_sensitivity: no variation means fully stable classes", {
  set.seed(2)
  g <- terra::rast(nrows = 10, ncols = 10, xmin = 0, xmax = 1000, ymin = 0, ymax = 1000,
                   crs = "EPSG:3035")
  lst <- terra::init(g, stats::runif); pop <- terra::init(g, stats::runif)
  p65 <- terra::init(g, stats::runif)
  s0 <- heri_sensitivity(lst, pop, p65, n = 5, variation = 0)
  expect_true(all(terra::values(s0$stability, mat = FALSE) == 1))
  expect_true(all(s0$runs$pct_changed == 0))
  ref <- heri_classify(heri_index(lst, pop, p65))
  expect_equal(terra::values(s0$reference, mat = FALSE), terra::values(ref, mat = FALSE))

  acc <- terra::init(g, stats::runif); names(acc) <- "fountains"
  w <- c(hazard = 0.4, exposure = 0.2, vulnerability = 0.2, fountains = 0.2)
  s <- heri_sensitivity(lst, pop, p65, adaptive = acc, weights = w, n = 30,
                        variation = 0.5, seed = 1)
  expect_equal(nrow(s$runs), 30)
  expect_true(all(abs(rowSums(s$runs[names(w)]) - 1) < 1e-12))
  st <- terra::values(s$stability, mat = FALSE)
  expect_true(all(st >= 0 & st <= 1))
})

test_that("heri_city accepts adaptive layers", {
  skip_if_not(mapheatrisk:::has_study_data(), "study data not downloaded")
  lst <- mhr_rast("lst_summer", "padova")
  acc <- terra::init(terra::rast(lst), 0.5); names(acc) <- "fountains"
  w <- c(hazard = 0.45, exposure = 0.225, vulnerability = 0.225, fountains = 0.1)
  x <- heri_city("padova", adaptive = acc, weights = w)
  base <- heri_city("padova", weights = c(hazard = 0.45, exposure = 0.225, vulnerability = 0.225),
                    breaks = c(0, 0.2, 0.4, 0.6, 0.8, 1)) |> suppressWarnings()
  d <- terra::values(x$heri - base$heri, mat = FALSE)
  expect_equal(range(d, na.rm = TRUE), c(0.05, 0.05), tolerance = 1e-6)
})
