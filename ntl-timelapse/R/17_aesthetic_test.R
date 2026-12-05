# ==============================================================================
# 17_aesthetic_test.R
# RECORD ONLY: written against draft 2 of 15_animation.R; adopted in draft 3. Do not rerun.
# Test frames (2013, 2025) with five styling changes taken from the published 2024
# map in western_balkans_nightlights/ (read only here; never written). Data, asinh
# limits, dimming (d), notes, panel and text are those of draft 2. NOT adopted.
#  1 gold ramp: the 2024 map's hues, brightness matched to the draft ramp at every level
#  2 black sea and canvas, near-black land
#  3 white outline of the six (alpha .70) and inner borders (alpha .45)
#  4 weaker, tighter glow (0.20, sigma 4 at 2x; draft 2: 0.35, sigma 7)
#  5 gold semibold year counter; white country names with a black halo
# Writes: output/ntl_2013_aesthetic.png, ntl_2025_aesthetic.png,
#         output/compare_old_vs_draft2.png, compare_draft2_vs_aesthetic.png
# Run from the piece root:  Rscript R/17_aesthetic_test.R
# ==============================================================================
options(ntl.lib = TRUE)
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/15_animation.R")
AD <- file.path(PROC_DIR, "anim"); d13 <- image_read(file.path(AD, "2013.0000_NA.png")); d25 <- image_read(file.path(AD, "2025.0000_2025.png"))
old <- image_resize(image_read(file.path(PROJ, "..", "..", "western_balkans_nightlights", "Western_Balkans_Nightlights_Gold_2024.png")), "x1350")
image_write(image_append(c(old, d13, d25)), file.path(OUT_DIR, "compare_old_vs_draft2.png"), format = "png")
font_add_google("Source Sans 3", "ss3sb", regular.wt = 600)
bg_navy <- "#000000"; land_col <- "#0C0F14"; GLOW <- 0.20; SIG <- 4
hexg <- c("#000000", "#3d2200", "#6b3d00", "#a86200", "#d4890a", "#f0b429", "#ffd966", "#fff0a0", "#ffffff"); lw <- c(.2126, .7152, .0722)
# place each gold colour where the draft ramp has the same brightness: hue changes, tone curve does not
pg <- sapply(1:3, function(k) approx(seq_along(hexg), col2rgb(hexg)[k, ], seq(1, length(hexg), length.out = 2000))$y); lg <- as.vector(pg %*% lw); ld <- as.vector(warm %*% lw) * 255
stopifnot(!is.unsorted(lg)); gold <- sapply(1:3, function(k) approx(lg, pg[, k], ld, rule = 2)$y) / 255; stopifnot(max(abs(as.vector(gold %*% lw) * 255 - ld)) < 0.5)
LUT <- rbind(scr(bg_navy, cool), scr(land_col, cool), scr(land_col, gold)); LUTR <- matrix(as.raw(round(pmin(pmax(t(LUT), 0), 1) * 255)), nrow = 3)
w6 <- land[land$wb6, ]; sf_use_s2(FALSE); un <- suppressWarnings(suppressMessages(st_union(st_buffer(st_make_valid(st_geometry(w6)), 0.004)))); un <- suppressWarnings(st_buffer(un, -0.004))
xy <- function(g) { c0 <- as.data.frame(st_coordinates(g)); c0$grp <- interaction(c0[grep("^L[0-9]$", names(c0))], drop = TRUE); c0 }
xo <- xy(un); xi <- xy(st_geometry(w6)); hal <- tidyr::crossing(lab, a = seq(0, 2 * pi, length.out = 13)[-13])
lines_o <- png_gg(mapbase(geom_path(data = bco, aes(X, Y, group = grp), colour = "white", alpha = .15, linewidth = .18),
  geom_path(data = xi, aes(X, Y, group = grp), colour = "white", alpha = .45, linewidth = .15), geom_path(data = xo, aes(X, Y, group = grp), colour = "white", alpha = .70, linewidth = .28),
  geom_text(data = hal, aes(x + .018 * cos(a), y + .014 * sin(a), label = name), family = "ss3", fontface = "bold", colour = "#000000", size = 3.1, lineheight = .9),
  geom_text(data = lab, aes(x, y, label = name), family = "ss3", fontface = "bold", colour = "#FFFFFF", size = 3.1, lineheight = .9)), MAP_H2)
year_o <- function(y) { yl <- smooth_years(y); sb <- if (y >= 2014) "annual composite" else sprintf(if (length(yl) == 3) "average of %d%s%d" else "%d%s%d", min(yl), intToUtf8(8211), max(yl))
  png_gg(mapbase(annotate("text", x_rng[1] + .25, y_rng[1] + .3, label = y, hjust = 0, vjust = 0, family = "ss3sb", colour = "#F0B429", size = 17),
    annotate("text", x_rng[1] + .29, y_rng[1] + .06, label = sb, hjust = 0, vjust = 0, family = "ss3", colour = "#D2A24A", size = 3)), MAP_H2) }
note_o <- lapply(NOTE, function(n) png_gg(mapbase(annotate("label", x_rng[1] + .25, y_rng[2] - .2, label = n, hjust = 0, vjust = 1, family = "ss3", colour = "#F2F4F7", fill = alpha(bg_navy, .8), linewidth = 0, size = 4.1, lineheight = 1.05)), MAP_H2))
cache <- list()
image_write(frame_img(2013, NA), file.path(OUT_DIR, "ntl_2013_aesthetic.png"), format = "png"); image_write(frame_img(2025, "2025"), file.path(OUT_DIR, "ntl_2025_aesthetic.png"), format = "png")
a <- lapply(c(2013, 2025), function(y) image_read(file.path(OUT_DIR, sprintf("ntl_%d_aesthetic.png", y))))
image_write(image_append(c(d13, a[[1]], d25, a[[2]])), file.path(OUT_DIR, "compare_draft2_vs_aesthetic.png"), format = "png"); cat("done\n")
