# ==============================================================================
# 09_style_frames.R  (Phase 1b)
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Renders single test frames in the final timelapse style (DESIGN.md), so the
# seam and the look can be judged. NOT the animation: no tweens, no video.
# Usage (from the piece root):
#   Rscript R/09_style_frames.R <k> <year> [<year> ...]
#   e.g. Rscript R/09_style_frames.R 1 2013 2014
# k is the threshold from 08_threshold_test.R (values <= k set to 0, every year).
# Reads:  data/processed/wb_crop.tif, window_land_display.gpkg,
#         sol_country_year_k.csv
# Writes: output/style_k<k>_<year>.png  (1080 x 1350; rendered at 2160 x 2700
#         and downscaled with magick, house rule §6)
# Display-only steps (never feed any number): 3x bilinear upsample, resample
#   to the pixel grid, Gaussian glow, WB6 dimming mask, land/sea base colours.
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
suppressWarnings(suppressMessages({ library(showtext); library(patchwork); library(magick) }))

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) >= 2)
K      <- as.integer(args[1])
FYEARS <- as.integer(args[-1])
stopifnot(K %in% 0:4, all(FYEARS %in% YEARS))

font_add_google("Source Sans 3", "ss3")
font_add_google("Source Sans 3", "ss3l", regular.wt = 300)
showtext_auto(); showtext_opts(dpi = 300)

# --- style constants (DESIGN.md §Style) ---------------------------------------
W2 <- 2160; H2 <- 2700                       # 2x render; final 1080 x 1350
MAP_H2 <- round(H2 * 0.75)                   # map: top 75 %
bg_navy  <- "#0A1020"                         # canvas + sea
land_col <- "#121B2F"                         # land, slightly lighter than sea
ramp_hex <- c("#000000", rust, "#F2A541", "#FFF6E5")   # black -> rust -> amber -> near-white
UPPER    <- asinh(123)                        # fixed scale 0..asinh(123) (06_, frame_scale.json)
DIM      <- 0.40                              # outside WB6, target
DIM_T    <- 0.60; DIM_C <- DIM / DIM_T         # hue-preserving split (see map_image)
GLOW     <- 0.35                              # glow strength (added to t before colouring)
GLOW_SIGMA_PX <- 7                            # at 2x render
UPSAMPLE <- 3
label_grey <- "#C9CED6"

# Map extent: 13–24°E, latitude span set so the map area's pixel aspect holds
# with a cos(43°) correction (equirectangular display).
LAT0 <- 43
x_rng <- c(13, 24)
y_half <- diff(x_rng) * cos(LAT0 * pi / 180) * (MAP_H2 / W2) / 2
y_rng <- c(LAT0 - y_half, LAT0 + y_half)
map_ext <- ext(x_rng[1], x_rng[2], y_rng[1], y_rng[2])
stopifnot(y_rng[1] >= 39, y_rng[2] <= 47)

s <- rast(file.path(PROC_DIR, "wb_crop.tif"))
stopifnot(nlyr(s) == 34, crs(s, describe = TRUE)$code == "4326")
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE)
stopifnot(nrow(land) == 14)

tmpl <- rast(map_ext, ncols = W2, nrows = MAP_H2, crs = "EPSG:4326")
land_m <- !is.na(as.matrix(rasterize(vect(land), tmpl, field = 1), wide = TRUE))
wb6_m  <- !is.na(as.matrix(rasterize(vect(land[land$wb6, ]), tmpl, field = 1), wide = TRUE))

ramp <- colorRamp(ramp_hex, space = "Lab")
hex_rgb <- function(h) as.numeric(col2rgb(h)) / 255

map_image <- function(yr) {
  r <- s[[paste0("y", yr)]]
  r <- crop(r, map_ext, snap = "out")
  r <- ifel(r <= K, 0, r)                                      # threshold rule
  t <- clamp(asinh(r) / UPPER, 0, 1)                           # fixed scale
  t <- disagg(t, fact = UPSAMPLE, method = "bilinear")         # display upsample
  t <- resample(t, tmpl, method = "bilinear")
  tm <- as.matrix(t, wide = TRUE); tm[is.na(tm)] <- 0
  # Gaussian glow via magick on a 16-bit greyscale image
  gi <- image_read(as.raster(tm)) |> image_convert(colorspace = "gray")
  gb <- image_blur(gi, radius = 0, sigma = GLOW_SIGMA_PX)
  gm <- as.integer(image_data(gb, channels = "gray"))[, , 1] / 255
  gm <- matrix(gm, nrow = nrow(tm), ncol = ncol(tm))
  td <- pmin(tm + GLOW * gm, 1)
  # Outside WB6: dim to ~40 % without greying the near-white end. Plain
  # rgb * 0.4 turns near-white into grey, so intensity is scaled before the
  # ramp (DIM_T) and the colour after it (DIM_C); DIM_T * DIM_C ~ DIM.
  inside <- as.vector(wb6_m)
  tv <- as.vector(td)
  L <- matrix(0, nrow = length(tv), ncol = 3)
  L[inside, ]  <- ramp(tv[inside]) / 255
  L[!inside, ] <- ramp(tv[!inside] * DIM_T) / 255 * DIM_C
  base <- t(ifelse(matrix(as.vector(land_m), ncol = 1)[, rep(1, 3)],
                   matrix(hex_rgb(land_col), nrow = length(td), ncol = 3, byrow = TRUE),
                   matrix(hex_rgb(bg_navy),  nrow = length(td), ncol = 3, byrow = TRUE)))
  out <- 1 - (1 - t(base)) * (1 - L)                           # screen blend
  arr <- array(out, dim = c(nrow(tm), ncol(tm), 3))
  as.raster(arr)
}

# --- panel data: mean brightness per cell, WB6 only, at threshold K ---------
sol_k <- read_csv(file.path(PROC_DIR, "sol_country_year_k.csv"), show_col_types = FALSE) |>
  filter(k == K, iso %in% ISO_WB) |>
  mutate(mean_cell = sol / cells, era = if_else(year <= 2013, "DMSP", "VIIRS"),
         is_xkx = iso == "XKX")
stopifnot(nrow(sol_k) == 6 * 34, all(sol_k$mean_cell > 0))

borders_df <- function() {
  b <- st_cast(st_boundary(st_geometry(land)), "MULTILINESTRING")
  co <- as.data.frame(st_coordinates(b))
  lcols <- grep("^L[0-9]$", names(co), value = TRUE)
  co$grp <- interaction(co[lcols], drop = TRUE)
  co
}
bdf <- borders_df()

labels_df <- tibble::tribble(        # hand-placed display positions, house names
  ~name,                      ~x,    ~y,
  "Serbia",                   20.75, 44.15,
  "Kosova",                   20.55, 42.30,
  "Albania",                  19.95, 40.85,
  "North Macedonia",          21.70, 41.55,
  "Montenegro",               19.20, 42.85,
  "Bosnia and\nHerzegovina",  17.75, 44.25)

frame <- function(yr) {
  img <- map_image(yr)
  pm <- ggplot() +
    annotation_raster(img, x_rng[1], x_rng[2], y_rng[1], y_rng[2], interpolate = TRUE) +
    geom_path(data = bdf, aes(X, Y, group = grp), colour = "white", alpha = 0.15, linewidth = 0.18) +
    # faint dark under-print (offset copies) keeps labels legible over lights
    geom_text(data = tidyr::crossing(labels_df, dx = c(-0.012, 0.012), dy = c(-0.01, 0.01)),
              aes(x + dx, y + dy, label = name), family = "ss3", fontface = "bold",
              colour = bg_navy, alpha = 0.55, size = 3.1, lineheight = 0.9) +
    geom_text(data = labels_df, aes(x, y, label = name), family = "ss3", fontface = "bold",
              colour = label_grey, alpha = 0.9, size = 3.1, lineheight = 0.9) +
    annotate("text", x = x_rng[1] + 0.25, y = y_rng[1] + 0.2, label = yr, hjust = 0, vjust = 0,
             family = "ss3l", colour = "#E8EAEE", size = 17) +
    scale_x_continuous(limits = x_rng, expand = c(0, 0)) +
    scale_y_continuous(limits = y_rng, expand = c(0, 0)) +
    coord_fixed(ratio = 1 / cos(LAT0 * pi / 180)) +
    theme_void(base_family = "ss3") +
    theme(plot.background = element_rect(fill = bg_navy, colour = NA),
          plot.margin = margin(0, 0, 0, 0))

  cur <- sol_k |> filter(year == yr)
  pp <- ggplot(sol_k, aes(year, mean_cell, group = interaction(iso, era))) +
    geom_vline(xintercept = 2013.5, colour = "#5C636B", linewidth = 0.25, linetype = "22") +
    annotate("text", x = 2013.5, y = Inf, label = "satellite change", vjust = 1.4, hjust = 0.5,
             family = "ss3", colour = "#8A919A", size = 2.1) +
    geom_line(data = ~ filter(.x, !is_xkx), colour = "#6B7280", alpha = 0.7, linewidth = 0.45) +
    geom_line(data = ~ filter(.x, is_xkx), colour = rust, linewidth = 0.8) +
    geom_vline(xintercept = yr, colour = "#E8EAEE", alpha = 0.6, linewidth = 0.3) +
    geom_point(data = filter(cur, !is_xkx), colour = "#9AA1AB", size = 1.1) +
    geom_point(data = filter(cur, is_xkx), colour = rust, size = 1.8) +
    annotate("text", x = 2025.6, y = sol_k$mean_cell[sol_k$is_xkx & sol_k$year == 2025],
             label = "Kosova", hjust = 0, family = "ss3", colour = rust, size = 2.6) +
    scale_y_log10() +
    scale_x_continuous(breaks = c(1992, 2000, 2010, 2020, 2025), limits = c(1992, 2029),
                       expand = c(0.01, 0)) +
    labs(x = NULL, y = NULL,
         subtitle = "Average night-light brightness per land cell (about 0.6 km²), log scale. Western Balkan six; Kosova highlighted.",
         caption = "Source: Chiovelli, Michalopoulos, Papaioannou & Regan (2026), harmonised night lights; geoBoundaries  |  Analysis: Plator Krasniqi") +
    theme_minimal(base_family = "ss3", base_size = 7) +
    theme(plot.background = element_rect(fill = bg_navy, colour = NA),
          panel.grid = element_blank(),
          axis.text.y = element_blank(),
          axis.text.x = element_text(colour = "#8A919A", size = 6.5),
          plot.subtitle = element_text(colour = "#AEB4BC", size = 6.5, margin = margin(b = 4)),
          plot.caption = element_text(colour = "#6F7680", size = 5, hjust = 0),
          plot.margin = margin(10, 30, 12, 30))

  # Map and panel rendered at exact pixel sizes and stacked, so the map fills
  # the top 75 % edge to edge (its extent was solved for this aspect above).
  f_map <- file.path(tempdir(), sprintf("style_k%d_%d_map.png", K, yr))
  f_pan <- file.path(tempdir(), sprintf("style_k%d_%d_pan.png", K, yr))
  ggsave(f_map, pm, width = W2 / 300, height = MAP_H2 / 300, dpi = 300, bg = bg_navy)
  ggsave(f_pan, pp, width = W2 / 300, height = (H2 - MAP_H2) / 300, dpi = 300, bg = bg_navy)
  both <- image_append(c(image_read(f_map), image_read(f_pan)), stack = TRUE)
  stopifnot(image_info(both)$width == W2, image_info(both)$height == H2)
  fin <- both |> image_resize("1080x1350!", filter = "Lanczos")
  out <- file.path(OUT_DIR, sprintf("style_k%d_%d.png", K, yr))
  image_write(fin, out)
  info <- image_info(fin)
  stopifnot(info$width == 1080, info$height == 1350)
  cat("wrote", out, "\n")
}

for (yr in FYEARS) frame(yr)
cat(sprintf("k = %d | map extent lon %.2f–%.2f, lat %.3f–%.3f | scale 0..asinh(123) = %.3f\n",
            K, x_rng[1], x_rng[2], y_rng[1], y_rng[2], UPPER))
