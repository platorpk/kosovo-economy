# ==============================================================================
# 08_threshold_test.R  (Phase 1b)
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Tests a display/analysis threshold against the post-2014 regional floor.
# For k in 0:4, every cell with value <= k is set to 0 in EVERY year
# 1992–2025, then:
#   a) share of lit (>0) land cells, 2012–2015, over two land masks:
#        window = all 14 ADM0 polygons clipped to 13–24°E, 39–47°N
#        wb6    = the six WB6 polygons only
#   b) the R/07 border-strip table (FLOOR_BOXES) after the threshold, plus the
#      WB-side minus other-side gap in share lit, per border and year
#   c) share of 1992–2013 lit cell-years (DMSP era) and of their summed light
#      that the threshold removes (window land and WB6)
#   d) country log change 2013 -> 14 after the threshold, next to the largest
#      absolute year-on-year change in 2001–2020 excluding the seam year 2014
# Why the floor exists (code, not data): downgrade_viirs.py in
#   tannerregan/world_nightlights @ bf1af16 one-hot encodes 'AOI Regions' as
#   ETR features (lines 241, 338) and rounds predictions to integers (294–295).
#   See DESIGN.md.
# Reads:  data/processed/wb_crop.tif, wb_adm0.gpkg, window_land_display.gpkg
# Writes: data/processed/threshold_lit_share.csv, threshold_border.csv,
#         threshold_dmsp_loss.csv, threshold_seam_change.csv,
#         sol_country_year_k.csv (sums for every k, every year)
# Run from the piece root:  Rscript R/08_threshold_test.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")

KS <- 0:4
s <- rast(file.path(PROC_DIR, "wb_crop.tif"))
stopifnot(nlyr(s) == 34, identical(names(s), paste0("y", YEARS)))
stopifnot(crs(s, describe = TRUE)$code == "4326")
M <- values(s)                                   # cells x 34, integer-valued
stopifnot(ncol(M) == 34, !anyNA(M), all(M == round(M)), min(M) >= 0)

adm0 <- st_read(file.path(PROC_DIR, "wb_adm0.gpkg"), quiet = TRUE)
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE)
stopifnot(nrow(adm0) == 7, nrow(land) == 14)
z  <- make_zone(adm0, s[[1]])
zv <- values(z$zone, mat = FALSE)
win_land <- !is.na(values(rasterize(vect(land), s[[1]], field = 1), mat = FALSE))
wb6_land <- !is.na(values(rasterize(vect(land[land$wb6, ]), s[[1]], field = 1), mat = FALSE))
cat("land cells: window", sum(win_land), " wb6", sum(wb6_land), "\n")
stopifnot(sum(wb6_land) > 0, sum(win_land) > sum(wb6_land))

col_of <- function(y) match(y, YEARS)
thr <- function(x, k) { x[x <= k] <- 0; x }

# --- a) share lit ---------------------------------------------------------------
lit_share <- tidyr::expand_grid(k = KS, year = 2012:2015, mask = c("window", "wb6")) |>
  rowwise() |>
  mutate(share_lit = {
    m <- if (mask == "window") win_land else wb6_land
    mean(M[m, col_of(year)] > k)
  }) |> ungroup()

# --- b) border strips -----------------------------------------------------------
cell_xy <- xyFromCell(s, seq_len(ncell(s)))
in_box <- function(b) cell_xy[, 1] >= b$xmin & cell_xy[, 1] <= b$xmax &
                      cell_xy[, 2] >= b$ymin & cell_xy[, 2] <= b$ymax
box_idx <- lapply(split(FLOOR_BOXES, FLOOR_BOXES$box), in_box)
stopifnot(all(vapply(box_idx, sum, 0) > 100))
border <- tidyr::expand_grid(FLOOR_BOXES |> select(box, border, wb_side), k = KS,
                             year = c(2013L, 2014L, 2015L, 2025L)) |>
  rowwise() |>
  mutate(share_lit = mean(M[box_idx[[box]], col_of(year)] > k)) |> ungroup()
border_gap <- border |>
  group_by(border, k, year) |>
  summarise(wb = share_lit[wb_side], other = share_lit[!wb_side], .groups = "drop") |>
  mutate(gap = wb - other)
stopifnot(nrow(border_gap) == 4 * length(KS) * 4)

# --- c) DMSP-era loss -----------------------------------------------------------
dm <- col_of(1992:2013)
dmsp_loss <- tidyr::expand_grid(k = KS, mask = c("window", "wb6")) |>
  rowwise() |>
  mutate(
    lit_cellyears  = { m <- if (mask == "window") win_land else wb6_land; sum(M[m, dm] > 0) },
    removed_cells  = { m <- if (mask == "window") win_land else wb6_land; x <- M[m, dm]; sum(x > 0 & x <= k) },
    total_light    = { m <- if (mask == "window") win_land else wb6_land; sum(as.numeric(M[m, dm])) },
    removed_light  = { m <- if (mask == "window") win_land else wb6_land; x <- M[m, dm]; sum(as.numeric(x[x <= k])) }
  ) |> ungroup() |>
  mutate(share_cells_removed = removed_cells / lit_cellyears,
         share_light_removed = removed_light / total_light)
stopifnot(all(dmsp_loss$share_cells_removed[dmsp_loss$k == 0] == 0),
          all(diff(dmsp_loss$share_light_removed[dmsp_loss$mask == "window"]) >= 0))

# --- d) country sums and the 2013 -> 14 change ------------------------------------
stopifnot(sum(!is.na(zv)) > 0)
sol_k <- lapply(KS, function(k) {
  Mk <- thr(M[!is.na(zv), ], k)
  agg <- rowsum(Mk, zv[!is.na(zv)])                     # zones x years
  tibble(zone = as.integer(rownames(agg))) |>
    bind_cols(as_tibble(agg, .name_repair = ~ paste0("y", YEARS))) |>
    pivot_longer(-zone, names_to = "year", values_to = "sol") |>
    mutate(year = as.integer(sub("y", "", year)), k = k)
}) |> bind_rows() |>
  left_join(z$key, by = "zone") |>
  left_join(tibble(zone = as.integer(names(table(zv))), cells = as.integer(table(zv))), by = "zone") |>
  select(k, iso, name, context_only, year, sol, cells) |> arrange(k, iso, year)
if (anyNA(sol_k$iso)) stop("zones without a country")
stopifnot(nrow(sol_k) == length(KS) * 7 * 34)
# k = 0 must reproduce 05_build_sol.R exactly
sol0 <- read_csv(file.path(PROC_DIR, "sol_country_year.csv"), show_col_types = FALSE)
chk  <- inner_join(sol_k |> filter(k == 0), sol0, by = c("iso", "year"), suffix = c("", "_05"))
stopifnot(nrow(chk) == 7 * 34, all(abs(chk$sol - chk$sol_05) < 1e-6))
write_csv(sol_k, file.path(PROC_DIR, "sol_country_year_k.csv"))

seam <- sol_k |> group_by(k, iso, name) |> arrange(year, .by_group = TRUE) |>
  mutate(dlog = log(sol) - log(lag(sol))) |>
  summarise(d_2014 = dlog[year == 2014],
            max_abs_other_2001_2020 = max(abs(dlog[year %in% 2001:2020 & year != 2014])),
            .groups = "drop") |>
  mutate(seam_is_largest = abs(d_2014) > max_abs_other_2001_2020)

write_csv(lit_share,  file.path(PROC_DIR, "threshold_lit_share.csv"))
write_csv(border |> left_join(border_gap, by = c("border", "k", "year")),
          file.path(PROC_DIR, "threshold_border.csv"))
write_csv(dmsp_loss,  file.path(PROC_DIR, "threshold_dmsp_loss.csv"))
write_csv(seam,       file.path(PROC_DIR, "threshold_seam_change.csv"))

# --- stdout ---------------------------------------------------------------------
options(width = 220); r3 <- \(x) round(x, 3)
cat("\n=== a) share of lit land cells ===\n")
print(lit_share |> mutate(share_lit = r3(share_lit)) |>
        pivot_wider(names_from = year, values_from = share_lit) |> arrange(mask, k), n = 20)
cat("\n=== b) border strips: share lit, WB side | other side, and gap ===\n")
print(border_gap |> mutate(cell = sprintf("%.2f|%.2f (%+.2f)", wb, other, gap)) |>
        select(border, k, year, cell) |> pivot_wider(names_from = year, values_from = cell) |>
        arrange(border, k), n = 30)
cat("\n=== b2) mean gap over the four borders ===\n")
print(border_gap |> group_by(k, year) |> summarise(mean_gap = r3(mean(gap)), .groups = "drop") |>
        pivot_wider(names_from = year, values_from = mean_gap))
cat("\n=== c) 1992–2013 lit cell-years and light removed ===\n")
print(dmsp_loss |> transmute(mask, k, share_cells_removed = r3(share_cells_removed),
                             share_light_removed = round(share_light_removed, 4)) |> arrange(mask, k))
cat("\n=== d) log change 2013 -> 14 by country ===\n")
print(seam |> mutate(d_2014 = r3(d_2014)) |> select(iso, k, d_2014) |>
        pivot_wider(names_from = k, values_from = d_2014, names_prefix = "k"))
cat("\nseam is the largest |yoy| 2001–2020 for:\n")
print(seam |> filter(seam_is_largest) |> select(k, iso) |> group_by(k) |>
        summarise(isos = paste(iso, collapse = " "), .groups = "drop"))
