# ==============================================================================
# 04_inventory.R
# Lists the unzipped bloomtopcode_fix rasters: which years are present, and per
# year the CRS, resolution, extent, dimensions, data type, nodata flag and the
# full-raster value range (min, max, plus share of cells that are NA and zero).
# Reads:  data/raw/bloomtopcode_fix/  (from 02_pull_zenodo.R)
# Writes: data/processed/inventory.csv
# Guards: exactly 34 years 1992–2025 with no gaps or duplicates; one CRS across
#   all years and it is geographic WGS84 (EPSG:4326); one grid across all years.
# Run from the piece root:  Rscript R/04_inventory.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")

yf <- list_year_rasters()
cat("raster files found:", nrow(yf), "\n")
print(yf |> mutate(file = sub(paste0(UNZ_DIR, "/"), "", file, fixed = TRUE)), n = 50)

missing <- setdiff(YEARS, yf$year)
extra   <- setdiff(yf$year, YEARS)
dups    <- yf$year[duplicated(yf$year)]
cat("missing years:", if (length(missing)) missing else "none", "\n")
cat("unexpected years:", if (length(extra)) extra else "none", "\n")
cat("duplicated years:", if (length(dups)) dups else "none", "\n")

inv <- lapply(seq_len(nrow(yf)), function(i) {
  r  <- rast(yf$file[i])
  mm <- minmax(r, compute = TRUE)
  # global() over the full grid: share NA and share exactly zero
  na_share   <- global(is.na(r), "mean")[1, 1]
  zero_share <- global(r == 0, "mean", na.rm = TRUE)[1, 1]
  e <- ext(r)
  tibble(
    year = yf$year[i], file = basename(yf$file[i]),
    nlyr = nlyr(r), crs_epsg = crs(r, describe = TRUE)$code,
    crs_name = crs(r, describe = TRUE)$name,
    res_x = res(r)[1], res_y = res(r)[2], ncol = ncol(r), nrow = nrow(r),
    xmin = e$xmin, xmax = e$xmax, ymin = e$ymin, ymax = e$ymax,
    datatype = datatype(r), nodata = paste(NAflag(r), collapse = ";"),
    min = mm[1, 1], max = mm[2, 1], na_share = na_share, zero_share = zero_share
  )
}) |> bind_rows()

write_csv(inv, file.path(PROC_DIR, "inventory.csv"))
options(width = 200)
cat("\n--- inventory ---\n")
print(inv |> select(year, nlyr, crs_epsg, res_x, ncol, nrow, datatype, nodata, min, max, na_share, zero_share), n = 50)
cat("\nextent (unique):\n"); print(distinct(inv, xmin, xmax, ymin, ymax))

# --- guards ---------------------------------------------------------------------
stopifnot(nrow(inv) == 34, identical(sort(inv$year), YEARS))
stopifnot(all(inv$nlyr == 1))
stopifnot(length(unique(inv$crs_epsg)) == 1, unique(inv$crs_epsg) == "4326")
stopifnot(nrow(distinct(inv, res_x, res_y, ncol, nrow, xmin, xmax, ymin, ymax)) == 1)
cat("\nguards passed: 34 years 1992–2025, single CRS EPSG:4326, single grid\n")
