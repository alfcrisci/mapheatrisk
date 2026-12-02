#' Compare two HERI scenarios
#'
#' Compares the risk classes of two scenarios on the same grid, e.g. the
#' original index and the index with adaptive capacity (fountains, trees,
#' ...), two periods, or two weightings. Computes the area of each class in
#' both scenarios, the transition matrix between classes (km²), the share of
#' cells that change class, a raster of class changes and, optionally, the
#' share of high-risk area in each zone (municipality).
#'
#' Rasters often cover a rectangle larger than the study area: use `mask` to
#' restrict the comparison, e.g. to the study area polygon, or to inhabited
#' cells with [heri_mask()].
#'
#' @param base,new HERI results on the same grid: the output of
#'   [heri_city()] / [heri_aoi()] (the `heri_class` layer is used) or
#'   categorical rasters from [heri_classify()].
#' @param mask Optional area to keep: `sf`/[terra::SpatVector] polygons or a
#'   raster (cells that are `NA`, `0` or `FALSE` are dropped).
#' @param zones Optional `sf` polygons (e.g. municipalities) for the
#'   per-zone table.
#' @param zone_field Attribute of `zones` with the zone names.
#' @param high_classes Classes counted as high risk in the per-zone table
#'   (default 4 and 5, "high" and "very high").
#' @param names Labels of the two scenarios.
#' @return An object of class `heri_comparison`: a list with
#'   * `areas`: area (km²) and share (%) of each class in both scenarios;
#'   * `transitions`: matrix of km² from each class of `base` (rows) to each
#'     class of `new` (columns);
#'   * `summary`: km² and % of area that stays, goes up, goes down;
#'   * `change`: raster of the class difference (`new - base`);
#'   * `zones`: per-zone % of high-risk area (if `zones` is given);
#'   * `base`, `new`: the two (masked) class rasters.
#' @seealso [plot_transitions()], [plot_heri_compare()], [write_heri_compare()]
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' lst <- mhr_rast("lst_summer", "padova")
#' acc <- terra::init(terra::rast(lst), "x")
#' acc <- (acc - terra::global(acc, "min")[1, 1]) /
#'   diff(unlist(terra::global(acc, range)))
#' names(acc) <- "fountains"
#' base <- heri_city("padova")
#' new  <- heri_city("padova", adaptive = acc,
#'                   weights = c(hazard = 0.45, exposure = 0.225,
#'                               vulnerability = 0.225, fountains = 0.1))
#' cmp <- heri_compare(base, new, mask = mhr_boundaries("padova"))
#' cmp
#' plot_transitions(cmp)
heri_compare <- function(base, new, mask = NULL, zones = NULL, zone_field = "comune",
                         high_classes = c(4, 5), names = c("base", "new")) {
  b <- class_layer(base)
  n <- class_layer(new)
  if (!terra::compareGeom(b, n, stopOnError = FALSE)) {
    stop("`base` and `new` must be on the same grid.", call. = FALSE)
  }
  if (!is.null(mask)) {
    keep <- mask_raster(mask, b)
    b <- terra::mask(b, keep)
    n <- terra::mask(n, keep)
  }
  lv <- terra::levels(b)[[1]]
  if (!is.data.frame(lv) || nrow(lv) == 0) {
    k <- max(terra::global(c(b, n), "max", na.rm = TRUE)[, 1])
    lv <- data.frame(value = seq_len(k), heri_class = as.character(seq_len(k)))
  }
  codes <- lv[[1]]
  labels <- as.character(lv[[2]])

  vb <- terra::values(b, mat = FALSE)
  vn <- terra::values(n, mat = FALSE)
  area <- cell_area_km2(b)
  ok <- !is.na(vb) & !is.na(vn)
  fb <- factor(vb[ok], levels = codes, labels = labels)
  fn <- factor(vn[ok], levels = codes, labels = labels)
  a <- area[ok]

  tr <- tapply(a, list(fb, fn), sum)
  tr[is.na(tr)] <- 0
  names(dimnames(tr)) <- names

  tot <- sum(a)
  ab <- rowSums(tr)
  an <- colSums(tr)
  areas <- data.frame(class = factor(labels, levels = labels),
                      area_base = ab, percent_base = 100 * ab / tot,
                      area_new = an, percent_new = 100 * an / tot,
                      diff_km2 = an - ab, diff_points = 100 * (an - ab) / tot,
                      row.names = NULL)
  names(areas) <- sub("base", names[1], sub("new", names[2], names(areas)))

  same <- sum(diag(tr))
  up <- sum(tr[upper.tri(tr)])
  down <- sum(tr[lower.tri(tr)])
  summ <- data.frame(change = c("same", "up", "down"),
                     area_km2 = c(same, up, down),
                     percent = 100 * c(same, up, down) / tot)

  change <- terra::as.int(n) - terra::as.int(b)
  names(change) <- "class_change"

  zt <- NULL
  if (!is.null(zones)) {
    high_share <- function(r) {
      x <- heri_area(r, zones, zone_field = zone_field)
      x$high <- as.integer(x$class) %in% match(high_classes, codes)
      stats::aggregate(list(percent = x$percent * x$high), by = list(zone = x$zone), FUN = sum)
    }
    zt <- merge(high_share(b), high_share(n), by = "zone", all = TRUE,
                suffixes = paste0("_", names))
    zt[is.na(zt)] <- 0
    zt$diff_points <- zt[[3]] - zt[[2]]
    zt <- zt[order(-zt$diff_points), ]
    rownames(zt) <- NULL
  }

  structure(list(areas = areas, transitions = tr, summary = summ, change = change,
                 zones = zt, base = b, new = n, names = names, labels = labels),
            class = "heri_comparison")
}

#' @export
print.heri_comparison <- function(x, ...) {
  cat("HERI comparison:", x$names[1], "->", x$names[2], "\n")
  s <- x$summary
  cat(sprintf("  %s: %.2f km2 (%.1f%%)\n", c("Same class", "Higher class", "Lower class"),
              s$area_km2, s$percent), sep = "")
  cat("\nArea by class (km2, %):\n")
  a <- x$areas
  a[-1] <- round(a[-1], 2)
  print(a, row.names = FALSE)
  cat("\nTransitions (km2; rows =", x$names[1], ", columns =", x$names[2], "):\n")
  print(round(x$transitions, 2))
  if (!is.null(x$zones)) {
    cat("\nHigh-risk area by zone (%):\n")
    z <- x$zones
    z[-1] <- round(z[-1], 2)
    print(z, row.names = FALSE)
  }
  invisible(x)
}

#' Plot the transition matrix between two HERI scenarios
#'
#' Heat map of [heri_compare()] transitions: each box shows the km² moving
#' from a class of the first scenario (row) to a class of the second
#' (column), and the share of the starting class. Grey = same class, red =
#' higher class, green = lower class.
#'
#' @param x A `heri_comparison` object from [heri_compare()].
#' @param main Title.
#' @param lang Language of the fixed texts and class labels: `"en"` or `"it"`.
#' @param file Optional PNG file to write instead of plotting on screen.
#' @param width,height,res PNG size (pixels) and resolution.
#' @return The matrix of row percentages, invisibly.
#' @export
#' @examples
#' b <- terra::rast(matrix(c(1, 2, 2, 3, 4, 5), 2))
#' n <- terra::rast(matrix(c(1, 3, 2, 3, 5, 5), 2))
#' cmp <- heri_compare(heri_classify(b / 5 - 0.1), heri_classify(n / 5 - 0.1))
#' plot_transitions(cmp)
plot_transitions <- function(x, main = NULL, lang = c("en", "it"), file = NULL,
                             width = 1500, height = 1250, res = 150) {
  stopifnot(inherits(x, "heri_comparison"))
  lang <- match.arg(lang)
  tx <- compare_texts(lang, x)
  m <- x$transitions
  dimnames(m) <- list(tx$labels, tx$labels)
  pct <- sweep(m, 1, pmax(rowSums(m), 1e-12), "/") * 100
  k <- nrow(m)
  up <- grDevices::colorRampPalette(c("white", "#fdd49e", "#ef6548", "#990000"))(101)
  down <- grDevices::colorRampPalette(c("white", "#c7e9c0", "#41ab5d", "#00441b"))(101)
  same <- grDevices::colorRampPalette(c("white", "#d9d9d9", "#969696", "#404040"))(101)

  if (!is.null(file)) {
    grDevices::png(file, width = width, height = height, res = res)
    on.exit(grDevices::dev.off(), add = TRUE)
  }
  op <- graphics::par(mar = c(6, 9, 7, 2))
  on.exit(graphics::par(op), add = TRUE, after = FALSE)
  graphics::plot(NA, xlim = c(0.5, k + 0.5), ylim = c(k + 0.5, 0.5), axes = FALSE,
                 xlab = "", ylab = "", xaxs = "i", yaxs = "i")
  graphics::title(main %||% tx$title, line = 4.5)
  for (i in seq_len(k)) for (j in seq_len(k)) {
    p <- round(pct[i, j]) + 1
    col <- if (i == j) same[p] else if (j > i) up[p] else down[p]
    graphics::rect(j - 0.5, i - 0.5, j + 0.5, i + 0.5, col = col, border = "grey70")
    if (m[i, j] > 0) {
      graphics::text(j, i, sprintf("%.1f km\u00b2\n(%.0f%%)", m[i, j], pct[i, j]),
                     cex = 0.8, col = if (pct[i, j] > 60) "white" else "black")
    }
  }
  graphics::axis(3, at = seq_len(k), labels = tx$labels, tick = FALSE, cex.axis = 0.85, line = -0.8)
  graphics::axis(2, at = seq_len(k), labels = tx$labels, tick = FALSE, las = 1, cex.axis = 0.85)
  graphics::mtext(tx$col, side = 3, line = 2, cex = 0.9)
  graphics::mtext(tx$row, side = 2, line = 7.5, cex = 0.9)
  s <- x$summary
  graphics::mtext(sprintf(tx$summary, s$area_km2[1], s$percent[1], s$area_km2[2], s$percent[2],
                          s$area_km2[3], s$percent[3]), side = 1, line = 1.5, cex = 0.85)
  graphics::mtext(tx$legend, side = 1, line = 3, cex = 0.7, col = "grey30")
  invisible(pct)
}

#' Maps of two HERI scenarios and of the class changes
#'
#' Three maps side by side: risk classes of the first and of the second
#' scenario, and the class change (red = higher, blue = lower).
#'
#' @inheritParams plot_transitions
#' @param boundaries Optional `sf` polygons drawn on the maps.
#' @param width,height,res PNG size (pixels) and resolution.
#' @return `x`, invisibly.
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' cmp <- heri_compare(heri_city("bari", "day"), heri_city("bari", "night"),
#'                     names = c("day", "night"))
#' plot_heri_compare(cmp, mhr_boundaries("bari", "comuni"))
plot_heri_compare <- function(x, boundaries = NULL, lang = c("en", "it"), file = NULL,
                              width = 2700, height = 1000, res = 150) {
  stopifnot(inherits(x, "heri_comparison"))
  lang <- match.arg(lang)
  tx <- compare_texts(lang, x)
  if (!is.null(file)) {
    grDevices::png(file, width = width, height = height, res = res)
    on.exit(grDevices::dev.off(), add = TRUE)
  }
  op <- graphics::par(mfrow = c(1, 3))
  on.exit(graphics::par(op), add = TRUE, after = FALSE)
  relabel <- function(r) {
    lv <- terra::levels(r)[[1]]
    lv[[2]] <- tx$labels
    levels(r) <- lv
    r
  }
  plot_heri(relabel(x$base), boundaries, main = x$names[1], axes = FALSE)
  plot_heri(relabel(x$new), boundaries, main = x$names[2], axes = FALSE)
  ch <- terra::clamp(x$change, -1, 1)
  levels(ch) <- data.frame(value = -1:1, change = tx$change_levels)
  terra::plot(ch, main = tx$change, axes = FALSE, all_levels = TRUE,
              col = c("#2c7bb6", "grey92", "#d7191c"))
  if (!is.null(boundaries)) {
    terra::lines(terra::project(terra::vect(boundaries), ch), col = "grey30", lwd = 0.6)
  }
  invisible(x)
}

#' Write a HERI comparison to files
#'
#' Writes the tables (CSV), the rasters (GeoTIFF with the two class layers
#' and the class change) and the two figures (PNG) of a [heri_compare()]
#' result.
#'
#' @inheritParams plot_heri_compare
#' @param dir Output directory (created if needed).
#' @param prefix File-name prefix.
#' @return The paths of the written files, invisibly.
#' @export
#' @examples
#' b <- terra::rast(matrix(c(1, 2, 2, 3, 4, 5), 2))
#' n <- terra::rast(matrix(c(1, 3, 2, 3, 5, 5), 2))
#' cmp <- heri_compare(heri_classify(b / 5 - 0.1), heri_classify(n / 5 - 0.1))
#' write_heri_compare(cmp, tempfile())
write_heri_compare <- function(x, dir, prefix = "heri_compare", boundaries = NULL,
                               lang = c("en", "it")) {
  stopifnot(inherits(x, "heri_comparison"))
  lang <- match.arg(lang)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  f <- function(s) file.path(dir, paste0(prefix, "_", s))
  out <- c(areas = f("areas.csv"), summary = f("summary.csv"),
           transitions = f("transitions_km2.csv"), rasters = f("classes.tif"),
           matrix_png = f("transitions.png"), maps_png = f("maps.png"))
  utils::write.csv(x$areas, out[["areas"]], row.names = FALSE)
  utils::write.csv(x$summary, out[["summary"]], row.names = FALSE)
  utils::write.csv(as.data.frame.matrix(x$transitions), out[["transitions"]])
  if (!is.null(x$zones)) {
    out <- c(out, zones = f("zones_high_risk.csv"))
    utils::write.csv(x$zones, out[["zones"]], row.names = FALSE)
  }
  r <- c(terra::as.int(x$base), terra::as.int(x$new), x$change)
  names(r) <- c(x$names, "class_change")
  terra::writeRaster(r, out[["rasters"]], overwrite = TRUE)
  plot_transitions(x, lang = lang, file = out[["matrix_png"]])
  plot_heri_compare(x, boundaries, lang = lang, file = out[["maps_png"]])
  invisible(out)
}

#' Mask of the study area and of inhabited cells
#'
#' Helper for [heri_compare()]: keeps the cells inside `aoi` and, if
#' `population` is given, only those with population greater than 0.
#'
#' @param template Grid ([terra::SpatRaster]).
#' @param aoi Optional `sf`/[terra::SpatVector] polygons.
#' @param population Optional population raster on the same grid.
#' @return A raster with 1 for kept cells and `NA` elsewhere.
#' @export
#' @examplesIf mapheatrisk:::has_study_data()
#' m <- heri_mask(mhr_rast("lst_summer", "bari"), mhr_boundaries("bari"),
#'                mhr_rast("pop", "bari"))
heri_mask <- function(template, aoi = NULL, population = NULL) {
  template <- as_spatraster(template)[[1]]
  out <- terra::init(terra::rast(template), 1)
  if (!is.null(aoi)) out <- terra::mask(out, terra::project(as_spatvector(aoi), out))
  if (!is.null(population)) {
    p <- as_spatraster(population)[[1]]
    out <- terra::mask(out, p > 0, maskvalues = c(NA, 0))
  }
  names(out) <- "mask"
  out
}

# helpers ----------------------------------------------------------------------

class_layer <- function(x) {
  x <- as_spatraster(x)
  if ("heri_class" %in% names(x)) x[["heri_class"]] else x[[1]]
}

mask_raster <- function(mask, template) {
  if (inherits(mask, c("sf", "sfc", "SpatVector"))) {
    v <- terra::project(as_spatvector(mask), template)
    return(terra::rasterize(v, terra::rast(template), field = 1))
  }
  m <- as_spatraster(mask)[[1]]
  if (!terra::compareGeom(m, template, stopOnError = FALSE)) {
    m <- terra::resample(m, template, method = "near")
  }
  terra::classify(m, cbind(0, NA))
}

compare_texts <- function(lang, x) {
  default_en <- c("very low", "low", "moderate", "high", "very high")
  if (lang == "it") {
    labels <- x$labels
    if (identical(labels, default_en)) labels <- c("molto basso", "basso", "moderato", "alto", "molto alto")
    list(labels = labels,
         title = paste("Transizioni fra classi HERI:", x$names[1], "vs", x$names[2]),
         col = paste("classe", x$names[2]), row = paste("classe", x$names[1]),
         summary = "Restano: %.1f km\u00b2 (%.0f%%)   Salgono: %.1f km\u00b2 (%.0f%%)   Scendono: %.1f km\u00b2 (%.0f%%)",
         legend = "grigio = stessa classe; rosso = sale di classe; verde = scende (intensit\u00e0 = % della classe di partenza)",
         change = "Cambio di classe", change_levels = c("scende", "uguale", "sale"))
  } else {
    list(labels = x$labels,
         title = paste("Transitions between HERI classes:", x$names[1], "vs", x$names[2]),
         col = paste(x$names[2], "class"), row = paste(x$names[1], "class"),
         summary = "Same: %.1f km\u00b2 (%.0f%%)   Up: %.1f km\u00b2 (%.0f%%)   Down: %.1f km\u00b2 (%.0f%%)",
         legend = "grey = same class; red = higher class; green = lower class (shade = % of the starting class)",
         change = "Class change", change_levels = c("lower", "same", "higher"))
  }
}

# Cell areas in km2; for rasters without CRS the units are assumed to be metres.
cell_area_km2 <- function(r) {
  if (terra::crs(r) == "") return(rep(prod(terra::res(r)) / 1e6, terra::ncell(r)))
  terra::values(terra::cellSize(r, unit = "km"), mat = FALSE)
}
