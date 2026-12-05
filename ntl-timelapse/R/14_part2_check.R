# ==============================================================================
# 14_part2_check.R  (Phase 1c/1d, Part 2)
# Country sums 2014-2025 from VNP46A4 (NearNadir_Composite_Snow_Free), year-on-
# year log changes, the largest change per country, difference maps for those
# year pairs, and per-year diagnostics that could explain a seam: DNB_Platform,
# quality flag, number of observations (land cells in the window).
# "Flag" = larger in |log change| than every other year for that country. Every
#   country has exactly one such year by construction, so the ratio to the second
#   largest is reported with it.
# Cells: 15 arc-second. Brightness = sum / valid cells (NA cells excluded);
#   no area weighting. Cells by centre, XKX wins overlap slivers (make_zone()).
# Reads:  data/raw/blackmarble/ (10_), wb_adm0.gpkg, window_land_display.gpkg
# Writes: data/processed/part2_sol.csv, part2_yoy.csv, part2_flags.csv,
#         part2_diagnostics.csv, panel_part2.csv, frame_scale_part2.json,
#         output/part2_diff_<y0>_<y1>.png
# Run from the piece root:  Rscript R/14_part2_check.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
BM <- file.path(RAW_DIR, "blackmarble"); Y2 <- 2014:2025
s <- rast(file.path(BM, sprintf("VNP46A4_%d.tif", Y2))); names(s) <- paste0("y", Y2)
stopifnot(nlyr(s) == 12, crs(s, describe = TRUE)$code == "4326")
adm0 <- st_read(file.path(PROC_DIR, "wb_adm0.gpkg"), quiet = TRUE)
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE)

# Orientation check: 2014 must line up with Part 1's 2013 (a flipped or shifted
# tile would not). Rank correlation of 30" cells in the window.
p13 <- rast(file.path(PROC_DIR, "wb_crop.tif"))[["y2013"]]
a <- values(resample(s[["y2014"]], p13, method = "average"), mat = FALSE); b <- values(p13, mat = FALSE)
ok <- !is.na(a) & (b > 0); rho <- cor(a[ok], b[ok], method = "spearman")
cat("orientation: Spearman 2014 (Black Marble) vs 2013 (bltcfix), lit cells =", round(rho, 3), "\n"); stopifnot(rho > 0.6)

z  <- make_zone(adm0, s[[1]]); zv <- values(z$zone, mat = FALSE)
lm <- !is.na(values(rasterize(vect(land), s[[1]], field = 1), mat = FALSE))
sol <- lapply(Y2, function(y) {
  v <- values(s[[paste0("y", y)]], mat = FALSE); stopifnot(all(v >= 0, na.rm = TRUE))
  tibble(zone = zv, v = v) |> filter(!is.na(zone)) |> group_by(zone) |>
    summarise(cells = n(), na_cells = sum(is.na(v)), sol = sum(v, na.rm = TRUE), .groups = "drop") |> mutate(year = y)
}) |> bind_rows() |> left_join(z$key, by = "zone") |> mutate(mean_cell = sol / (cells - na_cells)) |>
  select(iso, name, context_only, year, sol, cells, na_cells, mean_cell) |> arrange(iso, year)
stopifnot(nrow(sol) == 7 * 12, !anyNA(sol$iso)); write_csv(sol, file.path(PROC_DIR, "part2_sol.csv"))
write_csv(sol |> filter(iso %in% ISO_WB) |> select(iso, name, year, mean_cell), file.path(PROC_DIR, "panel_part2.csv"))
d <- sol |> group_by(iso) |> arrange(year, .by_group = TRUE) |> mutate(dlog = log(mean_cell) - log(lag(mean_cell))) |> ungroup() |> filter(!is.na(dlog))
write_csv(d |> select(iso, year, dlog), file.path(PROC_DIR, "part2_yoy.csv"))
fl <- d |> group_by(iso) |> arrange(desc(abs(dlog)), .by_group = TRUE) |>
  summarise(year = year[1], dlog = dlog[1], ratio_to_second = abs(dlog[1]) / abs(nth(d$dlog[d$iso == iso[1]][order(-abs(d$dlog[d$iso == iso[1]]))], 2)), .groups = "drop")
write_csv(fl, file.path(PROC_DIR, "part2_flags.csv"))

# diagnostics from the raw tiles, window land cells
H5 <- file.path(BM, "h5")
diag <- lapply(Y2, function(y) {
  x <- lapply(list.files(H5, sprintf("^VNP46A4[.]A%d001[.].*[.]h5$", y), full.names = TRUE), function(f) {
    r <- rast(f)[[c("DNB_Platform", "NearNadir_Composite_Snow_Free_Quality", "NearNadir_Composite_Snow_Free_Num")]]
    crop(r, ext(13, 24, 39, 47)) })
  m <- do.call(merge, x); l <- !is.na(values(rasterize(vect(land), m[[1]], field = 1), mat = FALSE))
  w <- values(m)[l, ]; pt <- table(w[, 1])
  tibble(year = y, platform = paste(names(pt), round(as.numeric(pt) / sum(pt), 3), sep = ":", collapse = " "),
         q_good = mean(w[, 2] == 0, na.rm = TRUE), q_poor = mean(w[, 2] == 1, na.rm = TRUE), q_gapfilled = mean(w[, 2] == 2, na.rm = TRUE),
         median_obs = median(w[, 3], na.rm = TRUE), zero_obs = mean(w[, 3] == 0, na.rm = TRUE))
}) |> bind_rows(); write_csv(diag, file.path(PROC_DIR, "part2_diagnostics.csv"))

lit <- values(s, mat = FALSE); lit <- lit[!is.na(lit) & lit > 0]; q <- unname(quantile(lit, 0.999))
write_json(list(upper_raw = q, upper = asinh(q), lit_cell_years = length(lit)), file.path(PROC_DIR, "frame_scale_part2.json"), auto_unbox = TRUE, digits = NA); rm(lit)

for (y1 in sort(unique(fl$year))) {
  dd <- asinh(s[[paste0("y", y1)]]) - asinh(s[[paste0("y", y1 - 1)]])
  png(file.path(OUT_DIR, sprintf("part2_diff_%d_%d.png", y1 - 1, y1)), 1600, 1300, res = 150)
  plot(aggregate(dd, 2, "mean", na.rm = TRUE), range = c(-1, 1), fill_range = TRUE, col = colorRampPalette(c(navy, "#FFFFFF", rust))(101), colNA = grey_na, main = sprintf("asinh(%d) - asinh(%d)", y1, y1 - 1))
  lines(vect(adm0), lwd = 0.6); dev.off()
}
options(width = 220); cat("cell size", res(s)[1], "\n")
print(d |> mutate(x = sprintf("%+.3f", dlog)) |> select(iso, year, x) |> pivot_wider(names_from = iso, values_from = x), n = 20)
print(fl); print(diag, width = 220)
print(sol |> group_by(iso) |> summarise(max_na = max(na_cells)))
cat("Part 2 scale upper:", q, "asinh", asinh(q), "\n")
