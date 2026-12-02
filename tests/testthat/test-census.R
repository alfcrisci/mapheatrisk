sq <- function(x0, y0, w, h = w) {
  sf::st_polygon(list(rbind(c(x0, y0), c(x0 + w, y0), c(x0 + w, y0 + h),
                            c(x0, y0 + h), c(x0, y0))))
}

test_that("census_to_grid preserves totals", {
  p <- sf::st_sf(pop = c(100, 50, 7),
                 geometry = sf::st_sfc(sq(0, 0, 200, 100), sq(0, 100, 200, 100),
                                       sq(120, 120, 3), crs = 3035))
  g <- terra::rast(terra::ext(0, 200, 0, 200), resolution = 100, crs = "EPSG:3035")
  r <- census_to_grid(p, "pop", g, unit = "cell")
  v <- terra::values(r, mat = FALSE)
  # terra cell order: top row first
  expect_equal(v, c(25, 25 + 7, 50, 50))
  expect_equal(sum(v), 157)
  d <- census_to_grid(p, "pop", g, unit = "km2")
  expect_equal(sum(terra::values(d, mat = FALSE)) * 0.01, 157)
})

test_that("mhr_grid aligns to the resolution", {
  aoi <- sf::st_sfc(sq(4500050, 2100020, 1000), crs = 3035)
  g <- mhr_grid(aoi, res = 100)
  e <- unname(as.vector(terra::ext(g)))
  expect_equal(e %% 100, rep(0, 4))
  expect_equal(terra::res(g), c(100, 100))
})

make_istat_fixture <- function(dir) {
  # two sections in comune 048017 (Firenze), UTM 32N as distributed by ISTAT
  s <- sf::st_sf(COD_REG = c(9L, 9L), PRO_COM = c(48017L, 48017L),
                 SEZ21_ID = c("480170000001", "480170000002"), POP21 = c(300, 200),
                 geometry = sf::st_sfc(sq(681000, 4850000, 400), sq(681400, 4850000, 400),
                                       crs = 32632))
  shpdir <- file.path(dir, "R09_21")
  dir.create(shpdir)
  sf::st_write(s, file.path(shpdir, "R09_21_WGS84.shp"), quiet = TRUE)
  old <- setwd(dir); on.exit(setwd(old))
  utils::zip("R09_21.zip", list.files("R09_21", full.names = TRUE), flags = "-q")
  csv <- "R09_indicatori_2021_sezioni.csv"
  writeLines(c("CODREG;REGIONE;PROCOM;SEZ21_ID;P1;P27;P28;P29",
               "09;Toscana;048017;480170000001;300;10;10;20",
               "09;Toscana;048017;480170000002;200;5;5;10"), csv)
  utils::zip("Dati_regionali_2021.zip", csv, flags = "-q")
  c(sections = file.path(dir, "R09_21.zip"), data = file.path(dir, "Dati_regionali_2021.zip"))
}

test_that("istat_census_sections reads ISTAT archives", {
  skip_if(Sys.which("zip") == "", "zip not available")
  dir <- tempfile(); dir.create(dir)
  fx <- make_istat_fixture(dir)
  aoi <- sf::st_transform(sf::st_sfc(sq(681100, 4850100, 600, 200), crs = 32632), 3035)
  secs <- istat_census_sections(aoi, regions = 9, sections_zip = fx[["sections"]],
                                data_zip = fx[["data"]])
  expect_equal(sort(secs$pop), c(200, 300))
  expect_equal(sort(secs$pop65), c(20, 40))

  g <- mhr_grid(aoi, res = 100)
  pop <- mhr_population(aoi = aoi, regions = 9, template = g,
                        sections_zip = fx[["sections"]], data_zip = fx[["data"]])
  expect_equal(names(pop), c("pop", "pop65"))
  expect_gt(terra::global(pop$pop65, "max", na.rm = TRUE)[1, 1], 0)

  lst <- terra::init(g, "x") / 1000
  x <- heri_aoi(lst, aoi, regions = 9, population = pop)
  expect_equal(names(x), c("heri", "heri_class"))
})

test_that("ISTAT section data are read from Excel files (2023 release)", {
  skip_if_not_installed("writexl")
  skip_if(Sys.which("zip") == "", "zip not available")
  dir <- tempfile(); dir.create(file.path(dir, "Dati_regionali_2023"), recursive = TRUE)
  d <- data.frame(CODREG = c(9, 9), REGIONE = "Toscana", PROCOM = "048017",
                  SEZ21_ID = c(480170000001, 480170000002),
                  P1 = c(300, 200), P27 = c(10, 5), P28 = c(10, 5), P29 = c(20, 10))
  writexl::write_xlsx(d, file.path(dir, "Dati_regionali_2023", "R09_Toscana_2023_sezioni.xlsx"))
  writexl::write_xlsx(data.frame(NOME_CAMPO = "P1"),
                      file.path(dir, "Dati_regionali_2023", "TRACCIATO FILE REGIONALI.xlsx"))
  old <- setwd(dir); on.exit(setwd(old))
  utils::zip("Dati_regionali_2023.zip", "Dati_regionali_2023", flags = "-qr")
  x <- read_istat_section_data(file.path(dir, "Dati_regionali_2023.zip"), 9)
  expect_equal(nrow(x), 2)
  expect_equal(x$.key, c(480170000001, 480170000002))
  expect_equal(as.numeric(x$P29), c(20, 10))
})

test_that("elderly = '75+' uses P29 and names the layer pop75", {
  skip_if(Sys.which("zip") == "", "zip not available")
  dir <- tempfile(); dir.create(dir)
  fx <- make_istat_fixture(dir)
  aoi <- sf::st_transform(sf::st_sfc(sq(681100, 4850100, 600, 200), crs = 32632), 3035)
  secs <- istat_census_sections(aoi, regions = 9, elderly = "75+",
                                sections_zip = fx[["sections"]], data_zip = fx[["data"]])
  expect_true("pop75" %in% names(secs))
  expect_equal(sort(secs$pop75), c(10, 20))

  g <- mhr_grid(aoi, res = 100)
  p75 <- mhr_population(aoi = aoi, regions = 9, template = g, elderly = "75+",
                        sections_zip = fx[["sections"]], data_zip = fx[["data"]])
  expect_equal(names(p75), c("pop", "pop75"))
  p65 <- mhr_population(aoi = aoi, regions = 9, template = g,
                        sections_zip = fx[["sections"]], data_zip = fx[["data"]])
  expect_equal(terra::global(p75$pop75, "sum", na.rm = TRUE)[1, 1] * 2,
               terra::global(p65$pop65, "sum", na.rm = TRUE)[1, 1])

  lst <- terra::init(g, "x") / 1000
  y <- heri_aoi(lst, aoi, regions = 9, population = p75)
  expect_equal(names(y), c("heri", "heri_class"))
  expect_error(mhr_population("firenze", source = "study2001", elderly = "75+"), "75")
})

test_that("mhr_elderly_share by section and grid", {
  skip_if(Sys.which("zip") == "", "zip not available")
  dir <- tempfile(); dir.create(dir)
  fx <- make_istat_fixture(dir)
  aoi <- sf::st_transform(sf::st_sfc(sq(681100, 4850100, 600, 200), crs = 32632), 3035)
  s <- mhr_elderly_share(aoi = aoi, regions = 9, level = "section",
                         sections_zip = fx[["sections"]], data_zip = fx[["data"]])
  expect_equal(sort(s$elderly_pct), c(10, 40 / 3))
  expect_equal(attr(s, "elderly"), "65+")
  s75 <- mhr_elderly_share(aoi = aoi, regions = 9, level = "section", elderly = "75+",
                           min_pop = 250, sections_zip = fx[["sections"]], data_zip = fx[["data"]])
  expect_equal(sort(s75$elderly_pct, na.last = TRUE), c(20 / 3, NA))

  g <- mhr_grid(aoi, res = 100)
  r <- mhr_elderly_share(aoi = aoi, regions = 9, template = g, min_pop = 1,
                         sections_zip = fx[["sections"]], data_zip = fx[["data"]])
  v <- terra::values(r, mat = FALSE)
  expect_true(all(v[!is.na(v)] >= 10 - 1e-6 & v[!is.na(v)] <= 40 / 3 + 1e-6))

  pdf(NULL); on.exit(dev.off(), add = TRUE)
  expect_invisible(plot_elderly_share(s, lang = "it"))
  expect_invisible(plot_elderly_share(r))
  expect_error(mhr_elderly_share(aoi = aoi, regions = 9, level = "section", source = "study2001"),
               "istat")
})
