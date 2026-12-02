r <- function(v) terra::rast(matrix(v, nrow = 1))

test_that("normalize_minmax rescales to [0, 1] and keeps NA", {
  x <- terra::values(normalize_minmax(r(c(10, 20, 30, NA))), mat = FALSE)
  expect_equal(x, c(0, 0.5, 1, NA))
})

test_that("normalize_minmax handles a constant raster", {
  x <- terra::values(normalize_minmax(r(c(5, 5, 5, 5))), mat = FALSE)
  expect_equal(x, rep(0, 4))
})

test_that("heri_index follows the weighted risk triangle", {
  lst <- r(c(20, 30, 40, NA))
  pop <- r(c(0, 100, NA, 50))
  p65 <- r(c(0, 10, 5, 20))
  h <- terra::values(heri_index(lst, pop, p65), mat = FALSE)
  # cell 1: H=0, E=0, V=0                 -> 0
  # cell 2: H=0.5, E=1, V=(10-0)/20=0.5   -> 0.25 + 0.25 + 0.125
  # cell 3: H=1, E=NA -> people = 0       -> 0.5
  # cell 4: H=NA                          -> NA
  expect_equal(h, c(0, 0.625, 0.5, NA))
})

test_that("heri_index checks grids and weights", {
  expect_error(heri_index(r(1:4), r(1:6), r(1:4)), "same grid")
  expect_error(heri_index(r(1:4), r(1:4), r(1:4), weights = c(a = 1)), "named")
  expect_warning(heri_index(r(1:4), r(1:4), r(1:4),
                            weights = c(hazard = 1, exposure = 1, vulnerability = 1)),
                 "sum to 1")
})

test_that("heri_classify puts limits in the right class", {
  x <- r(c(0, 0.19, 0.2, 0.6, 0.99, 1))
  cl <- terra::values(heri_classify(x), mat = FALSE)
  expect_equal(cl, c(1, 1, 2, 4, 5, 5))
  expect_equal(terra::levels(heri_classify(x))[[1]]$heri_class[5], "very high")
})

test_that("study data are found", {
  skip_if_not(mapheatrisk:::has_study_data(), "study data not downloaded")
  expect_length(mhr_cities(), 11)
  expect_true(file.exists(mhr_file("lst_summer", "roma", period = "night")))
  expect_error(mhr_file("pop", "venezia"))
  b <- mhr_boundaries("firenze", "comuni")
  expect_s3_class(b, "sf")
  expect_true(all(b$city == "firenze"))
})

test_that("heri_city returns values in [0, 1] and 5 classes", {
  skip_if_not(mapheatrisk:::has_study_data(), "study data not downloaded")
  x <- heri_city("padova", "day")
  expect_equal(names(x), c("heri", "heri_class"))
  rng <- terra::global(x$heri, range, na.rm = TRUE)
  expect_gte(rng[1, 1], 0)
  expect_lte(rng[1, 2], 1)
  a <- heri_area(x$heri_class)
  expect_equal(sum(a$percent), 100)
})

test_that("lst_ndvi_model fits one model per class", {
  set.seed(1)
  n <- 40
  ndvi <- terra::rast(matrix(stats::runif(n * n, 0, 0.8), n))
  cover <- terra::rast(matrix(rep(c(11, 50), each = n * n / 2), n))
  lst <- 40 - 10 * ndvi + (cover == 50) * 3 +
    terra::rast(matrix(stats::rnorm(n * n, 0, 0.3), n))
  res <- lst_ndvi_model(ndvi, lst, cover, min_pixels = 100)
  expect_equal(names(res), c("lst_fit", "lst_residual"))
  expect_setequal(names(attr(res, "models")), c("11", "50"))
  err <- terra::values(res$lst_fit - lst, mat = FALSE)
  expect_lt(stats::sd(err), 0.5)
})

test_that("missing study data give a helpful error", {
  withr_dir <- tempfile()
  old <- mhr_set_data_dir(withr_dir)
  on.exit(options(mapheatrisk.data_dir = old))
  expect_error(mhr_file("pop", "roma"), "mhr_download_study_data")
})
