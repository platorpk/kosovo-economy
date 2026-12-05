# ==============================================================================
# 07_floor_check.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Diagnostic added after the 2014 test frame showed a lit "floor" that seems to
# stop at some national borders. Compares the share of cells > 0 in small rural
# boxes on either side of four borders (SRB|ROU, SRB|HUN, MKD|BGR, ALB|GRC),
# for 2013 (last year with the 2000 cap), 2014 (first year without it) and 2025.
# Boxes sit ~0.3° from the border line; they are hand-placed, not drawn from
# polygons, so they show the pattern but do not measure it.
# Reads:  data/processed/wb_crop.tif
# Writes: data/processed/floor_check.csv
# Run from the piece root:  Rscript R/07_floor_check.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")

s <- rast(file.path(PROC_DIR, "wb_crop.tif"))
stopifnot(nlyr(s) == 34, crs(s, describe = TRUE)$code == "4326")

boxes <- FLOOR_BOXES   # defined in 01_functions.R

res_tbl <- tidyr::expand_grid(boxes, year = c(2013L, 2014L, 2025L)) |>
  rowwise() |>
  mutate(v = list(values(crop(s[[paste0("y", year)]], ext(xmin, xmax, ymin, ymax)), mat = FALSE)),
         cells = length(v), share_lit = mean(v > 0), median = median(v)) |>
  ungroup() |> select(border, box, year, cells, share_lit, median)
stopifnot(nrow(res_tbl) == 24, all(res_tbl$cells > 0))
write_csv(res_tbl, file.path(PROC_DIR, "floor_check.csv"))

options(width = 200)
print(res_tbl |> select(border, box, year, share_lit) |>
        pivot_wider(names_from = year, values_from = share_lit, names_prefix = "lit_") |>
        mutate(across(starts_with("lit_"), \(x) round(x, 3))))
