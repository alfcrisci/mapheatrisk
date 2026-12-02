# Compares the new package functions with the results saved by the legacy
# scripts (studydata/legacy_data/final_data/ras_citta_full.rds and studydata/legacy_data/example/).
# Run from the package root after installing the package:
#   Rscript data-raw/validate_against_legacy.R
library(mapheatrisk)

legacy <- readRDS("studydata/legacy_data/final_data/ras_citta_full.rds")
cities <- readRDS("studydata/legacy_data/gis_city_resources/city.rds")

res <- do.call(rbind, lapply(seq_along(cities), function(i) {
  out <- lapply(c(day = "day", nig = "night"), function(p) {
    x <- heri_city(cities[i], p)
    new_risk <- terra::values(x$heri, mat = FALSE)
    new_cls <- terra::values(x$heri_class, mat = FALSE)
    old_risk <- legacy[[i]][[paste0("risk_", substr(p, 1, 3))]]
    old_cls <- legacy[[i]][[paste0("Crisk_", substr(p, 1, 3))]]
    c(max_abs_diff = max(abs(new_risk - old_risk), na.rm = TRUE),
      same_na = identical(is.na(new_risk), is.na(old_risk)),
      class_agreement = mean(new_cls == old_cls, na.rm = TRUE))
  })
  data.frame(city = cities[i],
             day_maxdiff = out$day[["max_abs_diff"]], day_na_ok = as.logical(out$day[["same_na"]]),
             day_class_agree = out$day[["class_agreement"]],
             nig_maxdiff = out$nig[["max_abs_diff"]], nig_na_ok = as.logical(out$nig[["same_na"]]),
             nig_class_agree = out$nig[["class_agreement"]])
}))
print(res, digits = 3)

# LST GAM example (Bari, August daytime)
fit <- lst_ndvi_model(mhr_rast("ndvi", "bari", month = "ago"),
                      mhr_rast("lst_monthly", "bari", period = "day", month = "ago"),
                      mhr_rast("landcover", "bari"))
old <- terra::rast("studydata/legacy_data/example/bari_LST_gam.tif")
old_res <- terra::rast("studydata/legacy_data/example/bari_LST_gam_res.tif")
cat("\nBari LST GAM, max |new - old| fitted:  ",
    max(abs(terra::values(fit$lst_fit - old)), na.rm = TRUE),
    "\nBari LST GAM, max |new - old| residual: ",
    max(abs(terra::values(fit$lst_residual - old_res)), na.rm = TRUE), "\n")
