# ==============================================================================
# 16_cover_seam.R
# A) Cover stills, 1080 x 1350, map only (no panel, no numbers except the years in
#    the title): the 2013 map (2012-2013 average, Part 1 limit) and the 2025 map
#    (annual composite, Part 2 limit). Extent narrowed to 39-47N, the data window.
# B) Seam test: 2013 | 2014 maps side by side with (1) the current Part 2 limit and
#    (2) a limit at which the share of land pixels above mid-ramp in 2014 equals
#    2013's. Measured on display pixels of all land in the film map (all 14
#    countries), on asinh(value) / limit > 0.5, before glow and dimming. A test,
#    not adopted: frame_scale_part2.json is not changed.
# Draft 5: the cover carries the label of the frame shown, "2012-2013" (the 2013 Part 1 frame is the
# 2012-2013 average), above the title, small, gold semibold like the film year label (2026-12-05).
# Draft 3: the cover is the 2013 map; the seam test was decided on draft 2 and runs only
# with the argument "seam" (it would redraw its images in the draft 3 style).
# Writes: output/ntl_cover_2013.png, output/seam_test_{current,matched}.png,
#         data/processed/seam_limit_test.csv
# Run from the piece root:  Rscript R/16_cover_seam.R
# ==============================================================================
options(ntl.lib = TRUE)
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/15_animation.R")
if (identical(commandArgs(TRUE), "seam")) {
tonly <- function(yr, up) {   # display-pixel t, no glow
  r <- if (yr >= 2014) rast(file.path(RAW_DIR, "blackmarble", sprintf("VNP46A4_%d.tif", yr))) else mean(s1[[paste0("y", smooth_years(yr))]])
  t <- clamp(asinh(crop(r, map_ext, snap = "out")) / up, 0, 1)
  v <- bytes(resample(disagg(t, if (yr >= 2014) 2 else 3, method = "bilinear"), tmpl, method = "bilinear")); v[is.na(v)] <- 0; v }
sh <- function(v, m) mean(v[m] > 0.5)
v13 <- tonly(2013, UP1); target <- sh(v13, land_m)
u <- uniroot(function(u) sh(tonly(2014, u), land_m) - target, c(.8, UP2), tol = 1e-4)$root
o <- bind_rows(lapply(list(c("2013", UP1), c("2014 current", UP2), c("2014 matched", u), c("2025 current", UP2), c("2025 matched", u)), function(z) { v <- tonly(as.integer(substr(z[1], 1, 4)), as.numeric(z[2]))
  tibble(frame = z[1], limit_asinh = as.numeric(z[2]), limit_nw = sinh(as.numeric(z[2])), share_land = sh(v, land_m), share_wb6 = sh(v, wb6_m), share_clipped_land = mean(v[land_m] >= 1 - 1e-9)) }))
stopifnot(abs(o$share_land[3] - target) < 5e-4); write_csv(o, file.path(PROC_DIR, "seam_limit_test.csv")); print(as.data.frame(o))
still <- function(y, cap) image_annotate(image_resize(image_composite(image_composite(map_img(y), lines_o), year_o(y)), "1080x1012!", filter = "Lanczos"), cap, size = 26, color = "white", gravity = "northwest", location = "+24+18")
pair <- function(name, cap) image_write(image_append(c(still(2013, "Part 1 limit"), still(2014, cap))), file.path(OUT_DIR, name), format = "png")
pair("seam_test_current.png", sprintf("Part 2 limit: current (%.1f nW)", sinh(UP2)))
UP2_keep <- UP2; UP2 <- u; cache <- list(); pair("seam_test_matched.png", sprintf("Part 2 limit: matched to 2013 (%.1f nW)", sinh(u))); UP2 <- UP2_keep
}
# --- covers: new geometry, same functions -------------------------------------
cache <- list(); MAP_H2 <- H2; y_rng <- c(39.02, 46.98); LAT0 <- 43
xs <- diff(y_rng) * W2 / MAP_H2 / cos(LAT0 * pi / 180); x_rng <- 19.2 + c(-.5, .5) * xs; stopifnot(x_rng[1] >= 13, x_rng[2] <= 24)
map_ext <- ext(x_rng[1], x_rng[2], y_rng[1], y_rng[2]); tmpl <- rast(map_ext, ncols = W2, nrows = MAP_H2, crs = "EPSG:4326")
bb <- st_bbox(land[land$wb6, ]); stopifnot(bb["xmin"] > x_rng[1], bb["xmax"] < x_rng[2], bb["ymin"] > y_rng[1], bb["ymax"] < y_rng[2])
land_m <- !is.na(bytes(rasterize(vect(land), tmpl, field = 1))); wb6_m <- !is.na(bytes(rasterize(vect(land[land$wb6, ]), tmpl, field = 1))); cls <- ifelse(wb6_m, 2L, ifelse(land_m, 1L, 0L))
lines_o <- map_lines(3.6)
# cover label = the frame shown (decided 2026-12-05): map_img(2013) is the Part 1 frame for 2013, i.e. the
# average of smooth_years(2013), so the label comes from year_lab(), as in the film ("2012-2013")
CY <- 2013; CLAB <- year_lab(CY); stopifnot(length(smooth_years(CY)) == 2, CLAB == sprintf("%d%s%d", min(smooth_years(CY)), intToUtf8(8211), max(smooth_years(CY)))); cat("cover label:", CLAB, "\n")
ttl <- png_gg(mapbase(annotate("text", x_rng[1] + .3, y_rng[1] + .3, label = sprintf("Western Balkans\nat night, 1992%s2025", intToUtf8(8211)), hjust = 0, vjust = 0, family = "ss3", fontface = "bold", colour = "#F2F4F7", size = 10.5, lineheight = 1),
  annotate("text", x_rng[1] + .3, y_rng[1] + 1.18, label = CLAB, hjust = 0, vjust = 0, family = "ss3sb", colour = gold_hi, size = 44 * 2 * 25.4 / 300)), MAP_H2)   # the frame's label, small, in the film's year-label style (ss3sb, gold), 44 px at 1080
image_write(fin(image_composite(image_composite(map_img(CY), lines_o), ttl)), file.path(OUT_DIR, sprintf("ntl_cover_%d.png", CY)), format = "png")
cat("covers done\n")
