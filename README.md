# mapheatrisk <img src="man/figures/logo.png" align="right" height="139" alt="mapheatrisk logo" />

**Mapping heat-related risk for the elderly in Italian cities**

[![License: GPL v3](https://img.shields.io/badge/License-GPL%20v3-blue.svg)](https://www.gnu.org/licenses/gpl-3.0)
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24746625.svg)](https://doi.org/10.5281/zenodo.24746625)
[![Paper](https://img.shields.io/badge/paper-PLoS%20ONE%202015-blue)](https://doi.org/10.1371/journal.pone.0127277)

English | [Italiano](README.it.md)

`mapheatrisk` computes the **Heat-related Elderly Risk Index (HERI)** on a
100 m grid. HERI combines how hot the land surface gets in summer with where
people, and elderly people in particular, live. The package was first
developed for 11 major Italian cities
([Morabito et al., 2015](https://doi.org/10.1371/journal.pone.0127277)).
It now also works for any Italian area and any period, using up-to-date
data:

- **ISTAT census population** (2021 or 2023, by census section), downloaded
  automatically;
- **MODIS satellite data** (land surface temperature by day and night, NDVI,
  land cover), downloaded through the companion package
  [urbanheatisland](https://github.com/alfcrisci/urbanheatisland).

![HERI risk classes in Florence, summers 2001-2013](man/figures/heri_firenze.png)

*HERI risk classes in the Florence study area, summers 2001-2013, by day and
by night. The lines are municipal boundaries.*

---

## Contents

- [Installation](#installation)
- [Data](#data)
- [Quick start](#quick-start)
- [Method](#method)
- [Adaptive capacity: fountains, shops, trees](#adaptive-capacity-fountains-shops-trees)
- [Comparing two scenarios](#comparing-two-scenarios)
- [Function reference](#function-reference)
- [Reproducibility](#reproducibility)
- [Limitations](#limitations)
- [The 2015 study](#the-2015-study)
- [Citation](#citation)
- [Authors, license and data credits](#authors-license-and-data-credits)

---

## Installation

```r
# install.packages("remotes")
remotes::install_github("alfcrisci/mapheatrisk")
```

Optional packages:

```r
# to download new MODIS data
remotes::install_github("alfcrisci/urbanheatisland")
install.packages("geojsonsf")

# to download fountains, supermarkets, pharmacies, trees from OpenStreetMap
install.packages("osmdata")
```

Requirements: R >= 4.1, and the packages `terra`, `sf` and `mgcv`, which are
installed automatically.

## Data

The package contains **no data**. Data are downloaded the first time they
are needed and kept in a local folder:

| Data | Source | How to get it |
|---|---|---|
| Study data 2001-2013: summer LST at 100 m, 2001 census grids (total and >= 65), published HERI classes, monthly LST and NDVI, GlobCover, boundaries | GitHub Release [`studydata-v1`](https://github.com/alfcrisci/mapheatrisk/releases/tag/studydata-v1) (about 50 MB) | `mhr_download_study_data()` |
| Resident population and population aged 65+, by census section, 2021 or 2023 | ISTAT: 2021 territorial bases and census-section data (CC BY 4.0) | `istat_census_sections()`, `mhr_population()`; downloaded automatically |
| MODIS LST (day and night), NDVI, land cover, any period | NASA AppEEARS, through `urbanheatisland` | `mhr_get_modis()` |
| Drinking fountains, supermarkets, pharmacies, trees, parks | OpenStreetMap (Overpass API, ODbL) | `mhr_osm_features()` |
| Tree cover at 10 m | ESA WorldCover 2020/2021 (CC BY 4.0), read directly from AWS | `tree_cover_layer("worldcover", ...)` |

**Where data are stored.** By default, data go to the user cache folder
(`mhr_data_dir()`). You can choose another folder:

```r
mhr_set_data_dir("D:/data/mapheatrisk")    # current session only
# or set it permanently in ~/.Renviron:
# MAPHEATRISK_DATA=D:/data/mapheatrisk
```

If you already have an unzipped copy of the study data, point
`mhr_set_data_dir()` to it and nothing is downloaded.

**NASA Earthdata credentials** (needed only for `mhr_get_modis()`). Create a
free account at <https://urs.earthdata.nasa.gov> and add your credentials to
`~/.Renviron`:

```
EARTHDATA_USER=your_username
EARTHDATA_PASS=your_password
```

## Quick start

### 1. Reproduce the 2015 study

```r
library(mapheatrisk)

mhr_download_study_data()                 # once, about 50 MB

mhr_cities()
#>  [1] "bari"    "bologna" "catania" "firenze" "genova"  "milano"
#>  [7] "napoli"  "padova"  "palermo" "roma"    "torino"

x <- heri_city("firenze", period = "night")
x                                          # 2 layers: heri, heri_class

comuni <- mhr_boundaries("firenze", "comuni")
plot_heri(x$heri_class, comuni, main = "Firenze - night")

heri_area(x$heri_class)                    # km² and % for each risk class
heri_area(x$heri_class, comuni, zone_field = "comune")   # by municipality
```

### 2. Same temperatures, current population (ISTAT census)

```r
x23 <- heri_city("firenze", period = "night", population = "istat", year = 2023)
```

The ISTAT files for the region are downloaded once and then reused.

To use the residents aged **75 and over** as the vulnerable population
(ISTAT data only; the 2001 grids have only the 65+):

```r
x75 <- heri_city("firenze", period = "night", population = "istat", year = 2023,
                 elderly = "75+")
p75 <- mhr_population("firenze", source = "istat", year = 2023, elderly = "75+")
names(p75)    # "pop" "pop75"
```

Map of the **share of elderly residents** (% of the total), by 100 m cell
or by ISTAT census section:

```r
sez <- mhr_elderly_share("firenze", level = "section", year = 2023)   # or level = "grid"
plot_elderly_share(sez, mhr_boundaries("firenze", "comuni"))
plot_elderly_share(mhr_elderly_share("firenze", level = "section", year = 2023,
                                     elderly = "75+"))
```

Sections or cells with fewer than 20 residents are left out (`min_pop`).
The 2001 study grids give an almost constant share within each
municipality, so use the ISTAT data for this map.

### 3. Any Italian area, any period

```r
aoi  <- sf::st_read("my_study_area.gpkg")       # any polygon
grid <- mhr_grid(aoi, res = 100)                 # 100 m grid, EPSG:3035

# MODIS for the summers 2019-2023 (May-September); may take a while
modis <- mhr_get_modis(aoi, years = 2019:2023, months = 5:9, template = grid)

# HERI with ISTAT 2023 population (regions = ISTAT region code, e.g. 9 = Tuscany)
h <- heri_aoi(modis$lst_night, aoi, regions = 9, year = 2023)
plot_heri(h$heri_class)
terra::writeRaster(h, "heri_night.tif")
```

### 4. Use your own data

`heri_index()` accepts any three rasters on the same grid:

```r
h <- heri_index(hazard        = terra::rast("lst.tif"),
                exposure      = terra::rast("population.tif"),
                vulnerability = terra::rast("population_65plus.tif"),
                weights = c(hazard = 0.5, exposure = 0.25, vulnerability = 0.25))
cl <- heri_classify(h)
```

## Method

### The index

HERI follows Crichton's **risk triangle**: risk is the combination of a
*hazard* (heat), an *exposure* (people) and a *vulnerability* (elderly
people). Each component is rescaled to 0-1 within the study area (min-max
normalization), and the three are combined as a weighted sum:

```
HERI = 0.5 × LST_norm + 0.25 × POP_norm + 0.25 × POP65_norm
```

In cells with no population, the exposure and vulnerability terms are set to
0, so the risk there depends on temperature alone. You can change the
weights with the `weights` argument.

### Risk classes

| Class | HERI | Colour |
|---|---|---|
| 1 very low | 0.0-0.2 | dark green |
| 2 low | 0.2-0.4 | light green |
| 3 moderate | 0.4-0.6 | yellow |
| 4 high | 0.6-0.8 | orange |
| 5 very high | 0.8-1.0 | red |

### Population from ISTAT census sections

Census sections are irregular polygons. `census_to_grid()` spreads the
residents of each section over the 100 m cells it covers, in proportion to
the area covered. Sections smaller than about 10 m are assigned to the cell
containing their centroid. Totals are preserved exactly. The population
aged 65+ is computed as `P27 + P28 + P29` (ages 65-69, 70-74, 75 and over);
with `elderly = "75+"` only `P29` is used.

### Land surface temperature from NDVI

`lst_ndvi_model()` fits, for each land-cover class, a Generalized Additive
Model `LST ~ s(NDVI)` (falling back to a linear model if the GAM fails). In
the original study this was how the 1 km MODIS temperature was brought to
finer scales.

## Adaptive capacity: fountains, shops, trees

Being close to places where one can cool down, drink or find shade lowers
the risk of an elderly person. These factors can be added to the index as
**adaptive capacity**: each one is a 0-1 score (1 = good access) and enters
the index as *lack of access*, so that being far from relief raises the
risk:

```
HERI = w_H·H + w_E·E + w_V·V + Σ_k w_k·(1 − A_k)
```

```r
library(mapheatrisk)
lst <- mhr_rast("lst_summer", "firenze", period = "day")   # grid of the result
aoi <- mhr_boundaries("firenze")

# 1. features from OpenStreetMap
relief <- mhr_osm_features(aoi, c("drinking_water", "supermarket", "pharmacy"))
table(relief$type)

# 2. distance -> score: 1 within `full` m, 0 beyond `zero` m
fountains <- access_layer(relief[relief$type == "drinking_water", ], lst,
                          full = 200, zero = 500, name = "fountains")
shops     <- access_layer(relief[relief$type == "supermarket", ], lst,
                          full = 300, zero = 800, name = "shops")

# 3. tree cover (share of the cell, or of a 200 m neighbourhood, with trees)
trees <- tree_cover_layer("worldcover", lst, radius = 200, name = "trees")

# 4. HERI with adaptive capacity: one weight per layer, total = 1
w <- c(hazard = 0.40, exposure = 0.20, vulnerability = 0.20,
       fountains = 0.07, shops = 0.07, trees = 0.06)
x <- heri_city("firenze", "day", adaptive = c(fountains, shops, trees), weights = w)
plot_heri(x$heri_class)

# 5. how robust are the classes to the choice of weights?
s <- heri_sensitivity(lst, mhr_rast("pop", "firenze"), mhr_rast("pop65", "firenze"),
                      adaptive = c(fountains, shops, trees), weights = w,
                      n = 100, variation = 0.2, seed = 1)
summary(s$runs$pct_changed)    # % of cells changing class in each run
terra::plot(s$stability)       # share of runs in which each cell keeps its class
```

The same works for any area with `heri_aoi(..., adaptive = ...)`, and with
your own data: any raster scored 0-1 can be an adaptive layer (e.g. a
municipal tree census, cooling centres, public transport stops).

**Things to keep in mind**

- **Weights are a choice.** Make them explicit and check their effect with
  `heri_sensitivity()`. With only the three original components, varying
  each weight by ±20% changes the class of 8% of the cells in Florence on
  average (median of 100 runs), and about half of the cells never change.
  If health data become available (emergency visits, mortality), the
  weights can be calibrated on them.
- **Trees are partly counted twice**: they already lower the land surface
  temperature. Give tree shade a modest weight.
- **OpenStreetMap is not equally complete everywhere** in Italy. Check the
  number of features found before using them.
- **Distances are straight-line.** Walking distances along streets are
  longer, so access is somewhat overestimated.
- Polygons (e.g. parks) are measured from their edge, at the resolution of
  the grid.

## Comparing two scenarios

`heri_compare()` compares the risk classes of two scenarios on the same
grid: with and without adaptive capacity, day and night, two periods, two
sets of weights. It returns the area of each class in both scenarios, the
**transition matrix** (km² moving from each class to each other class), the
share of area that stays, goes up or goes down, a raster of class changes
and, optionally, the share of high-risk area in each municipality.

```r
lst    <- mhr_rast("lst_summer", "firenze", period = "day")
aoi    <- mhr_boundaries("firenze")
comuni <- mhr_boundaries("firenze", "comuni")

fountains <- access_layer(mhr_osm_features(aoi, "drinking_water"), lst,
                          full = 200, zero = 500, name = "fountains")
base <- heri_city("firenze", "day")
new  <- heri_city("firenze", "day", adaptive = fountains,
                  weights = c(hazard = 0.45, exposure = 0.225,
                              vulnerability = 0.225, fountains = 0.10))

# compare only inhabited cells inside the study area
cmp <- heri_compare(base, new,
                    mask  = heri_mask(lst, aoi, mhr_rast("pop", "firenze")),
                    zones = comuni, names = c("base", "fountains"))
cmp                                   # summary, areas, transitions, municipalities
plot_transitions(cmp)                 # transition matrix as a heat map
plot_heri_compare(cmp, comuni)        # the two maps and the class changes
write_heri_compare(cmp, "results/firenze_fountains", boundaries = comuni)
```

`write_heri_compare()` saves the tables (CSV), a GeoTIFF with the two class
layers and the class change, and the two figures (PNG). Use `lang = "it"`
for Italian labels in the figures.

The mask matters: rasters cover a rectangle larger than the study area, and
outside the area no features were searched, so access there is 0 and the
risk rises artificially.

## Colours

When the package is attached, `terra::plot()` uses a yellow-to-red palette
by default (`mhr_palette("heat")`), better suited to temperature and risk
than terra's viridis. Other palettes and how to change or disable it:

```r
terra::plot(p$pop, col = mhr_palette("population"))   # one plot
mhr_set_terra_palette("access")                         # new default
mhr_set_terra_palette(NULL)                             # back to terra's default
options(mapheatrisk.terra_pal = FALSE)                  # before library(): leave terra alone
```

Palettes: `"heat"`, `"population"`, `"access"`, `"stability"`. Risk classes
always use `heri_palette()`. The option needs a recent version of terra
(about 1.7-78 or later).

## Function reference

| Function | What it does |
|---|---|
| **Data** | |
| `mhr_download_study_data()` | download the 2001-2013 study data |
| `mhr_data_dir()`, `mhr_set_data_dir()` | where data are stored |
| `mhr_cities()` | the 11 study cities |
| `mhr_rast()`, `mhr_file()` | read a study raster (LST, population, NDVI, ...) |
| `mhr_boundaries()` | study areas and municipalities (`sf`) |
| **Population** | |
| `istat_census_sections()` | ISTAT census sections with residents and residents aged 65+ |
| `mhr_elderly_share()`, `plot_elderly_share()` | share of residents aged 65+ or 75+, by cell or census section, and its map |
| `census_to_grid()` | turn polygon counts into a raster, preserving totals |
| `mhr_population()` | `pop` and `pop65` on a grid (ISTAT or 2001 census) |
| `mhr_grid()` | regular 100 m grid for an area |
| **Satellite data** | |
| `mhr_get_modis()` | MODIS LST day/night, NDVI and land cover through `urbanheatisland` |
| `lst_ndvi_model()` | GAM of LST from NDVI by land-cover class |
| **Risk** | |
| `heri_index()` | HERI from hazard, exposure and vulnerability |
| `heri_classify()` | 5 risk classes |
| `heri_city()` | HERI for a study city |
| `heri_aoi()` | HERI for any area (LST + ISTAT) |
| `heri_area()` | area and % of each class, in total or by municipality |
| `heri_sensitivity()` | stability of the classes when the weights vary |
| `heri_compare()`, `heri_mask()` | compare two scenarios: areas, transitions, changes, municipalities |
| `plot_transitions()`, `plot_heri_compare()`, `write_heri_compare()` | transition matrix plot, maps, export |
| **Adaptive capacity** | |
| `mhr_osm_features()` | fountains, supermarkets, pharmacies, trees, parks from OpenStreetMap |
| `access_layer()` | 0-1 access score from the distance to the nearest feature |
| `tree_cover_layer()` | share of tree cover (ESA WorldCover or your own raster) |
| **Maps** | |
| `plot_heri()`, `heri_palette()`, `add_alpha()` | maps and colours |
| `mhr_palette()`, `mhr_set_terra_palette()` | palettes and default palette of `terra::plot()` |

Each function has a help page with examples, e.g. `?heri_city`.

## Reproducibility

- The original 2015 scripts are kept unchanged in [`legacy/`](legacy/). Their
  intermediate data are available with `mhr_download_study_data("legacy")`.
- [`data-raw/validate_against_legacy.R`](data-raw/validate_against_legacy.R)
  checks that `heri_city()` gives the same HERI classes as the original
  scripts for all 11 cities, by day and by night. They match in every cell.
- The GAM model of LST reproduces the original output closely (Bari,
  August: median difference 0.01 °C, maximum 0.24 °C, correlation 0.9999).
  The small differences come from newer versions of `mgcv`.

## Limitations

- The published rasters in `class_risk_layers` were produced with a
  procedure slightly different from the scripts in this repository, so they
  do not match the output of the scripts exactly.
- ISTAT may change the names or codes of its variables. If the expected
  columns are not found, `istat_census_sections()` stops and lists the
  available columns. You can then set `pop_var` and `age65_vars`.
- ESA GlobCover, the land-cover map used in the study, is not available on
  AppEEARS. `mhr_get_modis()` downloads MODIS MCD12Q1 (IGBP classes)
  instead. With `lst_ndvi_model()`, use `exclude_classes = c(15, 17, 255)`.
- AppEEARS requests over large areas or many years can take hours to be
  processed.

## The 2015 study

The study mapped daytime and night-time heat risk for people aged 65 and
over at 100 m resolution. It covered the 11 Italian cities with more than
200,000 inhabitants, over the summers (May-September) of 2001-2013.

- **North:** Milano, Torino, Genova, Bologna, Padova
- **Centre:** Firenze, Roma
- **South and islands:** Napoli, Bari, Palermo, Catania

**Main findings**

- The highest-risk areas are mostly in the city centres of inland cities
  and in the inner districts of coastal cities. These are the places where
  high surface temperatures and many elderly residents occur together.
- The areas with the highest HERI do not always coincide with the hottest
  surfaces.
- Coastal cities have a larger share of high or very high risk areas
  (17.3%) than inland cities (11.4%).
- Night-time risk is closely linked to the urban heat island.

## Citation

If you use this package, please cite both the software and the paper.

**Software**

> Crisci A., Morabito M. (2026). *mapheatrisk: Mapping Heat-Related Risk for
> the Elderly in Italian Cities*. R package. Zenodo.
> <https://doi.org/10.5281/zenodo.24746625>

**Paper**

> Morabito M., Crisci A., Gioli B., Gualtieri G., Toscano P., Di Stefano V.,
> Orlandini S., Gensini G.F. (2015). Urban-hazard risk analysis: mapping of
> heat-related risks in the elderly in major Italian cities. *PLoS ONE*
> 10(5): e0127277. <https://doi.org/10.1371/journal.pone.0127277>

In R: `citation("mapheatrisk")`.

```bibtex
@software{crisci2026mapheatrisk,
  author    = {Crisci, Alfonso and Morabito, Marco},
  title     = {mapheatrisk: Mapping Heat-Related Risk for the Elderly in Italian Cities},
  year      = {2026},
  publisher = {Zenodo},
  doi       = {10.5281/zenodo.24746625},
  url       = {https://github.com/alfcrisci/mapheatrisk}
}

@article{morabito2015heri,
  title   = {Urban-hazard risk analysis: mapping of heat-related risks in the elderly in major Italian cities},
  author  = {Morabito, Marco and Crisci, Alfonso and Gioli, Beniamino and Gualtieri, Giovanni and
             Toscano, Piero and Di Stefano, Valentina and Orlandini, Simone and Gensini, Gian Franco},
  journal = {PLoS ONE},
  volume  = {10},
  number  = {5},
  pages   = {e0127277},
  year    = {2015},
  doi     = {10.1371/journal.pone.0127277}
}
```

## Authors, license and data credits

**Code:** Alfonso Crisci (maintainer, <alfonso.crisci@cnr.it>) and Marco
Morabito.

**Paper authors and affiliations (2015):** Marco Morabito (a, b), Alfonso
Crisci (a), Beniamino Gioli (a), Giovanni Gualtieri (a), Piero Toscano (a),
Valentina Di Stefano (c), Simone Orlandini (b, c, d), Gian Franco Gensini
(b, e).
(a) Institute of Biometeorology, National Research Council (CNR), Florence;
(b) Interdepartmental Centre of Bioclimatology, University of Florence;
(c) Fondazione per il Clima e la Sostenibilità, Florence;
(d) Department of Agrifood Production and Environmental Sciences,
University of Florence;
(e) Clinica Medica e Cardiologia, University of Florence.

**License:** GPL (>= 3).

**Data credits**

- MODIS products (MOD11A2, MOD13Q1, MCD12Q1): NASA EOSDIS Land Processes
  DAAC, accessed through AppEEARS.
- Census data and territorial bases: ISTAT, CC BY 4.0.
- 2001 population grids: 2001 census data, distributed on the JRC/Eurostat
  100 m grid.
- Land cover in the study: ESA GlobCover.
- Drinking fountains, shops, pharmacies, trees: © OpenStreetMap contributors,
  ODbL.
- Tree cover: © ESA WorldCover project / Contains modified Copernicus
  Sentinel data (2021) processed by ESA WorldCover consortium, CC BY 4.0.
