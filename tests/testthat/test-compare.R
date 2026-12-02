mk <- function(v, nr = 2) {
  r <- terra::rast(matrix(v, nrow = nr), crs = "EPSG:3035")
  terra::ext(r) <- c(0, 100 * ncol(r), 0, 100 * nrow(r))
  heri_classify(r)
}

test_that("heri_compare computes areas, transitions and summary", {
  # classes: base 1 2 3 4 5 5 ; new 1 3 3 4 4 5 (row-wise, 1 x 6 cells of 1 ha)
  b <- mk(c(0.1, 0.3, 0.5, 0.7, 0.9, 0.95), nr = 1)
  n <- mk(c(0.1, 0.5, 0.5, 0.7, 0.7, 0.95), nr = 1)
  cmp <- heri_compare(b, n)
  expect_s3_class(cmp, "heri_comparison")
  tr <- cmp$transitions
  expect_equal(sum(tr), 0.06)
  expect_equal(tr["low", "moderate"], 0.01)
  expect_equal(tr["very high", "high"], 0.01)
  expect_equal(cmp$summary$area_km2, c(0.04, 0.01, 0.01))
  expect_equal(cmp$areas$diff_km2, c(0, -0.01, 0.01, 0.01, -0.01))
  expect_equal(terra::values(cmp$change, mat = FALSE), c(0, 1, 0, 0, -1, 0))
  expect_output(print(cmp), "Higher class")
})

test_that("heri_compare uses the heri_class layer and masks", {
  b <- mk(c(0.1, 0.3, 0.5, 0.7))
  n <- mk(c(0.3, 0.3, 0.5, 0.9))
  hb <- c(terra::init(terra::rast(b), 0.5), b); names(hb) <- c("heri", "heri_class")
  m <- terra::rast(b); terra::values(m) <- c(1, 1, NA, 0)
  cmp <- heri_compare(hb, n, mask = m)
  expect_equal(sum(cmp$transitions), 0.02)
  poly <- sf::st_sf(geometry = sf::st_sfc(sf::st_polygon(list(
    rbind(c(0, 100), c(200, 100), c(200, 200), c(0, 200), c(0, 100)))), crs = 3035))
  cmp2 <- heri_compare(b, n, mask = poly)
  expect_equal(sum(cmp2$transitions), 0.02)
  expect_error(heri_compare(b, mk(1:6 / 7, nr = 3)), "same grid")
})

test_that("heri_compare per-zone high-risk share", {
  b <- mk(c(0.9, 0.9, 0.1, 0.1), nr = 1)
  n <- mk(c(0.9, 0.1, 0.1, 0.7), nr = 1)
  z <- sf::st_sf(comune = c("A", "B"), geometry = sf::st_sfc(
    sf::st_polygon(list(rbind(c(0, 0), c(200, 0), c(200, 100), c(0, 100), c(0, 0)))),
    sf::st_polygon(list(rbind(c(200, 0), c(400, 0), c(400, 100), c(200, 100), c(200, 0)))),
    crs = 3035))
  cmp <- heri_compare(b, n, zones = z, names = c("prima", "dopo"))
  zt <- cmp$zones
  expect_equal(names(zt), c("zone", "percent_prima", "percent_dopo", "diff_points"))
  expect_equal(zt$diff_points[zt$zone == "A"], -50)
  expect_equal(zt$diff_points[zt$zone == "B"], 50)
})

test_that("plots and files are produced", {
  b <- mk(c(0.1, 0.3, 0.5, 0.7, 0.9, 0.95), nr = 2)
  n <- mk(c(0.1, 0.5, 0.5, 0.7, 0.7, 0.95), nr = 2)
  cmp <- heri_compare(b, n)
  d <- tempfile()
  f <- write_heri_compare(cmp, d, lang = "it")
  expect_true(all(file.exists(f)))
  expect_gt(file.size(f[["matrix_png"]]), 1000)
  pdf(NULL)
  on.exit(dev.off())
  pct <- plot_transitions(cmp)
  expect_equal(unname(rowSums(pct)[rowSums(cmp$transitions) > 0]),
               rep(100, sum(rowSums(cmp$transitions) > 0)))
  expect_invisible(plot_heri_compare(cmp, lang = "it"))
})

test_that("heri_mask keeps study area and inhabited cells", {
  g <- terra::rast(terra::ext(0, 400, 0, 100), resolution = 100, crs = "EPSG:3035")
  pop <- terra::setValues(g, c(0, 5, NA, 10))
  aoi <- sf::st_sf(geometry = sf::st_sfc(sf::st_polygon(list(
    rbind(c(0, 0), c(300, 0), c(300, 100), c(0, 100), c(0, 0)))), crs = 3035))
  m <- heri_mask(g, aoi, pop)
  expect_equal(terra::values(m, mat = FALSE), c(NA, 1, NA, NA))
})
