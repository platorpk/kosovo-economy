# ==============================================================================
# 03_pull_geoboundaries.R
# Downloads geoBoundaries gbOpen ADM0 polygons for XKX, ALB, SRB, MNE, MKD, BIH
# (analysis set) and HRV (context), pinned to commit 9469f09.
# Writes: data/raw/geoBoundaries-<ISO>-ADM0.geojson (raw, never edited),
#         data/processed/wb_adm0.gpkg (combined, EPSG:4326, with house names).
# Note: source shapeName labels stay as published; house names come from the
#   HOUSE_NAME lookup in 01_functions.R keyed on ISO code.
# Run from the piece root:  Rscript R/03_pull_geoboundaries.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")

isos <- c(ISO_WB, ISO_CTX)
for (iso in isos) {
  out <- file.path(RAW_DIR, sprintf("geoBoundaries-%s-ADM0.geojson", iso))
  if (file.exists(out)) { cat("raw already present, skipping download:", out, "\n"); next }
  curl_download(gb_url(iso), out); Sys.sleep(POLITE_SLEEP)
}

adm0 <- lapply(isos, function(iso) {
  g <- st_read(file.path(RAW_DIR, sprintf("geoBoundaries-%s-ADM0.geojson", iso)), quiet = TRUE)
  stopifnot(nrow(g) == 1, g$shapeGroup == iso)
  g |> transmute(iso = shapeGroup, shapeName_src = shapeName)
}) |> bind_rows()

unmatched <- setdiff(adm0$iso, names(HOUSE_NAME))
if (length(unmatched)) stop("ISO codes with no house name: ", paste(unmatched, collapse = ", "))
adm0 <- adm0 |> mutate(name = unname(HOUSE_NAME[iso]), context_only = iso %in% ISO_CTX)
stopifnot(nrow(adm0) == 7, st_crs(adm0)$epsg == 4326)

st_write(adm0, file.path(PROC_DIR, "wb_adm0.gpkg"), delete_dsn = TRUE, quiet = TRUE)
cat("\n--- verify ---\n"); print(st_drop_geometry(adm0)); print(st_bbox(adm0))

# --- Phase 1b: display-only neighbours (land mask + land/sea shading) --------
for (iso in ISO_DISP) {
  out <- file.path(RAW_DIR, sprintf("geoBoundaries-%s-ADM0.geojson", iso))
  if (file.exists(out)) { cat("raw already present, skipping download:", out, "\n"); next }
  curl_download(gb_url(iso), out); Sys.sleep(POLITE_SLEEP)
}
win <- st_as_sfc(st_bbox(c(xmin = 12.5, xmax = 24.5, ymin = 38.5, ymax = 47.5), crs = 4326))
disp <- lapply(c(ISO_WB, ISO_CTX, ISO_DISP), function(iso) {
  g <- st_read(file.path(RAW_DIR, sprintf("geoBoundaries-%s-ADM0.geojson", iso)), quiet = TRUE)
  stopifnot(nrow(g) == 1, g$shapeGroup == iso)
  g |> transmute(iso = shapeGroup, wb6 = shapeGroup %in% ISO_WB)
}) |> bind_rows() |> st_make_valid()
sf_use_s2(FALSE)
disp <- suppressWarnings(st_intersection(disp, win))
disp <- st_simplify(disp, dTolerance = 0.002, preserveTopology = TRUE)   # display only
stopifnot(nrow(disp) == 14, setequal(disp$iso, c(ISO_WB, ISO_CTX, ISO_DISP)))
st_write(disp, file.path(PROC_DIR, "window_land_display.gpkg"), delete_dsn = TRUE, quiet = TRUE)
cat("\n--- display land: 14 ADM0 polygons clipped to window ---\n"); print(st_drop_geometry(disp))
