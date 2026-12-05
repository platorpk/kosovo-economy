# ==============================================================================
# 14c_part2_layer.R  Which VNP46A4 layer is in the yearly tifs written by 10_?
# CHECK: verification behind statements in DESIGN.md and README.md. Not needed to render the film.
# Every radiance composite in the raw .h5 tiles is mosaicked over the window and
# compared cell by cell with the tif, all 12 years.
# Reads: data/raw/blackmarble/. Writes: data/processed/part2_layer_check.csv
# Run from the piece root:  Rscript R/14c_part2_layer.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
BM <- file.path(RAW_DIR, "blackmarble"); H5 <- file.path(BM, "h5")
cat("blackmarbler", as.character(packageVersion("blackmarbler")), "\n"); print(args(blackmarbler::bm_raster))
f1 <- list.files(H5, "[.]h5$", full.names = TRUE)[1]; cat(names(rast(f1)), sep = "\n")
LY <- grep("_Composite_Snow_(Free|Covered)$", names(rast(f1)), value = TRUE); cat("\ncompared:", LY, "\n"); stopifnot(length(LY) >= 4)
o <- lapply(2014:2025, function(y) {
  t <- rast(file.path(BM, sprintf("VNP46A4_%d.tif", y)))
  hs <- list.files(H5, sprintf("^VNP46A4[.]A%d001[.].*[.]h5$", y), full.names = TRUE); stopifnot(length(hs) == 4)
  m <- do.call(merge, lapply(hs, function(h) crop(rast(h)[[LY]], ext(t))))
  compareGeom(m, t); tv <- values(t, mat = FALSE); mv <- values(m)
  bind_rows(lapply(LY, function(l) tibble(year = y, layer = l, cells = length(tv), differing = sum(abs(mv[, l] - tv) > 1e-4, na.rm = TRUE), na_mismatch = sum(is.na(mv[, l]) != is.na(tv)))))
}) |> bind_rows()
write_csv(o, file.path(PROC_DIR, "part2_layer_check.csv")); options(width = 200)
print(o |> group_by(layer) |> summarise(years = n(), differing = sum(differing), min_differing_year = min(differing), na_mismatch = sum(na_mismatch)))
