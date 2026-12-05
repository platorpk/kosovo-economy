# ==============================================================================
# 14b_part2_jumps.R  Are the 2021 and 2025 changes shared with control countries
# outside the six, and which cells carry them? Per country and year, land cells:
# mean brightness, share of cells > 0, share of cells > 5, and the mean of dim
# cells (<= 2), as the raw product. ISO_DISP land is clipped to the window.
# Writes data/processed/part2_jumps.csv
# Run from the piece root:  Rscript R/14b_part2_jumps.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
s <- rast(file.path(RAW_DIR, "blackmarble", sprintf("VNP46A4_%d.tif", 2014:2025)))
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE); stopifnot(nrow(land) == 14)
land$zone <- seq_len(14); ord <- c(which(land$iso != "XKX"), which(land$iso == "XKX"))
zv <- values(rasterize(vect(land[ord, ]), s[[1]], field = "zone"), mat = FALSE)
o <- lapply(1:12, function(i) tibble(zone = zv, v = values(s[[i]], mat = FALSE)) |> filter(!is.na(zone), !is.na(v)) |> group_by(zone) |>
  summarise(mean = mean(v), lit = mean(v > 0), hi = mean(v > 5), sum_hi = sum(v[v > 5]), sum_lo = sum(v[v <= 5]), n = n(), .groups = "drop") |> mutate(year = 2013L + i)) |> bind_rows() |>
  left_join(st_drop_geometry(land)[, c("zone", "iso")], by = "zone") |> arrange(iso, year)
stopifnot(nrow(o) == 14 * 12, !anyNA(o$iso)); write_csv(o, file.path(PROC_DIR, "part2_jumps.csv"))
options(width = 250)
d <- o |> group_by(iso) |> mutate(dlog = log(mean) - log(lag(mean))) |> ungroup()
cat("dlog\n"); print(d |> filter(year > 2014) |> mutate(x = sprintf("%+.2f", dlog)) |> select(year, iso, x) |> pivot_wider(names_from = iso, values_from = x), n = 20)
cat("lit share\n"); print(o |> mutate(x = sprintf("%.2f", lit)) |> select(year, iso, x) |> pivot_wider(names_from = iso, values_from = x), n = 20)
cat("share of brightness gain from cells <= 5 vs > 5\n")
print(o |> group_by(iso) |> mutate(gl = sum_lo - lag(sum_lo), gh = sum_hi - lag(sum_hi)) |> filter(year %in% c(2021, 2025)) |> mutate(x = sprintf("lo%+.0f hi%+.0f", gl / n * 1000, gh / n * 1000)) |> ungroup() |> select(year, iso, x) |> pivot_wider(names_from = iso, values_from = x), width = 250)
