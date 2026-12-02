# mapheatrisk 1.5.0

* `mhr_elderly_share()`: percentage of residents aged 65+ (or 75+) on the
  100 m grid or by ISTAT census section; cells/sections with fewer than
  `min_pop` residents are left out.
* `plot_elderly_share()`: map of that share in percentage classes, for
  grids or census sections, with English or Italian title.

# mapheatrisk 1.4.0

* New argument `elderly = c("65+", "75+")` in `istat_census_sections()`,
  `mhr_population()`, `heri_city()` and `heri_aoi()`: the vulnerable
  population can be the residents aged 75 and over (ISTAT `P29`). The layer
  is then named `pop75`. The 2001 study grids have only the 65+.

# mapheatrisk 1.3.2

* `library(mapheatrisk)` sets a yellow-to-red default palette for
  `terra::plot()` (option `terra.pal`), unless one is already set; disable
  with `options(mapheatrisk.terra_pal = FALSE)`. Restored on detach.
* `mhr_palette()`: palettes for heat, population, access and stability maps;
  `mhr_set_terra_palette()` to change the `terra::plot()` default.

# mapheatrisk 1.3.1

* `istat_census_sections()` / `mhr_population()` now read the ISTAT
  census-section data distributed as Excel files (`.xlsx`, one per region,
  as in the 2023 release) as well as CSV files. The record-layout file
  (`TRACCIATO ...`) is skipped. New dependency: `readxl`.

# mapheatrisk 1.3.0

* `heri_compare()`: compares two HERI scenarios on the same grid (areas by
  class, transition matrix in km², area staying / going up / going down,
  raster of class changes, high-risk share by municipality), with a
  `print()` method.
* `plot_transitions()`: transition matrix as a heat map; `plot_heri_compare()`:
  the two maps and the class changes; `write_heri_compare()`: CSV, GeoTIFF
  and PNG in one call. Texts in English or Italian (`lang = "it"`).
* `heri_mask()`: study-area and inhabited-cells mask for comparisons.

# mapheatrisk 1.2.0

* Adaptive capacity in the index: `heri_index()`, `heri_city()` and
  `heri_aoi()` gain `adaptive`, a raster of 0-1 access scores (one named
  layer per factor, each with its own weight) that enter as lack of access.
  Without `adaptive` results are unchanged.
* `mhr_osm_features()`: drinking fountains, supermarkets, pharmacies, trees,
  parks (or any OSM tag) from OpenStreetMap, via the suggested `osmdata`.
* `access_layer()`: 0-1 access score from the distance to the nearest
  feature (points or polygons).
* `tree_cover_layer()`: tree-cover share from ESA WorldCover (read directly
  from the public AWS bucket) or from a user raster, optionally averaged
  over a neighbourhood.
* `heri_sensitivity()`: stability of the risk classes when the weights vary.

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
