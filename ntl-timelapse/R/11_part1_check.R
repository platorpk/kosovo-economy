# ==============================================================================
# 11_part1_check.R  (Phase 1c)
# Part 1 (bltcfix, 1992-2013, k = 0): year-on-year log changes against changes of
# DMSP satellite and of the top-coding reference image; writes Part 1 panel data (no index).
# Satellite list: source_data_download.py @ bf1af16. CAUTION: it is the OLS list.
#   clean_dmsp.py builds its series from Harmonized_DN_NTL (Li et al. 2020),
#   whose own satellite choice per year is not verified here.
# Reference list: topcoding_correction.py unzip_rc_viirs(), lines 90-107.
# Jump rule (judgement): |log change| in the country's five largest of 21.
# Writes: data/processed/part1_yoy.csv, panel_part1.csv
# Run from the piece root:  Rscript R/11_part1_check.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
meta <- tibble(year = 1992:2013,
  sat = rep(c("F10","F12","F14","F15","F16","F18"), c(2, 3, 3, 4, 6, 4)),
  ref = rep(c("F12_1996","F12_1999","F12-F15_2000","F14-F15_2003","F14_2004","F16_2006","F16_2010","VIIRS_2013"), c(6, 2, 2, 2, 1, 4, 3, 2))) |>
  mutate(sat_change = coalesce(sat != lag(sat), FALSE), ref_change = coalesce(ref != lag(ref), FALSE))
s <- read_csv(file.path(PROC_DIR, "sol_country_year.csv"), show_col_types = FALSE) |> filter(year <= 2013)
stopifnot(nrow(s) == 7 * 22)
d <- s |> group_by(iso) |> arrange(year, .by_group = TRUE) |> mutate(dlog = log(sol) - log(lag(sol))) |>
  filter(!is.na(dlog)) |> mutate(jump = rank(-abs(dlog)) <= 5) |> ungroup() |> left_join(meta, by = "year")
stopifnot(nrow(d) == 7 * 21, !anyNA(d$sat))
write_csv(d, file.path(PROC_DIR, "part1_yoy.csv"))
# Panel: average brightness per grid cell (sum / cells), then a 3-year centred
# average (decision 2026-12-02; reason: 13_part1_controls.R). End years 1992 and
# 2013 average the two available years. Frames use the same rule.
pan <- s |> filter(iso %in% ISO_WB) |> mutate(mean_cell = sol / cells) |> group_by(iso) |> arrange(year, .by_group = TRUE) |>
  mutate(mean_cell_3y = vapply(year, function(y) mean(mean_cell[abs(year - y) <= 1]), 0)) |> ungroup() |>
  select(iso, name, year, mean_cell, mean_cell_3y)
stopifnot(nrow(pan) == 6 * 22, all(pan$mean_cell_3y > 0),
          with(filter(pan, iso == "XKX"), abs(mean_cell_3y[year == 2013] - mean(mean_cell[year >= 2012])) < 1e-9))
write_csv(pan, file.path(PROC_DIR, "panel_part1.csv"))
options(width = 200)
print(d |> mutate(x = paste0(sprintf("%+.2f", dlog), if_else(jump, "*", ""))) |>
  select(year, sat, sat_change, ref_change, iso, x) |> pivot_wider(names_from = iso, values_from = x), n = 30)
print(d |> mutate(any = sat_change | ref_change) |> group_by(any) |> summarise(cells = n(), years = n_distinct(year), jumps = sum(jump)))
print(d |> group_by(sat_change) |> summarise(cells = n(), jumps = sum(jump), mean_abs = mean(abs(dlog))))
print(d |> filter(iso %in% ISO_WB) |> group_by(year) |> summarise(jumps = sum(jump), up = sum(dlog > 0)), n = 30)
