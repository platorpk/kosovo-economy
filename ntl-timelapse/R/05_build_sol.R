# ==============================================================================
# 05_build_sol.R
# Crops every year of bloomtopcode_fix to the Western Balkans window
# (13–24°E, 39–47°N), then sums lights per country per year, 1992–2025, over
# the geoBoundaries ADM0 polygons for XKX, ALB, SRB, MNE, MKD, BIH (+ HRV as
# context). Plots 2008–2016 to check for a step at the 2012/13 sensor seam.
# Reads:  data/raw/bloomtopcode_fix/, data/processed/wb_adm0.gpkg
# Writes: data/processed/wb_crop.tif           (34-layer crop, one layer/year)
#         data/processed/sol_country_year.csv  (sum of lights, lit cells, cells)
#         output/sol_2008_2016.png             (diagnostic chart, not a figure)
# Concept notes:
#  - "Sum of lights" = plain sum of cell values inside each polygon. No area
#    weighting: cells are ~0.6 km² at these latitudes and vary by <15% across
#    the window, and Phase 1 compares a country with itself across years.
#  - Cells are assigned to one country by rasterizing the ADM0 polygons on the
#    raster grid (cell-centre rule). geoBoundaries SRB and XKX polygons overlap
#    by ~17 km² of border slivers; a cell in an overlap goes to whichever
#    polygon is rasterized last (XKX, listed last below). Each cell is counted once.
# Run from the piece root:  Rscript R/05_build_sol.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")

yf <- list_year_rasters()
stopifnot(nrow(yf) == 34, identical(yf$year, YEARS))

crop_out <- file.path(PROC_DIR, "wb_crop.tif")
if (file.exists(crop_out)) {
  cat("crop already present:", crop_out, "\n")
} else {
  s <- rast(lapply(yf$file, function(f) crop(rast(f), WB_EXT, snap = "out")))
  names(s) <- paste0("y", yf$year)
  writeRaster(s, crop_out, overwrite = TRUE)
}
s <- rast(crop_out)
stopifnot(nlyr(s) == 34, identical(names(s), paste0("y", YEARS)))
stopifnot(crs(s, describe = TRUE)$code == "4326")
cat("crop:", ncol(s), "x", nrow(s), "cells, res", res(s)[1], "\n")

adm0 <- st_read(file.path(PROC_DIR, "wb_adm0.gpkg"), quiet = TRUE)
stopifnot(nrow(adm0) == 7)
# Rasterize order: XKX last so it wins any overlap sliver with SRB (see header)
ord  <- c("HRV", "BIH", "MNE", "ALB", "MKD", "SRB", "XKX")
adm0 <- adm0[match(ord, adm0$iso), ]
adm0$zone <- seq_len(nrow(adm0))
zone <- rasterize(vect(adm0), s[[1]], field = "zone")

# Sum, lit-cell count and total cell count per zone and year
sums  <- zonal(s, zone, fun = "sum", na.rm = TRUE)
lit   <- zonal(s > 0, zone, fun = "sum", na.rm = TRUE)
cells <- zonal(!is.na(s[[1]]) | is.na(s[[1]]), zone, fun = "sum")

long <- function(df, val) df |> pivot_longer(-zone, names_to = "year", values_to = val) |>
  mutate(year = as.integer(sub("^y", "", year)))
sol <- long(sums, "sol") |>
  left_join(long(lit, "lit_cells"), by = c("zone", "year")) |>
  left_join(st_drop_geometry(adm0) |> select(zone, iso, name, context_only), by = "zone") |>
  left_join(cells |> setNames(c("zone", "cells")), by = "zone") |>
  select(iso, name, context_only, year, sol, lit_cells, cells) |>
  arrange(iso, year)

unmatched <- sol |> filter(is.na(iso))
if (nrow(unmatched)) { print(unmatched); stop("zones without a country") }
stopifnot(nrow(sol) == 7 * 34)
na_sol <- sol |> filter(is.na(sol))
if (nrow(na_sol)) { print(na_sol); stop("NA sum of lights") }

write_csv(sol, file.path(PROC_DIR, "sol_country_year.csv"))

# --- step diagnostic at 2012/13 ----------------------------------------------
# Year-on-year log change; the 2012->13 change set against the distribution of
# all other year-on-year changes 2001–2020 in the same country (descriptive).
yoy <- sol |> group_by(iso, name) |> arrange(year, .by_group = TRUE) |>
  mutate(dlog = log(sol) - log(lag(sol))) |> ungroup()
step <- yoy |> filter(year %in% 2001:2020) |> group_by(iso, name) |>
  summarise(d_2013 = dlog[year == 2013],
            med_abs_other = median(abs(dlog[year != 2013])),
            max_abs_other = max(abs(dlog[year != 2013])),
            .groups = "drop") |>
  mutate(ratio_to_median = abs(d_2013) / med_abs_other,
         larger_than_all_others = abs(d_2013) > max_abs_other)
write_csv(step, file.path(PROC_DIR, "step_2012_2013.csv"))

# --- diagnostic chart 2008–2016, indexed 2008 = 100 -------------------------
library(showtext)
font_add_google("Source Sans 3", "ss3"); showtext_auto(); showtext_opts(dpi = 300)
pd <- sol |> filter(year %in% 2008:2016) |> group_by(iso) |>
  mutate(idx = 100 * sol / sol[year == 2008]) |> ungroup() |>
  mutate(name = factor(name, levels = unname(HOUSE_NAME)))
p <- ggplot(pd, aes(year, idx)) +
  annotate("rect", xmin = 2012.5 - 0.5, xmax = 2012.5 + 0.5, ymin = -Inf, ymax = Inf,
           fill = grey_na, alpha = 0.35) +
  geom_line(colour = navy, linewidth = 0.7) + geom_point(colour = navy, size = 1.4) +
  facet_wrap(~name, ncol = 4, scales = "free_y") +
  scale_x_continuous(breaks = seq(2008, 2016, 2)) +
  labs(title = "Sum of lights, 2008–2016 (index, 2008 = 100)",
       subtitle = "bloomtopcode_fix, summed over geoBoundaries ADM0. Grey band marks 2012–13.",
       x = NULL, y = NULL,
       caption = "Source: Chiovelli et al. (2026), Zenodo 20558766; geoBoundaries  |  Analysis: Plator Krasniqi") +
  theme_minimal(base_family = "ss3", base_size = 9) +
  theme(panel.grid.minor = element_blank(), panel.grid.major = element_line(colour = gridc),
        plot.title = element_text(colour = ink, face = "bold"),
        plot.subtitle = element_text(colour = subc), plot.caption = element_text(colour = subc),
        axis.text = element_text(colour = subc), strip.text = element_text(colour = ink, face = "bold"))
ggsave(file.path(OUT_DIR, "sol_2008_2016.png"), p, width = 2000 / 300, height = 1100 / 300,
       dpi = 300, bg = off)

# --- stdout --------------------------------------------------------------------
options(width = 200)
cat("\n--- sum of lights, 2008–2016 ---\n")
print(sol |> filter(year %in% 2008:2016) |> select(iso, year, sol) |>
        pivot_wider(names_from = iso, values_from = sol), n = 20)
cat("\n--- 2012->2013 year-on-year log change vs other years (2001–2020) ---\n")
print(step |> mutate(across(where(is.numeric), \(x) round(x, 3))))
