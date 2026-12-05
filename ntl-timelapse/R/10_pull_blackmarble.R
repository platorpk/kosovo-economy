# ==============================================================================
# 10_pull_blackmarble.R  (Phase 1c/1d)
# Pulls NASA Black Marble VNP46A4, 2014-2025, for 13-24E, 39-47N, through
# blackmarbler (added at the author's request, 2026-12-02). Default variable
# (NearNadir_Composite_Snow_Free) and default quality handling (no flag removed).
# Token: Windows user environment variable BEARER_NASA (see nasa_token() in
# 01_functions.R). Never printed, never in code, never in a file here.
# Writes: data/raw/blackmarble/h5/ (raw granules), data/raw/blackmarble/*.tif,
#         data/processed/blackmarble_inventory.csv
# Run from the piece root:  Rscript R/10_pull_blackmarble.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
tok <- nasa_token()
BM_DIR <- file.path(RAW_DIR, "blackmarble"); H5 <- file.path(BM_DIR, "h5")
dir.create(H5, recursive = TRUE, showWarnings = FALSE)
roi  <- st_as_sf(st_as_sfc(st_bbox(c(xmin = 13, ymin = 39, xmax = 24, ymax = 47), crs = 4326)))
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE)
# Tiles are fetched here, 2 s apart (house rule 5), from the URLs blackmarbler
# itself uses (collection 5200); bm_raster() then finds them in h5_dir.
g  <- fromJSON(file.path(RAW_DIR, "cmr", "g_2.json"))$feed$entry$producer_granule_id
gy <- as.integer(substr(g, 10, 13))
g  <- sort(g[gy %in% 2014:2025]); stopifnot(length(g) == 48)
# One tile: stream to .part, abort a stall (< 5 kB/s for 60 s), resume from the
# bytes on disk, up to 8 tries. Redirects are refused (= not authorised).
fetch_tile <- function(url, out) {
  part <- paste0(out, ".part")
  for (k in 1:8) {
    have <- if (file.exists(part)) file.size(part) else 0
    h <- new_handle(followlocation = FALSE, low_speed_limit = 5000, low_speed_time = 60, connecttimeout = 60)
    if (have > 0) handle_setopt(h, resume_from_large = have)
    handle_setheaders(h, Authorization = paste("Bearer", tok))
    con <- file(part, if (have > 0) "ab" else "wb"); ok <- NULL
    res <- tryCatch(curl_fetch_stream(url, function(x) {
      if (is.null(ok)) ok <<- handle_data(h)$status_code %in% c(if (have > 0) 206L else 200L)
      if (ok) writeBin(x, con) }, handle = h), error = function(e) e)
    close(con); st <- handle_data(h)$status_code
    if (!inherits(res, "error") && st %in% c(200L, 206L)) {
      hd <- parse_headers_list(rawToChar(handle_data(h)$headers))
      want <- have + as.numeric(hd[["content-length"]])
      if (length(want) == 1 && file.size(part) == want && identical(readBin(part, "raw", 4), as.raw(c(0x89, 0x48, 0x44, 0x46)))) { file.rename(part, out); return(invisible(want)) }
      stop("size or HDF5 check failed: ", basename(out))
    }
    if (!inherits(res, "error")) stop("HTTP ", st, " for ", basename(out))
    cat("  retry", k, basename(out), conditionMessage(res), "at", file.size(part), "\n"); Sys.sleep(5)
  }
  stop("gave up on ", basename(out))
}
for (nm in g) {
  out <- file.path(H5, nm); if (file.exists(out)) next
  url <- sprintf("https://ladsweb.modaps.eosdis.nasa.gov/archive/allData/5200/VNP46A4/%s/%s/%s", substr(nm, 10, 13), substr(nm, 14, 16), nm)
  n <- fetch_tile(url, out)
  cat(format(Sys.time(), "%H:%M:%S"), "got", nm, n, "\n"); flush(stdout()); Sys.sleep(POLITE_SLEEP)
}
inv <- lapply(2014:2025, function(y) {
  f <- file.path(BM_DIR, sprintf("VNP46A4_%d.tif", y))
  if (!file.exists(f)) {
    r <- blackmarbler::bm_raster(roi, "VNP46A4", y, tok, h5_dir = H5, check_all_tiles_exist = TRUE)
    if (is.null(r)) stop("no raster returned for ", y)
    writeRaster(r, f); Sys.sleep(POLITE_SLEEP)
  }
  h <- list.files(H5, sprintf("^VNP46A4[.]A%d001[.].*[.]h5$", y))
  r <- rast(f); m <- rasterize(vect(land), r, field = 1)
  v <- values(r, mat = FALSE)[!is.na(values(m, mat = FALSE))]; e <- as.vector(ext(r))
  tibble(year = y, tiles = length(h), collection = paste(unique(substr(basename(h), 25, 27)), collapse = ";"),
         epsg = crs(r, describe = TRUE)$code, res = res(r)[1], xmin = e[1], xmax = e[2], ymin = e[3], ymax = e[4],
         min = min(v, na.rm = TRUE), max = max(v, na.rm = TRUE), na_land = mean(is.na(v)))
}) |> bind_rows()
write_csv(inv, file.path(PROC_DIR, "blackmarble_inventory.csv")); print(inv, width = 200)
# Collection 2 radiance fill is -999.9 (User Guide v2.0, 2024), but blackmarbler
# masks 65535 only: a negative minimum means fill leaked in. Stop, do not patch.
stopifnot(all(inv$min >= 0), all(inv$max < 65535))
stopifnot(identical(inv$year, 2014:2025), all(inv$tiles == 4), length(unique(inv$collection)) == 1,
          all(inv$epsg == "4326"), nrow(distinct(inv, res, xmin, xmax, ymin, ymax)) == 1)
