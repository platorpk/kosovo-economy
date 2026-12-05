# ==============================================================================
# 14d_part2_bright_floor.R  Two diagnostics on the VNP46A4 yearly tifs (layer
# verified by 14c_). Land cells; neighbours are window-clipped; no area weighting.
# A) fixed set: cells with value > 5 nW/cm2/sr in 2014, sums over the same cells
#    in every year. The set is picked on 2014, so a 2014 spike is followed by a
#    fall on average, and light that appears in newly lit places is left out.
# B) uniform floor f = 0 (none), 0.5, 1, 2: values < f set to 0, all years alike;
#    no subtraction. "lit" = value >= f (f = 0: value > 0).
# Writes: part2_bright_yoy.csv, part2_floor.csv, part2_floor_removed.csv, part2_floor_lit.csv
# Run from the piece root:  Rscript R/14d_part2_bright_floor.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
Y <- 2014:2025; s <- rast(file.path(RAW_DIR, "blackmarble", sprintf("VNP46A4_%d.tif", Y)))
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE); stopifnot(nrow(land) == 14)
land$zone <- seq_len(14); ord <- c(which(land$iso != "XKX"), which(land$iso == "XKX"))
zv <- values(rasterize(vect(land[ord, ]), s[[1]], field = "zone"), mat = FALSE)
k <- which(!is.na(zv)); V <- values(s)[k, ]; iso <- land$iso[zv[k]]; stopifnot(!anyNA(V), !anyNA(iso), all(V >= 0))
agg <- function(M, keep = rep(TRUE, nrow(M))) rowsum(M[keep, , drop = FALSE], iso[keep])
long <- function(S, ...) as_tibble(`colnames<-`(S, Y), rownames = "iso") |> pivot_longer(-iso, names_to = "year", values_to = "sol") |> mutate(year = as.integer(year), ...) |>
  group_by(iso) |> arrange(year, .by_group = TRUE) |> mutate(dlog = log(sol) - log(lag(sol))) |> ungroup()
options(width = 250); tab <- function(d, i = "iso") d |> mutate(x = sprintf("%+.2f", dlog)) |> select(year, iso, x) |> pivot_wider(names_from = iso, values_from = x) |> print(n = 20)
# check against 14b_: no floor, all cells must reproduce its jumps
j <- read_csv(file.path(PROC_DIR, "part2_jumps.csv"), show_col_types = FALSE) |> group_by(iso) |> arrange(year, .by_group = TRUE) |> mutate(d0 = log(mean) - log(lag(mean))) |> ungroup()
a0 <- long(agg(V)) |> inner_join(j |> select(iso, year, d0), by = c("iso", "year")); stopifnot(nrow(a0) == 14 * 12, max(abs(a0$dlog - a0$d0), na.rm = TRUE) < 1e-9)
br <- V[, 1] > 5; A <- long(agg(V, br)); write_csv(A, file.path(PROC_DIR, "part2_bright_yoy.csv"))
cat("A) cells > 5 in 2014\n"); print(tibble(iso = iso, b = br, v = V[, 1]) |> group_by(iso) |> summarise(n = sum(b), share_cells = mean(b), share_light_2014 = sum(v[b]) / sum(v)))
tab(A |> filter(year > 2014))
FL <- c(0, 0.5, 1, 2)
B <- bind_rows(lapply(FL, function(f) long(agg(ifelse(V < f, 0, V)), floor = f))); write_csv(B, file.path(PROC_DIR, "part2_floor.csv"))
for (y in c(2021, 2025)) { cat("B) jump", y, "by floor\n"); B |> filter(year == y) |> mutate(x = sprintf("%+.2f", dlog)) |> select(floor, iso, x) |> pivot_wider(names_from = iso, values_from = x) |> print() }
R <- B |> filter(year == 2014) |> group_by(iso) |> mutate(removed = 1 - sol / sol[floor == 0]) |> ungroup() |> filter(floor > 0) |> select(iso, floor, removed); write_csv(R, file.path(PROC_DIR, "part2_floor_removed.csv"))
cat("share of 2014 light removed\n"); R |> mutate(x = sprintf("%.3f", removed)) |> select(-removed) |> pivot_wider(names_from = iso, values_from = x) |> print()
L <- bind_rows(lapply(FL, function(f) as_tibble(`colnames<-`(agg((if (f == 0) V > 0 else V >= f) * 1) / as.vector(table(iso)), Y), rownames = "iso") |> mutate(floor = f))); write_csv(L, file.path(PROC_DIR, "part2_floor_lit.csv"))
cat("share of cells lit, Kosova\n"); print(L |> filter(iso == "XKX") |> select(floor, `2014`, `2020`, `2021`, `2024`, `2025`))
cat("residual check: largest |dlog| year per country and floor\n")
B |> filter(!is.na(dlog)) |> group_by(floor, iso) |> slice_max(abs(dlog), n = 1) |> ungroup() |> mutate(x = sprintf("%d %+.2f", year, dlog)) |> select(floor, iso, x) |> pivot_wider(names_from = iso, values_from = x) |> print()
mp <- apply(V, 2, function(v) min(v[v > 0])); cat("smallest positive land value by year\n"); print(round(mp, 4))
cat("A) largest |dlog| year, fixed set\n"); print(A |> filter(!is.na(dlog)) |> group_by(iso) |> slice_max(abs(dlog), n = 1) |> ungroup() |> select(iso, year, dlog))
ctl <- c("ITA", "GRC", "AUT", "SVN", "HUN", "ROU", "BGR"); med <- function(d) median(d$dlog[d$iso %in% ctl])
cat("median of the seven controls (context Croatia excluded)\n")
for (y in c(2021, 2025)) cat(y, "all", sprintf("%+.2f", med(B |> filter(year == y, floor == 0))), "fixed", sprintf("%+.2f", med(A |> filter(year == y))), "floor1", sprintf("%+.2f", med(B |> filter(year == y, floor == 1))), "floor2", sprintf("%+.2f", med(B |> filter(year == y, floor == 2))), "\n")
