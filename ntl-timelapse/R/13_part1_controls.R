# ==============================================================================
# 13_part1_controls.R  (Phase 1d)
# CHECK: verification behind statements in DESIGN.md and README.md. Not needed to render the film.
# Control check on Part 1 jumps: the rule of 11_part1_check.R (|log change| among
# the country's five largest of 21) for ITA, GRC, AUT, SVN, HUN, 1992-2013.
# FULL national territory, not the window: sums come from the global rasters,
#   because the window holds only slivers of AUT and parts of ITA and GRC.
#   Cells are assigned by centre. Polygons: geoBoundaries ADM0, unsimplified.
# Reads:  data/raw/bloomtopcode_fix/, data/raw/geoBoundaries-*, part1_yoy.csv
# Writes: data/processed/part1_controls_yoy.csv, part1_controls_summary.csv
# Run from the piece root:  Rscript R/13_part1_controls.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
CTRL <- c("ITA", "GRC", "AUT", "SVN", "HUN")
g <- lapply(CTRL, function(i) st_read(file.path(RAW_DIR, sprintf("geoBoundaries-%s-ADM0.geojson", i)), quiet = TRUE) |>
  transmute(iso = shapeGroup)) |> bind_rows()
stopifnot(identical(g$iso, CTRL))
v <- vect(g); v$zone <- seq_along(CTRL)
yf <- list_year_rasters() |> filter(year <= 2013); stopifnot(identical(yf$year, 1992:2013))
e <- ext(v); z <- NULL
sol <- lapply(seq_len(nrow(yf)), function(i) {
  r <- crop(rast(yf$file[i]), e, snap = "out")
  if (is.null(z)) z <<- rasterize(v, r, field = "zone")
  a <- zonal(r, z, "sum", na.rm = TRUE)
  tibble(iso = CTRL[a[[1]]], year = yf$year[i], sol = a[[2]])
}) |> bind_rows()
stopifnot(nrow(sol) == 5 * 22, !anyNA(sol$sol), all(sol$sol > 0))
d <- sol |> group_by(iso) |> arrange(year, .by_group = TRUE) |> mutate(dlog = log(sol) - log(lag(sol))) |>
  filter(!is.na(dlog)) |> mutate(jump = rank(-abs(dlog)) <= 5) |> ungroup()
stopifnot(nrow(d) == 5 * 21, all(tapply(d$jump, d$iso, sum) == 5))
write_csv(d, file.path(PROC_DIR, "part1_controls_yoy.csv"))
wb <- read_csv(file.path(PROC_DIR, "part1_yoy.csv"), show_col_types = FALSE) |> filter(iso %in% ISO_WB)
smry <- d |> group_by(year) |> summarise(ctrl_jump_up = sum(jump & dlog > 0), ctrl_jump_down = sum(jump & dlog < 0),
    ctrl_up = sum(dlog > 0), ctrl_median = median(dlog)) |>
  left_join(wb |> group_by(year) |> summarise(wb_jump_up = sum(jump & dlog > 0), wb_jump_down = sum(jump & dlog < 0),
    wb_up = sum(dlog > 0), wb_median = median(dlog)), by = "year")
stopifnot(nrow(smry) == 21, !anyNA(smry)); write_csv(smry, file.path(PROC_DIR, "part1_controls_summary.csv"))
options(width = 200)
print(d |> mutate(x = paste0(sprintf("%+.2f", dlog), if_else(jump, "*", ""))) |> select(year, iso, x) |> pivot_wider(names_from = iso, values_from = x), n = 30)
print(smry, n = 30)
