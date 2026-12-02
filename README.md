mapheatrisk
===========

R package with the routines and data used to map the Heat-related Elderly Risk
Index (HERI) in 11 major Italian cities (Morabito et al., 2015,
[doi:10.1371/journal.pone.0127277](https://doi.org/10.1371/journal.pone.0127277)).

## Installation

```r
# install.packages("remotes")
remotes::install_github("alfcrisci/mapheatrisk")

# optional, to download MODIS data (NASA AppEEARS)
remotes::install_github("alfcrisci/urbanheatisland")
install.packages("geojsonsf")
```

The package ships **no data**. Data are downloaded on demand into
`mhr_data_dir()` (user cache; change it with `mhr_set_data_dir()` or the
`MAPHEATRISK_DATA` environment variable):

| Data | Source | Function |
|---|---|---|
| Study data 2001-2013 (summer LST 100 m, 2001 census grids, HERI classes, monthly LST/NDVI, GlobCover, boundaries) | GitHub Release `studydata-v1` | `mhr_download_study_data()` |
| Census population (total, >= 65) by census section, 2021 or 2023 | ISTAT, basi territoriali 2021 + dati per sezione (CC BY 4.0) | `istat_census_sections()`, `mhr_population()` |
| MODIS LST day/night, NDVI, land cover for any period | NASA AppEEARS via [urbanheatisland](https://github.com/alfcrisci/urbanheatisland) | `mhr_get_modis()` |

## Usage

```r
library(mapheatrisk)

# 1. Reproduce the paper (2001 census, LST 2001-2013)
mhr_download_study_data()
x <- heri_city("bologna", period = "night")
plot_heri(x$heri_class, mhr_boundaries("bologna", "comuni"))
heri_area(x$heri_class, mhr_boundaries("bologna", "comuni"), zone_field = "comune")

# 2. Same LST, population from the ISTAT permanent census 2023
x23 <- heri_city("bologna", period = "night", population = "istat", year = 2023)

# 3. Any Italian area, new period: MODIS via urbanheatisland + ISTAT census
#    (needs NASA Earthdata credentials in EARTHDATA_USER / EARTHDATA_PASS)
aoi   <- mhr_boundaries("firenze")          # or any sf polygon
grid  <- mhr_grid(aoi, res = 100)
modis <- mhr_get_modis(aoi, years = 2019:2023, months = 5:9, template = grid)
h     <- heri_aoi(modis$lst_night, aoi, regions = 9, year = 2023)
plot_heri(h$heri_class)

# GAM LST ~ s(NDVI) by land-cover class (MCD12Q1 IGBP classes)
fit <- lst_ndvi_model(modis$ndvi, modis$lst_day, modis$landcover,
                      exclude_classes = c(15, 17, 255))
```

| Function | Purpose |
|---|---|
| `mhr_download_study_data()`, `mhr_data_dir()`, `mhr_set_data_dir()` | study data download and location |
| `mhr_cities()`, `mhr_file()`, `mhr_rast()`, `mhr_boundaries()` | access the study data |
| `istat_census_sections()`, `census_to_grid()`, `mhr_population()`, `mhr_grid()` | ISTAT census population on a 100 m grid |
| `mhr_get_modis()` | MODIS LST (day/night), NDVI, land cover via urbanheatisland |
| `heri_index()`, `heri_classify()`, `heri_city()`, `heri_aoi()` | compute and classify HERI |
| `heri_area()` | area (km²) and % of each class, total or per municipality |
| `lst_ndvi_model()` | GAM model of LST from NDVI by land-cover class |
| `plot_heri()`, `heri_palette()`, `add_alpha()` | maps and colours |

The original 2015 scripts are kept, unchanged, in `legacy/`; their
intermediate data are in the `mapheatrisk_legacydata_v1.zip` release asset
(`mhr_download_study_data("legacy")`). `data-raw/validate_against_legacy.R`
checks that `heri_city()` reproduces the legacy results for all cities.

ISTAT population is rasterized by distributing each census section over the
100 m cells it covers, proportionally to area (totals are preserved). The
census-section variables used are `P1` (residents) and `P27`+`P28`+`P29`
(aged 65-69, 70-74, 75+); they can be changed with `pop_var` and `age65_vars`.

## Descrizione dello studio

Il lavoro mappa a scala fine (100 metri) il rischio da caldo diurno e notturno per gli anziani (età ≥65 anni) in 11 grandi città italiane durante le estati (maggio–settembre) del periodo 2001–2013 tramite l'indice HERI (Heat-related Elderly Risk Index).

Metodologia principale

• Dati climatici e territoriali: Serie storiche di Land Surface Temperature (LST) e NDVI da sensori satellitari MODIS, ridotte alla risoluzione di 100 m tramite modelli statistici—con i Generalized Additive Models (GAM) più accurati rispetto ai modelli di regressione lineare (LRM).
• Popolazione anziana: Densità abitativa della popolazione anziana (≥65 anni) su griglia a 100 m (censimento 2001 / Eurostat).
• Modello di rischio: Integrazione di pericolo (LST), esposizione e vulnerabilità secondo il Risk Triangle di Crichton, classificata su 5 livelli (da rischio molto basso a molto alto).

Città analizzate (oltre 200.000 abitanti)

• Nord: Milano, Padova, Torino, Bologna, Genova.
• Centro: Firenze, Roma.
• Sud: Bari, Napoli, Palermo, Catania.

Risultati chiave

• Localizzazione del rischio: Le aree a rischio molto alto tendono a concentrarsi nei centri urbani delle città interne e nelle zone interne di quelle costiere, dove coincidono elevate temperature superficiali e alta densità di anziani.
• Temperature massime vs. rischio massimo: Le zone con l'indice HERI più elevato non coincidono sempre con i punti di temperatura superficiale più alta in assoluto.
• Città costiere vs. interne: Le città costiere presentano una quota maggiore di superficie con livelli di rischio alto o molto alto (17,3%) rispetto alle città interne (11,4%).
• Ciclo giorno-notte: Il rischio notturno è fortemente legato all'isola di calore urbana e le temperature notturne più elevate si correlano strettamente ai picchi di rischio.



## Code Authors

Alfonso Crisci ( Code Mantainer)

Marco Morabito


## Paper

Urban-hazard risk analysis: mapping of heat-related risks in the elderly in major Italian cities

Marco Morabito (a,b), Alfonso Crisci (a), Beniamino Gioli(a), Giovanni Gualtieri(a), Piero Toscano(a), Valentina Di Stefano(c),
Simone Orlandini (b,c,d), Gian Franco Gensinib (b,e)

(a) Institute of Biometeorology, National Research Council - Via Giovanni Caproni 8, 50145 Florence, Italy.

(b) Interdepartmental Centre of Bioclimatology, University of Florence - Piazzale delle Cascine 18, 50144 Florence, Italy.

(c) Fondazione per il Clima e la Sostenibilità, via Giovanni Caproni  8, 50145 Florence,  Italy.

(d) Department of Agrifood Production and Environmental Sciences, University of Florence - Piazzale delle Cascine 18, 50144 Florence, Italy.

(e) Clinica Medica e Cardiologia, University of Florence - Viale Morgagni 85, 50134 Florence, Italy.


Corresponding author: 
Dr. Marco Morabito, PhD
Institute of Biometeorology, National Research Council; Interdepartmental Centre of Bioclimatology, University of Florence.
Piazzale delle Cascine 18, 50144, Florence – Italy.
e-mail: marco.morabito@unifi.it; Tel: +39 055 5226041; Mobile: +39 348 0937319 






## License

GPL (>= 3). ISTAT census data are distributed by ISTAT under CC BY 4.0.
