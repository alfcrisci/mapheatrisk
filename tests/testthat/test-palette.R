test_that("palettes have the requested length", {
  for (t in c("heat", "population", "access", "stability")) {
    expect_length(mhr_palette(t, 7), 7)
  }
  expect_error(mhr_palette("nope"))
})

test_that("mhr_set_terra_palette sets and restores terra.pal", {
  withr::local_options(terra.pal = NULL)
  old <- suppressMessages(mhr_set_terra_palette("access"))
  expect_null(old)
  expect_identical(getOption("terra.pal"), mhr_palette("access"))
  suppressMessages(mhr_set_terra_palette(old))
  expect_null(getOption("terra.pal"))
})

test_that("attaching sets the heat palette only if terra.pal is unset", {
  withr::local_options(terra.pal = NULL, mapheatrisk.terra_pal = NULL)
  mapheatrisk:::.onAttach("", "mapheatrisk")
  expect_identical(getOption("terra.pal"), mhr_palette("heat"))
  mapheatrisk:::.onDetach("")
  expect_null(getOption("terra.pal"))

  options(terra.pal = c("red", "blue"))
  mapheatrisk:::.onAttach("", "mapheatrisk")
  expect_identical(getOption("terra.pal"), c("red", "blue"))

  options(terra.pal = NULL, mapheatrisk.terra_pal = FALSE)
  mapheatrisk:::.onAttach("", "mapheatrisk")
  expect_null(getOption("terra.pal"))
})
