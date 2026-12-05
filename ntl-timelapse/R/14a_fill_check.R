# ==============================================================================
# 14a_fill_check.R  Fill, NaN and scale of NearNadir_Composite_Snow_Free in all
# CHECK: verification behind statements in DESIGN.md and README.md. Not needed to render the film.
# 48 VNP46A4 tiles (raw HDF5, full 10-degree tile) and how many fill cells fall
# inside the film window, land or sea. Writes data/processed/part2_fill_check.csv
# Run from the piece root:  Rscript R/14a_fill_check.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
f <- list.files(file.path(RAW_DIR, "blackmarble", "h5"), "[.]h5$", full.names = TRUE); stopifnot(length(f) == 48)
o <- lapply(f, function(x) {
  r <- rast(x)[["NearNadir_Composite_Snow_Free"]]; so <- unlist(scoff(r)); v <- values(r, mat = FALSE)
  w <- values(crop(r, ext(13, 24, 39, 47)), mat = FALSE)
  tibble(file = basename(x), scale = so[1], offset = so[2], na = sum(is.na(v)), nan = sum(is.nan(v)), neg = sum(v < 0, na.rm = TRUE),
         eq65535 = sum(v == 65535, na.rm = TRUE), max = max(v, na.rm = TRUE), na_window = sum(is.na(w)))
}) |> bind_rows(); write_csv(o, file.path(PROC_DIR, "part2_fill_check.csv"))
print(o |> summarise(across(c(na, nan, neg, eq65535, na_window), sum), scales = n_distinct(scale), s = scale[1], o = offset[1], offs = n_distinct(offset), max = max(max)), width = 200)
print(o |> filter(na > 0 | neg > 0), width = 200)
