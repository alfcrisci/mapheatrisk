# mapheatrisk <img src="man/figures/logo.png" align="right" height="139" alt="mapheatrisk logo" />

**Mappe del rischio da caldo per gli anziani nelle città italiane**

[![License: GPL v3](https://img.shields.io/badge/License-GPL%20v3-blue.svg)](https://www.gnu.org/licenses/gpl-3.0)
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24746625.svg)](https://doi.org/10.5281/zenodo.24746625)
[![Paper](https://img.shields.io/badge/paper-PLoS%20ONE%202015-blue)](https://doi.org/10.1371/journal.pone.0127277)

[English](README.md) | Italiano

`mapheatrisk` calcola l'**indice HERI** (Heat-related Elderly Risk Index) su
una griglia a 100 m. L'indice mette insieme quanto si scalda la superficie
in estate e dove abitano le persone, in particolare gli anziani. Il
pacchetto è nato per 11 grandi città italiane
([Morabito et al., 2015](https://doi.org/10.1371/journal.pone.0127277)).
Oggi funziona anche per qualsiasi area italiana e qualsiasi periodo, con
dati aggiornati:

- **popolazione dei censimenti ISTAT** (2021 o 2023, per sezione di
  censimento), scaricata automaticamente;
- **dati satellitari MODIS** (temperatura superficiale di giorno e di notte,
  NDVI, copertura del suolo), scaricati tramite il pacchetto
  [urbanheatisland](https://github.com/alfcrisci/urbanheatisland).

![Classi di rischio HERI a Firenze, estati 2001-2013](man/figures/heri_firenze.png)

*Classi di rischio HERI nell'area di studio di Firenze, estati 2001-2013, di
giorno e di notte. Le linee sono i confini comunali.*

---

## Indice

- [Installazione](#installazione)
- [Dati](#dati)
- [Primi passi](#primi-passi)
- [Metodo](#metodo)
- [Capacità di adattamento: fontanelle, negozi, alberi](#capacità-di-adattamento-fontanelle-negozi-alberi)
- [Confronto fra due scenari](#confronto-fra-due-scenari)
- [Elenco delle funzioni](#elenco-delle-funzioni)
- [Riproducibilità](#riproducibilità)
- [Limiti](#limiti)
- [Lo studio del 2015](#lo-studio-del-2015)
- [Come citare](#come-citare)
- [Autori, licenza e fonti dei dati](#autori-licenza-e-fonti-dei-dati)

---

## Installazione

```r
# install.packages("remotes")
remotes::install_github("alfcrisci/mapheatrisk")
```

Pacchetti opzionali:

```r
# per scaricare nuovi dati MODIS
remotes::install_github("alfcrisci/urbanheatisland")
install.packages("geojsonsf")

# per scaricare fontanelle, supermercati, farmacie, alberi da OpenStreetMap
install.packages("osmdata")
```

Requisiti: R >= 4.1 e i pacchetti `terra`, `sf` e `mgcv`, che si installano
in automatico.

## Dati

Il pacchetto **non contiene dati**. I dati si scaricano la prima volta che
servono e restano in una cartella locale:

| Dati | Fonte | Come ottenerli |
|---|---|---|
| Dati dello studio 2001-2013: LST estiva a 100 m, griglie del censimento 2001 (totale e >= 65 anni), classi HERI pubblicate, LST e NDVI mensili, GlobCover, confini | Release GitHub [`studydata-v1`](https://github.com/alfcrisci/mapheatrisk/releases/tag/studydata-v1) (circa 50 MB) | `mhr_download_study_data()` |
| Popolazione residente e popolazione con 65 anni e più, per sezione di censimento, 2021 o 2023 | ISTAT: basi territoriali 2021 e dati per sezione di censimento (CC BY 4.0) | `istat_census_sections()`, `mhr_population()`; scaricati in automatico |
| LST MODIS (giorno e notte), NDVI, copertura del suolo, qualsiasi periodo | NASA AppEEARS, tramite `urbanheatisland` | `mhr_get_modis()` |
| Fontanelle, supermercati, farmacie, alberi, parchi | OpenStreetMap (Overpass API, ODbL) | `mhr_osm_features()` |
| Copertura arborea a 10 m | ESA WorldCover 2020/2021 (CC BY 4.0), letta direttamente da AWS | `tree_cover_layer("worldcover", ...)` |

**Dove vengono salvati i dati.** Per impostazione predefinita, nella cartella
cache dell'utente (`mhr_data_dir()`). Puoi sceglierne un'altra:

```r
mhr_set_data_dir("D:/dati/mapheatrisk")    # solo per la sessione corrente
# oppure, in modo permanente, in ~/.Renviron:
# MAPHEATRISK_DATA=D:/dati/mapheatrisk
```

Se hai già una copia decompressa dei dati dello studio, indica quella
cartella con `mhr_set_data_dir()` e non viene scaricato niente.

**Credenziali NASA Earthdata** (servono solo per `mhr_get_modis()`). Crea un
account gratuito su <https://urs.earthdata.nasa.gov> e aggiungi le
credenziali a `~/.Renviron`:

```
EARTHDATA_USER=tuo_utente
EARTHDATA_PASS=tua_password
```

## Primi passi

### 1. Riprodurre lo studio del 2015

```r
library(mapheatrisk)

mhr_download_study_data()                 # una volta sola, circa 50 MB

mhr_cities()
#>  [1] "bari"    "bologna" "catania" "firenze" "genova"  "milano"
#>  [7] "napoli"  "padova"  "palermo" "roma"    "torino"

x <- heri_city("firenze", period = "night")
x                                          # 2 layer: heri, heri_class

comuni <- mhr_boundaries("firenze", "comuni")
plot_heri(x$heri_class, comuni, main = "Firenze - notte")

heri_area(x$heri_class)                    # km² e % di ogni classe di rischio
heri_area(x$heri_class, comuni, zone_field = "comune")   # per comune
```

### 2. Stesse temperature, popolazione attuale (censimento ISTAT)

```r
x23 <- heri_city("firenze", period = "night", population = "istat", year = 2023)
```

I file ISTAT della regione si scaricano una volta sola e poi vengono
riutilizzati.

Per usare come popolazione vulnerabile i residenti con **75 anni e più**
(solo con i dati ISTAT; le griglie 2001 hanno solo i 65+):

```r
x75 <- heri_city("firenze", period = "night", population = "istat", year = 2023,
                 elderly = "75+")
p75 <- mhr_population("firenze", source = "istat", year = 2023, elderly = "75+")
names(p75)    # "pop" "pop75"
```

Mappa della **quota di anziani** sui residenti (%), per cella da 100 m o
per sezione di censimento ISTAT:

```r
sez <- mhr_elderly_share("firenze", level = "section", year = 2023)   # oppure level = "grid"
plot_elderly_share(sez, mhr_boundaries("firenze", "comuni"), lang = "it")
plot_elderly_share(mhr_elderly_share("firenze", level = "section", year = 2023,
                                     elderly = "75+"), lang = "it")
```

Le sezioni o celle con meno di 20 residenti restano vuote (`min_pop`).
Le griglie del censimento 2001 dello studio danno una quota quasi costante
dentro ogni comune: per questa mappa conviene usare i dati ISTAT.

### 3. Qualsiasi area italiana, qualsiasi periodo

```r
aoi  <- sf::st_read("mia_area_di_studio.gpkg")   # qualsiasi poligono
grid <- mhr_grid(aoi, res = 100)                 # griglia a 100 m, EPSG:3035

# MODIS per le estati 2019-2023 (maggio-settembre); può richiedere tempo
modis <- mhr_get_modis(aoi, years = 2019:2023, months = 5:9, template = grid)

# HERI con la popolazione ISTAT 2023 (regions = codice ISTAT della regione, es. 9 = Toscana)
h <- heri_aoi(modis$lst_night, aoi, regions = 9, year = 2023)
plot_heri(h$heri_class)
terra::writeRaster(h, "heri_notte.tif")
```

### 4. Usare dati propri

`heri_index()` accetta tre raster qualsiasi sulla stessa griglia:

```r
h <- heri_index(hazard        = terra::rast("lst.tif"),
                exposure      = terra::rast("popolazione.tif"),
                vulnerability = terra::rast("popolazione_65piu.tif"),
                weights = c(hazard = 0.5, exposure = 0.25, vulnerability = 0.25))
cl <- heri_classify(h)
```

## Metodo

### L'indice

HERI segue il **triangolo del rischio** di Crichton: il rischio nasce
dall'incontro tra un *pericolo* (il caldo), un'*esposizione* (le persone) e
una *vulnerabilità* (gli anziani). Ogni componente viene riportata fra 0 e
1 dentro l'area di studio (normalizzazione min-max), poi le tre componenti
si sommano con dei pesi:

```
HERI = 0,5 × LST_norm + 0,25 × POP_norm + 0,25 × POP65_norm
```

Nelle celle senza popolazione esposizione e vulnerabilità valgono 0, quindi
lì il rischio dipende solo dalla temperatura. I pesi si possono cambiare
con l'argomento `weights`.

### Classi di rischio

| Classe | HERI | Colore |
|---|---|---|
| 1 molto basso | 0,0-0,2 | verde scuro |
| 2 basso | 0,2-0,4 | verde chiaro |
| 3 moderato | 0,4-0,6 | giallo |
| 4 alto | 0,6-0,8 | arancione |
| 5 molto alto | 0,8-1,0 | rosso |

Nel pacchetto le etichette sono in inglese ("very low" ... "very high"). Per
averle in italiano usa l'argomento `labels`:
`heri_classify(h, labels = c("molto basso", "basso", "moderato", "alto", "molto alto"))`.

### Popolazione dalle sezioni di censimento ISTAT

Le sezioni di censimento sono poligoni irregolari. `census_to_grid()`
distribuisce i residenti di ogni sezione sulle celle da 100 m che la
sezione copre, in proporzione all'area coperta. Le sezioni più piccole di
circa 10 m vengono assegnate alla cella che contiene il loro centroide. I
totali restano esatti. La popolazione con 65 anni e più è
`P27 + P28 + P29` (65-69, 70-74, 75 anni e oltre); con `elderly = "75+"`
si usa solo `P29`.

### Temperatura superficiale dall'NDVI

`lst_ndvi_model()` stima, per ogni classe di copertura del suolo, un
modello additivo generalizzato (GAM) `LST ~ s(NDVI)`. Se il GAM non
converge usa un modello lineare. Nello studio originale questo era il modo
per portare la temperatura MODIS da 1 km a scale più fini.

## Capacità di adattamento: fontanelle, negozi, alberi

Avere vicino un posto dove rinfrescarsi, bere o trovare ombra riduce il
rischio per una persona anziana. Questi fattori si aggiungono all'indice
come **capacità di adattamento**: ognuno è un punteggio fra 0 e 1 (1 = buon
accesso) ed entra nell'indice come *mancanza di accesso*, così la
lontananza dal ristoro fa salire il rischio:

```
HERI = w_H·H + w_E·E + w_V·V + Σ_k w_k·(1 − A_k)
```

```r
library(mapheatrisk)
lst <- mhr_rast("lst_summer", "firenze", period = "day")   # griglia del risultato
aoi <- mhr_boundaries("firenze")

# 1. elementi da OpenStreetMap
ristoro <- mhr_osm_features(aoi, c("drinking_water", "supermarket", "pharmacy"))
table(ristoro$type)

# 2. distanza -> punteggio: 1 entro `full` m, 0 oltre `zero` m
fontanelle <- access_layer(ristoro[ristoro$type == "drinking_water", ], lst,
                           full = 200, zero = 500, name = "fontanelle")
negozi     <- access_layer(ristoro[ristoro$type == "supermarket", ], lst,
                           full = 300, zero = 800, name = "negozi")

# 3. copertura arborea (quota della cella, o di un intorno di 200 m, coperta da alberi)
alberi <- tree_cover_layer("worldcover", lst, radius = 200, name = "alberi")

# 4. HERI con capacità di adattamento: un peso per strato, totale = 1
w <- c(hazard = 0.40, exposure = 0.20, vulnerability = 0.20,
       fontanelle = 0.07, negozi = 0.07, alberi = 0.06)
x <- heri_city("firenze", "day", adaptive = c(fontanelle, negozi, alberi), weights = w)
plot_heri(x$heri_class)

# 5. quanto sono robuste le classi rispetto alla scelta dei pesi?
s <- heri_sensitivity(lst, mhr_rast("pop", "firenze"), mhr_rast("pop65", "firenze"),
                      adaptive = c(fontanelle, negozi, alberi), weights = w,
                      n = 100, variation = 0.2, seed = 1)
summary(s$runs$pct_changed)    # % di celle che cambiano classe in ogni prova
terra::plot(s$stability)       # quota di prove in cui ogni cella mantiene la classe
```

Lo stesso vale per qualsiasi area con `heri_aoi(..., adaptive = ...)` e con
dati propri: qualsiasi raster con punteggio 0-1 può essere uno strato di
adattamento (per esempio il censimento comunale degli alberi, i centri
climatizzati, le fermate del trasporto pubblico).

**Cose da tenere presenti**

- **I pesi sono una scelta.** Vanno resi espliciti e se ne controlla
  l'effetto con `heri_sensitivity()`. Con le sole tre componenti originali,
  variando ogni peso del ±20% a Firenze cambia classe in media l'8% delle
  celle (mediana di 100 prove), e circa metà delle celle non cambia mai.
  Se ci saranno dati sanitari (accessi al pronto soccorso, mortalità), i
  pesi si potranno calibrare su quelli.
- **Gli alberi contano in parte due volte**: abbassano già la temperatura
  superficiale. All'ombra degli alberi conviene dare un peso contenuto.
- **OpenStreetMap non è ugualmente completo ovunque** in Italia.
  Controlla quanti elementi trova prima di usarli.
- **Le distanze sono in linea d'aria.** A piedi lungo le strade sono più
  lunghe, quindi l'accesso risulta un po' sovrastimato.
- I poligoni (per esempio i parchi) sono misurati dal bordo, alla
  risoluzione della griglia.

## Confronto fra due scenari

`heri_compare()` confronta le classi di rischio di due scenari sulla stessa
griglia: con e senza capacità di adattamento, giorno e notte, due periodi,
due serie di pesi. Restituisce la superficie di ogni classe nei due
scenari, la **matrice di transizione** (km² che passano da una classe
all'altra), la quota di superficie che resta, sale o scende, un raster dei
cambi di classe e, se si vuole, la quota di superficie a rischio alto per
comune.

```r
lst    <- mhr_rast("lst_summer", "firenze", period = "day")
aoi    <- mhr_boundaries("firenze")
comuni <- mhr_boundaries("firenze", "comuni")

fontanelle <- access_layer(mhr_osm_features(aoi, "drinking_water"), lst,
                           full = 200, zero = 500, name = "fontanelle")
base  <- heri_city("firenze", "day")
nuovo <- heri_city("firenze", "day", adaptive = fontanelle,
                   weights = c(hazard = 0.45, exposure = 0.225,
                               vulnerability = 0.225, fontanelle = 0.10))

# confronto solo sulle celle abitate dentro l'area di studio
cmp <- heri_compare(base, nuovo,
                    mask  = heri_mask(lst, aoi, mhr_rast("pop", "firenze")),
                    zones = comuni, names = c("base", "fontanelle"))
cmp                                          # riepilogo, aree, transizioni, comuni
plot_transitions(cmp, lang = "it")           # matrice di transizione
plot_heri_compare(cmp, comuni, lang = "it")  # le due mappe e i cambi di classe
write_heri_compare(cmp, "risultati/firenze_fontanelle", boundaries = comuni, lang = "it")
```

`write_heri_compare()` salva le tabelle (CSV), un GeoTIFF con le due classi
e il cambio di classe, e le due figure (PNG). Con `lang = "it"` le figure
hanno testi ed etichette in italiano.

La maschera è importante: i raster coprono un rettangolo più grande
dell'area di studio e fuori dall'area gli elementi non vengono cercati,
quindi lì l'accesso risulta 0 e il rischio sale in modo artificiale.

## Colori

Quando il pacchetto è caricato, `terra::plot()` usa per default una palette
dal giallo al rosso (`mhr_palette("heat")`), più adatta a temperatura e
rischio del viridis di terra. Altre palette e come cambiarla o disattivarla:

```r
terra::plot(p$pop, col = mhr_palette("population"))   # per un solo grafico
mhr_set_terra_palette("access")                         # nuovo default
mhr_set_terra_palette(NULL)                             # torna al default di terra
options(mapheatrisk.terra_pal = FALSE)                  # prima di library(): non toccare terra
```

Palette: `"heat"`, `"population"`, `"access"`, `"stability"`. Le classi di
rischio usano sempre `heri_palette()`. L'opzione richiede una versione
recente di terra (circa 1.7-78 o successiva).

## Elenco delle funzioni

| Funzione | Cosa fa |
|---|---|
| **Dati** | |
| `mhr_download_study_data()` | scarica i dati dello studio 2001-2013 |
| `mhr_data_dir()`, `mhr_set_data_dir()` | dove vengono salvati i dati |
| `mhr_cities()` | le 11 città dello studio |
| `mhr_rast()`, `mhr_file()` | legge un raster dello studio (LST, popolazione, NDVI, ...) |
| `mhr_boundaries()` | aree di studio e comuni (`sf`) |
| **Popolazione** | |
| `istat_census_sections()` | sezioni di censimento ISTAT con residenti e residenti con 65 anni e più |
| `mhr_elderly_share()`, `plot_elderly_share()` | quota di residenti 65+ o 75+, per cella o sezione di censimento, e sua mappa |
| `census_to_grid()` | trasforma conteggi su poligoni in un raster, conservando i totali |
| `mhr_population()` | `pop` e `pop65` su una griglia (ISTAT o censimento 2001) |
| `mhr_grid()` | griglia regolare a 100 m per un'area |
| **Dati satellitari** | |
| `mhr_get_modis()` | LST MODIS giorno/notte, NDVI e copertura del suolo tramite `urbanheatisland` |
| `lst_ndvi_model()` | GAM della LST in funzione dell'NDVI, per classe di copertura del suolo |
| **Rischio** | |
| `heri_index()` | HERI da pericolo, esposizione e vulnerabilità |
| `heri_classify()` | 5 classi di rischio |
| `heri_city()` | HERI per una città dello studio |
| `heri_aoi()` | HERI per qualsiasi area (LST + ISTAT) |
| `heri_area()` | superficie e % di ogni classe, in totale o per comune |
| `heri_sensitivity()` | stabilità delle classi al variare dei pesi |
| `heri_compare()`, `heri_mask()` | confronto fra due scenari: aree, transizioni, cambi, comuni |
| `plot_transitions()`, `plot_heri_compare()`, `write_heri_compare()` | grafico della matrice di transizione, mappe, esportazione |
| **Capacità di adattamento** | |
| `mhr_osm_features()` | fontanelle, supermercati, farmacie, alberi, parchi da OpenStreetMap |
| `access_layer()` | punteggio di accesso 0-1 dalla distanza dall'elemento più vicino |
| `tree_cover_layer()` | quota di copertura arborea (ESA WorldCover o raster proprio) |
| **Mappe** | |
| `plot_heri()`, `heri_palette()`, `add_alpha()` | mappe e colori |
| `mhr_palette()`, `mhr_set_terra_palette()` | palette e palette di default di `terra::plot()` |

Ogni funzione ha una pagina di aiuto con esempi, per esempio `?heri_city`.
Le pagine di aiuto sono in inglese.

## Riproducibilità

- Gli script originali del 2015 sono conservati senza modifiche in
  [`legacy/`](legacy/). I loro dati intermedi si scaricano con
  `mhr_download_study_data("legacy")`.
- [`data-raw/validate_against_legacy.R`](data-raw/validate_against_legacy.R)
  verifica che `heri_city()` dia le stesse classi HERI degli script
  originali per tutte le 11 città, di giorno e di notte. Coincidono in ogni
  cella.
- Il modello GAM della LST riproduce da vicino l'output originale (Bari,
  agosto: differenza mediana 0,01 °C, massima 0,24 °C, correlazione
  0,9999). Le piccole differenze dipendono dalle versioni più recenti di
  `mgcv`.

## Limiti

- I raster pubblicati in `class_risk_layers` sono stati prodotti con una
  procedura un po' diversa da quella degli script di questo repository, e
  quindi non coincidono esattamente con l'output degli script.
- ISTAT potrebbe cambiare nomi o codici delle variabili. Se non trova le
  colonne attese, `istat_census_sections()` si ferma ed elenca le colonne
  disponibili. A quel punto si impostano `pop_var` e `age65_vars`.
- ESA GlobCover, la carta di copertura del suolo usata nello studio, non è
  disponibile su AppEEARS. `mhr_get_modis()` scarica al suo posto MODIS
  MCD12Q1 (classi IGBP). Con `lst_ndvi_model()` va usato
  `exclude_classes = c(15, 17, 255)`.
- Le richieste ad AppEEARS su aree grandi o su molti anni possono
  richiedere ore di elaborazione.

## Lo studio del 2015

Lo studio ha mappato il rischio da caldo diurno e notturno per le persone
con 65 anni e più, a 100 m di risoluzione. Ha riguardato le 11 città
italiane con più di 200.000 abitanti, nelle estati (maggio-settembre) dal
2001 al 2013.

- **Nord:** Milano, Torino, Genova, Bologna, Padova
- **Centro:** Firenze, Roma
- **Sud e isole:** Napoli, Bari, Palermo, Catania

**Risultati principali**

- Le aree a rischio più alto si trovano soprattutto nei centri delle città
  dell'interno e nei quartieri interni delle città costiere: lì si
  sommano temperature superficiali alte e molti residenti anziani.
- Le aree con l'HERI più alto non coincidono sempre con le superfici più
  calde.
- Le città costiere hanno una quota maggiore di superficie a rischio alto o
  molto alto (17,3%) rispetto alle città dell'interno (11,4%).
- Il rischio notturno è strettamente legato all'isola di calore urbana.

## Come citare

Se usi il pacchetto, cita sia il software sia l'articolo.

**Software**

> Crisci A., Morabito M. (2026). *mapheatrisk: Mapping Heat-Related Risk for
> the Elderly in Italian Cities*. Pacchetto R. Zenodo.
> <https://doi.org/10.5281/zenodo.24746625>

**Articolo**

> Morabito M., Crisci A., Gioli B., Gualtieri G., Toscano P., Di Stefano V.,
> Orlandini S., Gensini G.F. (2015). Urban-hazard risk analysis: mapping of
> heat-related risks in the elderly in major Italian cities. *PLoS ONE*
> 10(5): e0127277. <https://doi.org/10.1371/journal.pone.0127277>

In R: `citation("mapheatrisk")`. I BibTeX sono nel [README in inglese](README.md#citation).

## Autori, licenza e fonti dei dati

**Codice:** Alfonso Crisci (maintainer, <alfonso.crisci@cnr.it>) e Marco
Morabito.

**Autori dell'articolo e affiliazioni (2015):** Marco Morabito (a, b),
Alfonso Crisci (a), Beniamino Gioli (a), Giovanni Gualtieri (a), Piero
Toscano (a), Valentina Di Stefano (c), Simone Orlandini (b, c, d), Gian
Franco Gensini (b, e).
(a) Istituto di Biometeorologia, Consiglio Nazionale delle Ricerche (CNR),
Firenze;
(b) Centro Interdipartimentale di Bioclimatologia, Università di Firenze;
(c) Fondazione per il Clima e la Sostenibilità, Firenze;
(d) Dipartimento di Scienze delle Produzioni Agroalimentari e
dell'Ambiente, Università di Firenze;
(e) Clinica Medica e Cardiologia, Università di Firenze.

**Licenza:** GPL (>= 3).

**Fonti dei dati**

- Prodotti MODIS (MOD11A2, MOD13Q1, MCD12Q1): NASA EOSDIS Land Processes
  DAAC, tramite AppEEARS.
- Dati censuari e basi territoriali: ISTAT, CC BY 4.0.
- Griglie di popolazione 2001: dati del censimento 2001 sulla griglia a
  100 m JRC/Eurostat.
- Copertura del suolo nello studio: ESA GlobCover.
- Fontanelle, negozi, farmacie, alberi: © contributori di OpenStreetMap,
  ODbL.
- Copertura arborea: © ESA WorldCover project / Contains modified
  Copernicus Sentinel data (2021) processed by ESA WorldCover consortium,
  CC BY 4.0.
