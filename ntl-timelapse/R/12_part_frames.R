# ==============================================================================
# 12_part_frames.R  (Phase 1c/1d)
# In the film pipeline for one output: data/processed/frame_scale_part1.json (the Part 1 colour limit),
# read by 15_ and 16_. Its test frames are a record only.
# Test frames: Part 1 (2013, bltcfix, k = 0) and Part 2 (2014, 2025, Black Marble
# VNP46A4, annual composites), and the seam title card. Part 1 frames and panel
# are 3-year centred averages; Part 2 is annual, own scale (14_).
# Dimming outside the WB6 (decision: cool ramp with intensity x 0.4, variant d):
#   a) warm ramp, intensity x 0.25 (comparison)
#   d) cool ramp navy -> pale blue-grey, intensity x 0.4 before the ramp
# 3-year centred average of raw values (end years: the two available), then asinh.
#   Scale limit: 99.9th percentile of SMOOTHED lit cells, 1992-2013,
#   pooled over the window.
# Reads:  VNP46A4_<y>.tif, panel_part2.csv, frame_scale_part2.json (Part 2), wb_crop.tif, window_land_display.gpkg, panel_part1.csv
# Writes: output/part1_2013_{a,d}.png, part2_2014_d.png, part2_2025_d.png, part1_2013_dimming_ad.png, part_seam_card.png,
#         data/processed/frame_scale_part1.json
# Run from the piece root:  Rscript R/12_part_frames.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
suppressWarnings(suppressMessages({ library(showtext); library(patchwork); library(magick) }))

K <- 0L

font_add_google("Source Sans 3", "ss3")
font_add_google("Source Sans 3", "ss3l", regular.wt = 300)
showtext_auto(); showtext_opts(dpi = 300)

# --- style constants (DESIGN.md §Style) ---------------------------------------
W2 <- 2160; H2 <- 2700                       # 2x render; final 1080 x 1350
MAP_H2 <- round(H2 * 0.75)                   # map: top 75 %
bg_navy  <- "#0A1020"                         # canvas + sea
land_col <- "#121B2F"                         # land, slightly lighter than sea
ramp_hex <- c("#000000", rust, "#F2A541", "#FFF6E5")   # black -> rust -> amber -> near-white
COOL <- colorRamp(c("#0A1020", "#24344F", "#5F7590", "#B9C7D6"), space = "Lab")   # variant d
GLOW     <- 0.35                              # glow strength (added to t before colouring)
GLOW_SIGMA_PX <- 7                            # at 2x render
UPSAMPLE <- 3                                 # Part 1 (30 arc-sec); Part 2 (15 arc-sec) uses 2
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
smooth_years <- function(y) intersect((y - 1):(y + 1), 1992:2013)
stopifnot(identical(smooth_years(1992), 1992:1993), identical(smooth_years(2013), 2012:2013), identical(smooth_years(1994), 1993:1995))
lit1 <- unlist(lapply(1992:2013, function(y) { v <- values(mean(s[[paste0("y", smooth_years(y))]]), mat = FALSE); v[v > 0] }))
Q999  <- unname(quantile(lit1, 0.999)); UPPER <- asinh(Q999)
write_json(list(upper_raw = Q999, upper = UPPER, lit_cell_years = length(lit1)),
           file.path(PROC_DIR, "frame_scale_part1.json"), auto_unbox = TRUE, digits = NA)
rm(lit1)
UPPER2 <- fromJSON(file.path(PROC_DIR, "frame_scale_part2.json"))$upper; stopifnot(is.finite(UPPER2), UPPER2 > 0)
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE)
stopifnot(nrow(land) == 14)

tmpl <- rast(map_ext, ncols = W2, nrows = MAP_H2, crs = "EPSG:4326")
land_m <- !is.na(as.matrix(rasterize(vect(land), tmpl, field = 1), wide = TRUE))
wb6_m  <- !is.na(as.matrix(rasterize(vect(land[land$wb6, ]), tmpl, field = 1), wide = TRUE))

ramp <- colorRamp(ramp_hex, space = "Lab")
hex_rgb <- function(h) as.numeric(col2rgb(h)) / 255

map_image <- function(yr, variant) {
  p2 <- yr >= 2014
  r <- if (p2) rast(file.path(RAW_DIR, "blackmarble", sprintf("VNP46A4_%d.tif", yr))) else mean(s[[paste0("y", smooth_years(yr))]])
  r <- crop(r, map_ext, snap = "out")
  r <- ifel(r <= K, 0, r)                                      # threshold rule
  t <- clamp(asinh(r) / (if (p2) UPPER2 else UPPER), 0, 1)                           # fixed scale
  t <- disagg(t, fact = if (p2) 2 else UPSAMPLE, method = "bilinear")         # display upsample
  t <- resample(t, tmpl, method = "bilinear")
  tm <- as.matrix(t, wide = TRUE); tm[is.na(tm)] <- 0
  # Gaussian glow via magick on a 16-bit greyscale image
  gi <- image_read(as.raster(tm)) |> image_convert(colorspace = "gray")
  gb <- image_blur(gi, radius = 0, sigma = GLOW_SIGMA_PX)
  gm <- as.integer(image_data(gb, channels = "gray"))[, , 1] / 255
  gm <- matrix(gm, nrow = nrow(tm), ncol = ncol(tm))
  td <- pmin(tm + GLOW * gm, 1)
  inside <- as.vector(wb6_m)
  v <- as.vector(td)
  L <- matrix(0, length(v), 3); L[inside, ] <- ramp(v[inside]) / 255
  L[!inside, ] <- switch(variant, a = ramp(v[!inside] * 0.25), d = COOL(v[!inside] * 0.4)) / 255
  if (variant == "d") L[!inside, ] <- pmax(L[!inside, ] - rep(hex_rgb("#0A1020"), each = sum(!inside)), 0)  # 0 light adds nothing
  base <- t(ifelse(matrix(as.vector(land_m), ncol = 1)[, rep(1, 3)],
                   matrix(hex_rgb(land_col), nrow = length(td), ncol = 3, byrow = TRUE),
                   matrix(hex_rgb(bg_navy),  nrow = length(td), ncol = 3, byrow = TRUE)))
  out <- 1 - (1 - t(base)) * (1 - L)                           # screen blend
  arr <- array(out, dim = c(nrow(tm), ncol(tm), 3))
  as.raster(arr)
}

# --- panel data: Part 1 mean brightness, from 11_part1_check.R -----------
idx <- read_csv(file.path(PROC_DIR, "panel_part1.csv"), show_col_types = FALSE) |> mutate(is_xkx = iso == "XKX")
stopifnot(nrow(idx) == 6 * 22, max(idx$year) == 2013)
idx2 <- read_csv(file.path(PROC_DIR, "panel_part2.csv"), show_col_types = FALSE) |> mutate(is_xkx = iso == "XKX")
stopifnot(nrow(idx2) == 6 * 12, min(idx2$year) == 2014, max(idx2$year) == 2025)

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
  "Bosnia and
Herzegovina",  17.75, 44.25)

frame <- function(yr, variant) {
  img <- map_image(yr, variant)
  yl <- smooth_years(yr)
  avg_lab <- if (yr >= 2014) "annual composite" else sprintf(if (length(yl) == 3) "average of %d%s%d" else "%d%s%d", min(yl), intToUtf8(8211), max(yl))
  pm <- ggplot() +
    annotation_raster(img, x_rng[1], x_rng[2], y_rng[1], y_rng[2], interpolate = TRUE) +
    geom_path(data = bdf, aes(X, Y, group = grp), colour = "white", alpha = 0.15, linewidth = 0.18) +
    # faint dark under-print (offset copies) keeps labels legible over lights
    geom_text(data = tidyr::crossing(labels_df, dx = c(-0.012, 0.012), dy = c(-0.01, 0.01)),
              aes(x + dx, y + dy, label = name), family = "ss3", fontface = "bold",
              colour = bg_navy, alpha = 0.55, size = 3.1, lineheight = 0.9) +
    geom_text(data = labels_df, aes(x, y, label = name), family = "ss3", fontface = "bold",
              colour = label_grey, alpha = 0.9, size = 3.1, lineheight = 0.9) +
    annotate("text", x = x_rng[1] + 0.29, y = y_rng[1] + 0.06, label = avg_lab, hjust = 0, vjust = 0,
             family = "ss3", colour = "#AEB4BC", size = 3) +
    annotate("text", x = x_rng[1] + 0.25, y = y_rng[1] + 0.3, label = yr, hjust = 0, vjust = 0,
             family = "ss3l", colour = "#E8EAEE", size = 17) +
    scale_x_continuous(limits = x_rng, expand = c(0, 0)) +
    scale_y_continuous(limits = y_rng, expand = c(0, 0)) +
    coord_fixed(ratio = 1 / cos(LAT0 * pi / 180)) +
    theme_void(base_family = "ss3") +
    theme(plot.background = element_rect(fill = bg_navy, colour = NA),
          plot.margin = margin(0, 0, 0, 0))

  base_t <- theme_minimal(base_family = "ss3", base_size = 7) +
    theme(plot.background = element_rect(fill = bg_navy, colour = NA), panel.grid = element_blank(),
          axis.text = element_text(colour = "#8A919A", size = 6), axis.text.y = element_blank(), axis.title.y = element_text(colour = "#8A919A", size = 6, angle = 90), plot.title = element_text(colour = "#AEB4BC", size = 6.5),
          plot.margin = margin(6, 16, 4, 16))
  p1 <- ggplot(idx, aes(year, mean_cell_3y, group = iso)) +
    geom_line(data = ~ filter(.x, !is_xkx), colour = "#6B7280", linewidth = 0.45) +
    geom_line(data = ~ filter(.x, is_xkx), colour = rust, linewidth = 0.8) +
    (if (yr %in% idx$year) list(geom_vline(xintercept = yr, colour = "#E8EAEE", alpha = 0.6, linewidth = 0.3),
      geom_point(data = filter(idx, year == yr, !is_xkx), colour = "#9AA1AB", size = 1.1),
      geom_point(data = filter(idx, year == yr, is_xkx), colour = rust, size = 1.8))) +
    scale_y_log10() + scale_x_continuous(breaks = c(1992, 2000, 2013), expand = c(0.02, 0)) +
    labs(x = NULL, y = "log scale", title = "Brightness per grid cell. 3-year centred average (2-year at ends).") + base_t
  p2 <- ggplot(idx2, aes(year, mean_cell, group = iso)) +
    geom_line(data = ~ filter(.x, !is_xkx), colour = "#6B7280", linewidth = 0.45) +
    geom_line(data = ~ filter(.x, is_xkx), colour = rust, linewidth = 0.8) +
    (if (yr %in% idx2$year) list(geom_vline(xintercept = yr, colour = "#E8EAEE", alpha = 0.6, linewidth = 0.3),
      geom_point(data = filter(idx2, year == yr, !is_xkx), colour = "#9AA1AB", size = 1.1),
      geom_point(data = filter(idx2, year == yr, is_xkx), colour = rust, size = 1.8))) +
    scale_y_log10() + scale_x_continuous(breaks = c(2014, 2020, 2025), expand = c(0.02, 0)) +
    labs(x = NULL, y = "log scale", title = "Different satellite, own scale. Annual.") + base_t
  pp <- (p1 | (plot_spacer() + theme(plot.background = element_rect(fill = bg_navy, colour = NA))) | p2) + plot_layout(widths = c(22, 2, 12)) +
    plot_annotation(caption = "Source: Chiovelli, Michalopoulos, Papaioannou & Regan (2026), harmonised night lights; NASA Black Marble VNP46A4; geoBoundaries  |  Analysis: Plator Krasniqi",
      theme = theme(plot.background = element_rect(fill = bg_navy, colour = NA), plot.caption = element_text(colour = "#6F7680", size = 5, hjust = 0, family = "ss3")))

  # Map and panel rendered at exact pixel sizes and stacked, so the map fills
  # the top 75 % edge to edge (its extent was solved for this aspect above).
  f_map <- file.path(tempdir(), sprintf("p1_%d_%s_map.png", yr, variant))
  f_pan <- file.path(tempdir(), sprintf("p1_%d_%s_pan.png", yr, variant))
  ggsave(f_map, pm, width = W2 / 300, height = MAP_H2 / 300, dpi = 300, bg = bg_navy)
  ggsave(f_pan, pp, width = W2 / 300, height = (H2 - MAP_H2) / 300, dpi = 300, bg = bg_navy)
  both <- image_append(c(image_read(f_map), image_read(f_pan)), stack = TRUE)
  stopifnot(image_info(both)$width == W2, image_info(both)$height == H2)
  fin <- both |> image_resize("1080x1350!", filter = "Lanczos")
  out <- file.path(OUT_DIR, sprintf("part%d_%d_%s.png", if (yr >= 2014) 2 else 1, yr, variant))
  image_write(fin, out)
  info <- image_info(fin)
  stopifnot(info$width == 1080, info$height == 1350)
  cat("wrote", out, "
")
}

for (v in c("a", "d")) frame(2013L, v)   # (d) accepted 2026-12-03; (a) kept for the record
for (y in c(2014L, 2025L)) frame(y, "d")
image_write(image_append(do.call(c, lapply(c("a", "d"), function(v) image_read(file.path(OUT_DIR, sprintf("part1_2013_%s.png", v))) |> image_crop("1080x1012+0+0")))), file.path(OUT_DIR, "part1_2013_dimming_ad.png"))
cat("Part 1 scale: 99.9th pct =", Q999, " asinh =", UPPER, "
")

# --- seam title card mock-up (wording is a placeholder for the author) -------
card <- ggplot() +
  annotate("text", x = 0, y = 0.10, label = "2014", family = "ss3l", colour = "#E8EAEE", size = 26) +
  annotate("text", x = 0, y = -0.07, label = "A different satellite, a different scale.", family = "ss3", colour = "#E8EAEE", size = 5) +
  annotate("text", x = 0, y = -0.16, label = "Brightness before and after this point
cannot be compared.", family = "ss3",
           colour = "#AEB4BC", size = 4, lineheight = 1) +
  xlim(-1, 1) + ylim(-0.6, 0.6) + theme_void() + theme(plot.background = element_rect(fill = bg_navy, colour = NA))
f <- file.path(tempdir(), "card.png")
ggsave(f, card, width = W2 / 300, height = H2 / 300, dpi = 300, bg = bg_navy)
image_write(image_resize(image_read(f), "1080x1350!", filter = "Lanczos"), file.path(OUT_DIR, "part_seam_card.png"))

