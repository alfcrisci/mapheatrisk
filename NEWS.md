# mapheatrisk 1.1.0

* Dataless package (about 30 KB): the study data moved to two GitHub Release
  assets (`studydata-v1`: `mapheatrisk_studydata_v1.zip`,
  `mapheatrisk_legacydata_v1.zip`), downloaded by
  `mhr_download_study_data()` into `mhr_data_dir()`.
* Census population from ISTAT: `istat_census_sections()` (basi territoriali
  2021 + census-section data 2021/2023), `census_to_grid()` (area-weighted,
  total-preserving rasterization), `mhr_population()`, `mhr_grid()`.
  `heri_city(population = "istat")` uses it for the study cities.
* Coupling with `urbanheatisland` (Suggests): `mhr_get_modis()` downloads
  MODIS LST day and night (QC-filtered), NDVI (MOD13Q1) and land cover
  (MCD12Q1) through NASA AppEEARS and builds summer or monthly composites;
  `heri_aoi()` computes HERI for any Italian area.
* Works around two `urbanheatisland` issues: `get_modis_lst()` returns only
  daytime LST, and `composite_lst()` fails on single-layer inputs.

# mapheatrisk 1.0.0

* First release as an installable R package (DESCRIPTION, NAMESPACE, roxygen
  documentation, testthat tests).
* Ported from `raster`/`rgdal`/`sp`/`maptools` (retired from CRAN in 2023) to
  `terra` and `sf`. Stamen/MapQuest/ggmap helpers removed (services no longer
  available); `plot_heri()` replaces them.
* New functions: `heri_index()`, `heri_classify()`, `heri_city()`,
  `heri_area()`, `lst_ndvi_model()`, `mhr_file()`, `mhr_rast()`,
  `mhr_boundaries()`, `plot_heri()`, `heri_palette()`.
* Data moved to `inst/extdata/`; municipality and study-area polygons
  converted to `inst/extdata/boundaries.gpkg`.
* Bugs fixed compared with the legacy scripts:
  - `lstmodeling()` used the undefined variable `name_city`/`names_city` and
    `.Last.value` to detect GAM failures (now `tryCatch()`);
  - example script pointed to a non-existent `lst_city_layers/` folder;
  - risk value exactly 1 fell in a 6th class (`findInterval()`);
  - class areas taken from `list_area_day[[1]]` for every city and computed
    in squared degrees (WGS84) instead of km²;
  - `Sys.glob("pop*.tif")` also matched the `popover65` layers;
  - output saved as `ras_citta_full.rds)` (stray parenthesis).
* The legacy scripts and intermediate data are kept unchanged in `legacy/`.
