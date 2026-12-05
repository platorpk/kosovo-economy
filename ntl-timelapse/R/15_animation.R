# ==============================================================================
# 15_animation.R  (Phase 2, fifth draft: cold-review fixes)
# Renders the two-part film, 1080 x 1350, 30 fps, H.264. Spec: DESIGN.md section 8
# and section 9 (draft 5).
#   Part 1: bltcfix 1992-2013, 3-year centred averages (2-year at ends), k = 0.
#   Part 2: VNP46A4 NearNadir_Composite_Snow_Free 2014-2025, annual, no floor.
#   Each part has its own fixed asinh scale. Tweens: linear in asinh values, never
#   across the seam. Glow is linear, so it is computed per year and tweened with it.
#   Nothing here enters a number: display only.
# Draft 5 (cold review 2026-12-04): no panel in the film; the map fills the frame in the
#   cover's 4:5 crop (39.02-46.98N). Part 1 year label = the averaging window, Part 2 =
#   the year; no subtitle line. Persistent sensor tag, on-map key for the dimming,
#   reworded notes ("most of the region", both years; visible >= 3.5 s and about equal; 2021 hold = reading time only), seam card 4 s,
#   house source line. Text sizes are set in px at 1080 (TXT) and checked in dry-run.
#   The panel code (panel(), panel_part{1,2}.csv) is kept for the repository; the film
#   does not call it.
# Transitions: year label dissolves over 4 frames, notes fade over 6; encoded with ffmpeg
#   (ffmpeg_encode() in 01_functions.R): CRF 14, bframes=0, mbtree=0, weightp=0, long
#   keyint, yuv420p, BT.709, faststart (decided 2026-12-04). Timing: "linear" or "eased"
#   (4 hold + 8 smoothstep frames per year, same length); without a choice the script stops.
# Style (draft 3): gold ramp at the brightness of the rust ramp (hue only), black
#   canvas, white outline of the six simplified to 500 m for display only (the light
#   mask and all sums use the unsimplified borders), glow 0.20 / sigma 4.
# Reads:  wb_crop.tif, VNP46A4_<y>.tif, panel_part{1,2}.csv, frame_scale_part{1,2}.json,
#         part2_jumps.csv and part2_bright_yoy.csv (guard the notes), window_land_display.gpkg
# Writes: data/processed/anim5/ (frames, gitignored), output/ntl_timelapse_draft.mp4,
#         output/ntl_timelapse_contact_sheet.png. Before the first draft 5 encode the
#         draft 4 master and contact sheet are kept as *_draft4.*
# Run from the piece root:  Rscript R/15_animation.R <linear|eased> [dry-run|sample|notes|encode]
#   dry-run: checks inputs, guards, timeline, frame keys and text sizes; renders no frame.
#   notes: re-renders only the frames that carry a note (na > 0), then encodes; used when only the
#   note text changes, since the frame keys do not include the text (2026-12-05: "most of the region").
#   Encode forces keyframes at both seam cuts (into the card and into 2014) and checks them with ffprobe.
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
suppressWarnings(suppressMessages({ library(showtext); library(magick); library(av) }))
ARG <- commandArgs(TRUE); if (!isTRUE(getOption("ntl.lib"))) stopifnot("unknown argument" = all(ARG %in% c("linear", "eased", "dry-run", "sample", "notes", "encode"))); DRY <- "dry-run" %in% ARG; SAMPLE <- "sample" %in% ARG; NOTES <- "notes" %in% ARG; ENCODE <- "encode" %in% ARG; TIMING <- intersect(ARG, c("linear", "eased"))
font_add_google("Source Sans 3", "ss3"); font_add_google("Source Sans 3", "ss3sb", regular.wt = 600)
showtext_auto(); showtext_opts(dpi = 300)
FPS <- 30L; W2 <- 2160L; H2 <- 2700L; MAP_H2 <- H2; PX <- 2160
PAN_H2 <- 675L                                                              # panel() only; not in the film since draft 5
bg_navy <- "#000000"; land_col <- "#0C0F14"; gold_hi <- "#F0B429"; GLOW <- 0.20; SIG <- 4; NLUT <- 4096L
ramp_hex <- c("#000000", rust, "#F2A541", "#FFF6E5"); cool_hex <- c("#0A1020", "#24344F", "#5F7590", "#B9C7D6")
# --- on-screen text (draft 5) -------------------------------------------------
# font size in px at 1080 wide; ggplot size = px * 2 (render at 2x) / (300 / 25.4 px per mm)
TXT <- c(year = 100, note = 36, key = 36, tag = 36, card1 = 50, card2 = 40, src = 22, label = 21)
sz <- function(k) TXT[[k]] * 2 * 25.4 / 300
stopifnot(TXT[c("note", "key", "tag")] >= 36)                                # readable at ~400 px wide (cold review)
NOTE_TXT <- function(y) sprintf("%d: measured brightness jumps across most of the region, EU neighbours included. Cause not identified.", y)   # "most", both years (decided 2026-12-05)
NOTE <- c("2021" = "2021: measured brightness jumps\nacross most of the region,\nEU neighbours included.\nCause not identified.",
          "2025" = "2025: measured brightness jumps\nacross most of the region,\nEU neighbours included.\nCause not identified.")
stopifnot(gsub("\n", " ", NOTE[["2021"]]) == NOTE_TXT(2021), gsub("\n", " ", NOTE[["2025"]]) == NOTE_TXT(2025))
KEY <- "Neighbouring countries\nshown dimmed"
TAG <- c(p1 = "DMSP satellites, harmonised", p2 = "VIIRS, NASA Black Marble")
CARD1 <- "From 2014: a different sensor\nand data product."
CARD2 <- "Brightness before and after this point\nis not comparable."
SRC <- "Source: Chiovelli, Michalopoulos, Papaioannou & Regan (2026), CC BY 4.0;\nNASA Black Marble VNP46A4 (C2); geoBoundaries  |  Analysis: Plator Krasniqi"
stopifnot(gsub("\n", " ", KEY) == "Neighbouring countries shown dimmed",
          gsub("\n", " ", CARD1) == "From 2014: a different sensor and data product.",
          gsub("\n", " ", SRC) == "Source: Chiovelli, Michalopoulos, Papaioannou & Regan (2026), CC BY 4.0; NASA Black Marble VNP46A4 (C2); geoBoundaries  |  Analysis: Plator Krasniqi",
          !any(grepl("Kosovo", c(NOTE, KEY, TAG, CARD1, CARD2, SRC))))
# --- guards -------------------------------------------------------------------
j <- read_csv(file.path(PROC_DIR, "part2_jumps.csv"), show_col_types = FALSE) |> group_by(iso) |> arrange(year, .by_group = TRUE) |> mutate(d = log(mean) - log(lag(mean))) |> ungroup()
bs <- read_csv(file.path(PROC_DIR, "part2_bright_yoy.csv"), show_col_types = FALSE)
EU <- c("HRV", "SVN", "AUT", "HUN", "ITA", "GRC", "BGR", "ROU")
# the notes say "most of the region, EU neighbours included" (measured brightness): more than 3 in 4
# of the 14 window countries up on all land cells and on the fixed bright set; the eight EU
# neighbours up by name on all land cells
for (y in c(2021, 2025)) stopifnot(sum(j$year == y) == 14, mean(j$d[j$year == y] > 0) > .75, setequal(intersect(EU, j$iso[j$year == y & j$d > 0]), EU),
                                   sum(bs$year == y) == 14, mean(bs$dlog[bs$year == y] > 0) > .75)
UP1 <- fromJSON(file.path(PROC_DIR, "frame_scale_part1.json"))$upper; UP2 <- fromJSON(file.path(PROC_DIR, "frame_scale_part2.json"))$upper
stopifnot(abs(UP1 - asinh(108)) < 1e-6, UP2 > 5)
smooth_years <- function(y) intersect((y - 1):(y + 1), 1992:2013)
year_lab <- function(y) if (y >= 2014) as.character(y) else { yl <- smooth_years(y); sprintf("%d%s%d", min(yl), intToUtf8(8211), max(yl)) }
stopifnot(year_lab(1992) == "1992\u20131993", year_lab(1999) == "1998\u20132000", year_lab(2013) == "2012\u20132013", year_lab(2014) == "2014")
# --- geometry: the cover's 4:5 crop, map fills the frame ------------------------
LAT0 <- 43; y_rng <- c(39.02, 46.98); xs <- diff(y_rng) * W2 / MAP_H2 / cos(LAT0 * pi / 180); x_rng <- 19.2 + c(-.5, .5) * xs; stopifnot(x_rng[1] >= 13, x_rng[2] <= 24)
map_ext <- ext(x_rng[1], x_rng[2], y_rng[1], y_rng[2]); tmpl <- rast(map_ext, ncols = W2, nrows = MAP_H2, crs = "EPSG:4326")
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE); stopifnot(nrow(land) == 14)
bb <- st_bbox(land[land$wb6, ]); stopifnot(bb["xmin"] > x_rng[1], bb["xmax"] < x_rng[2], bb["ymin"] > y_rng[1], bb["ymax"] < y_rng[2])
bytes <- function(r) values(r, mat = FALSE)                                # row-major, as image data
land_m <- !is.na(bytes(rasterize(vect(land), tmpl, field = 1))); wb6_m <- !is.na(bytes(rasterize(vect(land[land$wb6, ]), tmpl, field = 1)))
stopifnot(all(land_m[wb6_m]))
cls <- ifelse(wb6_m, 2L, ifelse(land_m, 1L, 0L))                            # 0 sea, 1 other land, 2 WB6
# colour tables: screen blend of light on the base, per class
hx <- function(h) as.numeric(col2rgb(h)) / 255; v <- seq(0, 1, length.out = NLUT)
warm <- colorRamp(ramp_hex, space = "Lab")(v) / 255
cool <- pmax(colorRamp(cool_hex, space = "Lab")(v * 0.4) / 255 - rep(hx("#0A1020"), each = NLUT), 0)
scr <- function(base, L) 1 - (1 - matrix(hx(base), NLUT, 3, byrow = TRUE)) * (1 - L)
# gold hues placed where the rust ramp has the same brightness: hue changes, tone curve does not
hexg <- c("#000000", "#3d2200", "#6b3d00", "#a86200", "#d4890a", "#f0b429", "#ffd966", "#fff0a0", "#ffffff"); lw <- c(.2126, .7152, .0722)
pg <- sapply(1:3, function(k) approx(seq_along(hexg), col2rgb(hexg)[k, ], seq(1, length(hexg), length.out = 2000))$y); lg <- as.vector(pg %*% lw); ld <- as.vector(warm %*% lw) * 255
stopifnot(!is.unsorted(lg)); gold <- sapply(1:3, function(k) approx(lg, pg[, k], ld, rule = 2)$y) / 255; stopifnot(max(abs(as.vector(gold %*% lw) * 255 - ld)) < 0.5)
LUT <- rbind(scr(bg_navy, cool), scr(land_col, cool), scr(land_col, gold))
LUTR <- matrix(as.raw(round(pmin(pmax(t(LUT), 0), 1) * 255)), nrow = 3)
# --- per-year light (asinh / upper, upsampled, plus glow) ---------------------
s1 <- rast(file.path(PROC_DIR, "wb_crop.tif")); cache <- list()
light <- function(yr) {
  k <- as.character(yr); if (!is.null(cache[[k]])) return(cache[[k]])
  p2 <- yr >= 2014
  r <- if (p2) rast(file.path(RAW_DIR, "blackmarble", sprintf("VNP46A4_%d.tif", yr))) else mean(s1[[paste0("y", smooth_years(yr))]])
  t <- clamp(asinh(crop(r, map_ext, snap = "out")) / (if (p2) UP2 else UP1), 0, 1)
  t <- resample(disagg(t, if (p2) 2 else 3, method = "bilinear"), tmpl, method = "bilinear")
  tv <- bytes(t); tv[is.na(tv)] <- 0; tm <- matrix(tv, nrow = MAP_H2, byrow = TRUE)
  gi <- image_blur(image_convert(image_read(as.raster(tm)), colorspace = "gray"), 0, SIG)
  gm <- matrix(as.integer(image_data(gi, "gray"))[, , 1] / 255, nrow = MAP_H2)
  out <- as.vector(t(tm + GLOW * gm))
  cache[[k]] <<- out; if (length(cache) > 2) cache <<- cache[-1]
  out
}
map_img <- function(p) {
  a <- floor(p); f <- p - a; stopifnot(f == 0 || !(a <= 2013 && a + 1 > 2013))
  x <- if (f < 1e-9) light(a) else (1 - f) * light(a) + f * light(a + 1)
  ix <- cls * NLUT + pmin(as.integer(x * (NLUT - 1) + 0.5), NLUT - 1L) + 1L
  image_read(array(LUTR[, ix], dim = c(3, W2, MAP_H2)))
}
# --- overlays (transparent PNG at 2x) -----------------------------------------
png_gg <- function(g, h, bg = "transparent") { f <- tempfile(fileext = ".png"); ggsave(f, g, width = W2 / 300, height = h / 300, dpi = 300, bg = bg); im <- image_read(f); stopifnot(image_info(im)$width == W2, image_info(im)$height == h); im }
# display borders: outline of the six and inner borders, simplified 500 m in EPSG:3035
gp <- st_make_valid(st_transform(st_geometry(land), 3035)); w6p <- gp[land$wb6]
un <- st_buffer(st_buffer(st_union(w6p), 400), -400)                       # close hairline gaps between polygons
fill <- function(g) { p <- st_cast(st_sfc(g, crs = 3035), "POLYGON"); st_union(do.call(c, lapply(p, function(q) { a <- sapply(q, function(r) as.numeric(st_area(st_polygon(list(r))))); st_sfc(st_polygon(q[c(TRUE, a[-1] > 25e6)]), crs = 3035) }))) }   # drop gaps < 25 km2 between polygons (display)
un <- fill(st_geometry(un)[[1]])
outl <- st_simplify(un, dTolerance = 500, preserveTopology = TRUE); stopifnot(all(st_is_valid(outl)), abs(as.numeric(st_area(outl)) / as.numeric(st_area(un)) - 1) < 0.005)
near <- st_buffer(st_boundary(un), 1500)
inner <- st_simplify(st_difference(st_union(st_boundary(w6p)), near), dTolerance = 500)
other <- st_difference(st_union(st_boundary(gp[!land$wb6])), near)
ll <- function(g) { g <- st_cast(st_transform(st_geometry(st_cast(g, "MULTILINESTRING")), 4326), "MULTILINESTRING"); z <- as.data.frame(st_coordinates(g)); z$grp <- interaction(z[grep("^L[0-9]$", names(z))], drop = TRUE); z }
xo <- ll(st_boundary(outl)); xi <- ll(inner); xn <- ll(other)
lab <- tibble::tribble(~name, ~x, ~y, "Serbia", 20.75, 44.15, "Kosova", 20.55, 42.30, "Albania", 19.95, 40.85, "North Macedonia", 21.70, 41.55, "Montenegro", 19.20, 42.85, "Bosnia and\nHerzegovina", 17.75, 44.25)
mapbase <- function(...) ggplot() + list(...) + coord_fixed(1 / cos(LAT0 * pi / 180), xlim = x_rng, ylim = y_rng, expand = FALSE) + theme_void(base_family = "ss3")
map_lines <- function(sz) {
  hal <- tidyr::crossing(lab, a = seq(0, 2 * pi, length.out = 13)[-13])
  png_gg(mapbase(geom_path(data = xn, aes(X, Y, group = grp), colour = "white", alpha = .15, linewidth = .18),
    geom_path(data = xi, aes(X, Y, group = grp), colour = "white", alpha = .45, linewidth = .15), geom_path(data = xo, aes(X, Y, group = grp), colour = "white", alpha = .70, linewidth = .28),
    geom_text(data = hal, aes(x + .018 * cos(a), y + .014 * sin(a), label = name), family = "ss3", fontface = "bold", colour = "#000000", size = sz, lineheight = .9),
    geom_text(data = lab, aes(x, y, label = name), family = "ss3", fontface = "bold", colour = "#FFFFFF", size = sz, lineheight = .9)), MAP_H2)
}
lines_o <- map_lines(sz("label"))                                           # 3.6, as on the cover
# positions in px of the 1080 x 1350 frame: from the left, from the bottom, from the top
xl <- function(px) x_rng[1] + px / 1080 * diff(x_rng); yb <- function(px) y_rng[1] + px / 1350 * diff(y_rng); yt <- function(px) y_rng[2] - px / 1350 * diff(y_rng)
halo <- function(x, y, l, col, s, h, fam = "ss3", ...) {                    # text with a thin black halo
  a <- seq(0, 2 * pi, length.out = 13)[-13]; d <- .0045 * s / 6
  c(lapply(a, function(t) annotate("text", x + d * cos(t) / cos(LAT0 * pi / 180), y + d * sin(t), label = l, hjust = h, vjust = 0, family = fam, colour = "#000000", size = s, ...)),
    list(annotate("text", x, y, label = l, hjust = h, vjust = 0, family = fam, colour = col, size = s, ...)))
}
stat_o <- png_gg(mapbase(halo(xl(1052), yt(122), KEY, "#A9B8CA", sz("key"), 1, lineheight = 1.0),
  halo(xl(28), yb(16), SRC, "#9AA1AB", sz("src"), 0, lineheight = 1.1)), MAP_H2)
txt_o <- list()
year_o <- function(y) { k <- as.character(y); if (is.null(txt_o[[k]])) {
  txt_o[[k]] <<- png_gg(mapbase(halo(xl(26), yb(150), year_lab(y), gold_hi, sz("year"), 0, fam = "ss3sb"),
    halo(xl(30), yb(96), TAG[[if (y >= 2014) "p2" else "p1"]], "#E3C27A", sz("tag"), 0)), MAP_H2) }
  txt_o[[k]] }
note_o <- lapply(NOTE, function(n) png_gg(mapbase(annotate("label", xl(26), yt(26), label = n, hjust = 0, vjust = 1, family = "ss3", colour = "#F2F4F7", fill = alpha(bg_navy, .8), linewidth = 0, size = sz("note"), lineheight = 1.05, label.padding = unit(.35, "lines"))), MAP_H2))
# --- panel: kept for the repository, not shown in the film (draft 5) -----------
# own pixel coordinates, two parts with separate y-scales; drawn on a W2 x PAN_H2 canvas
q1 <- read_csv(file.path(PROC_DIR, "panel_part1.csv"), show_col_types = FALSE) |> transmute(iso, year, v = mean_cell_3y)
q2 <- read_csv(file.path(PROC_DIR, "panel_part2.csv"), show_col_types = FALSE) |> transmute(iso, year, v = mean_cell)
stopifnot(nrow(q1) == 6 * 22, nrow(q2) == 6 * 12)
PX1 <- c(130, 1230); PX2 <- c(1500, 1950); PY <- c(155, 575)
pos <- function(d, r, a, b) { l <- log(range(d$v)); d |> mutate(px = r[1] + (year - a) / (b - a) * diff(r), py = PY[1] + (log(v) - l[1]) / diff(l) * diff(PY)) }
q1 <- pos(q1, PX1, 1992, 2013); q2 <- pos(q2, PX2, 2014, 2025)
ptxt <- function(x, y, l, col, s, h = 0, ...) annotate("text", x, y, label = l, hjust = h, vjust = .5, family = "ss3", colour = col, size = s, ...)
panel <- function(p) {
  second <- p >= 2014; d <- if (second) q2 else q1; a <- floor(p); f <- p - a
  m <- d |> filter(year == a) |> select(iso, x0 = px, y0 = py) |> inner_join(d |> filter(year == min(a + 1, max(d$year))) |> select(iso, x1 = px, y1 = py), by = "iso") |> mutate(px = x0 + f * (x1 - x0), py = y0 + f * (y1 - y0)); stopifnot(nrow(m) == 6)
  ln <- function(d) list(geom_path(data = filter(d, iso != "XKX"), aes(px, py, group = iso), colour = "#6B7280", linewidth = .45), geom_path(data = filter(d, iso == "XKX"), aes(px, py), colour = gold_hi, linewidth = .8))
  kl <- function(h) ptxt(h$px[h$iso == "XKX"] + 22, h$py[h$iso == "XKX"], "Kosova", gold_hi, 2.3)
  grown <- bind_rows(d |> filter(year <= a) |> select(iso, px, py), m |> select(iso, px, py))   # line so far: whole years, then the marker position
  g <- ggplot() + (if (second) c(ln(q1), list(kl(filter(q1, year == 2013)))) else NULL) + ln(grown) + kl(m) +
    annotate("segment", x = m$px[1], xend = m$px[1], y = PY[1] - 20, yend = PY[2] + 15, colour = "#E8EAEE", alpha = .6, linewidth = .3) +
    geom_point(data = filter(m, iso != "XKX"), aes(px, py), colour = "#9AA1AB", size = 1.1) + geom_point(data = filter(m, iso == "XKX"), aes(px, py), colour = gold_hi, size = 1.8) +
    ptxt(PX1[1], 630, "Brightness per grid cell. 3-year centred average (2-year at ends).", "#AEB4BC", 2.3) + ptxt(PX2[1], 630, "Different satellite (VIIRS), own scale. Annual composite.", "#AEB4BC", 2.3) +
    ptxt(c(PX1[1] - 55, PX2[1] - 55), mean(PY), "log scale", "#8A919A", 2.2, .5, angle = 90) +
    ptxt(PX1[1] + (c(1992, 2000, 2013) - 1992) / 21 * diff(PX1), 108, c("1992", "2000", "2013"), "#8A919A", 2.1, .5) +
    ptxt(PX2[1] + (c(2014, 2020, 2025) - 2014) / 11 * diff(PX2), 108, c("2014", "2020", "2025"), "#8A919A", 2.1, .5) +
    ptxt(PX2[1], 45, "Grey: other five Western Balkan countries", "#9AA1AB", 2.3) +
    ptxt(75, 45, SRC, "#8A919A", 2.4, lineheight = 1.05) +
    scale_x_continuous(limits = c(0, W2), expand = c(0, 0)) + scale_y_continuous(limits = c(0, PAN_H2), expand = c(0, 0)) + theme_void()
  png_gg(g, PAN_H2, bg_navy)
}
fin <- function(im) image_flatten(image_resize(im, "1080x1350!", filter = "Lanczos"))
# frames are blended after the 1080 px downscale and one PNG round trip, so that every
# frame is rounded the same way (label: w = weight of year y + 1; note: alpha na)
disk <- function(im) { t <- tempfile(fileext = ".png"); image_write(im, t); on.exit(unlink(t)); r <- image_read(t); image_data(r, "rgb"); r }
arr <- function(im) { a <- as.integer(image_data(disk(im), "rgb")); dim(a) <- c(1350, 1080, 3); a }
mix <- function(a, b, w) image_read(array(as.raw(aperm(round((1 - w) * a + w * b), c(3, 2, 1))), dim = c(3, 1080, 1350)))
frame_img <- function(p, y, w, note, na) {
  base <- image_composite(image_composite(map_img(p), lines_o), stat_o)
  one <- function(yy, n) { m <- image_composite(base, year_o(yy)); if (n) m <- image_composite(m, note_o[[note]]); fin(m) }
  lab <- function(n) if (w == 0) one(y, n) else if (w == 1) one(y + 1, n) else mix(arr(one(y, n)), arr(one(y + 1, n)), w)
  if (is.na(note) || na == 0) lab(FALSE) else if (na == 1) lab(TRUE) else mix(arr(lab(FALSE)), arr(lab(TRUE)), na)
}
card_img <- function() fin(png_gg(ggplot() +
  annotate("text", 540, 735, label = CARD1, vjust = 0, family = "ss3", colour = "#E8EAEE", size = sz("card1"), lineheight = 1.05) +
  annotate("text", 540, 680, label = CARD2, vjust = 1, family = "ss3", colour = "#C9CED6", size = sz("card2"), lineheight = 1.1) +
  annotate("text", 28, 16, label = SRC, hjust = 0, vjust = 0, family = "ss3", colour = "#9AA1AB", size = sz("src"), lineheight = 1.1) +
  scale_x_continuous(limits = c(0, 1080), expand = c(0, 0)) + scale_y_continuous(limits = c(0, 1350), expand = c(0, 0)) + theme_void(), H2, bg_navy))
# measured glyph heights at 1080: cap height of "H" and x-height of "x" for each text size (dry-run report)
glyph_px <- function(k, ch, fam = "ss3") { im <- image_resize(png_gg(ggplot() + annotate("text", .5, .5, label = ch, family = fam, size = sz(k)) + xlim(0, 1) + ylim(0, 1) + theme_void(), 400), "1080x200!")
  a <- as.integer(image_data(im, "rgba"))[, , 4]; r <- which(rowSums(a > 127) > 0); if (length(r)) diff(range(r)) + 1 else NA }
if (!isTRUE(getOption("ntl.lib"))) {   # 16_ sources this file for its functions only
# --- timeline (frames) --------------------------------------------------------
stopifnot("choose the timing: linear or eased" = length(TIMING) == 1)
hold <- function(y, n) tibble(p = rep(y, n), y = y, w = 0)
wl <- function(k, a) pmin(pmax((k - a) * .2, 0), 1)                          # .2 .4 .6 .8 over 4 frames
step1 <- function(y) if (TIMING == "linear") bind_rows(tibble(p = y + (1:11) / 12, y = y, w = wl(1:11, 3)), hold(y + 1, 1)) else bind_rows(tibble(p = y + { u <- (1:8) / 9; 3 * u^2 - 2 * u^3 }, y = y, w = wl(1:8, 2)), hold(y + 1, 4))
run <- function(a, b) bind_rows(lapply(a:(b - 1), step1))
CARD_N <- 4L * FPS; NOTE_MIN <- 3.5                                         # seam card 4 s; each note visible >= 3.5 s
timeline <- function(h21, h25) {
  tt <- bind_rows(hold(1992, 45), run(1992, 2013), hold(2013, 12), tibble(p = rep(NA_real_, CARD_N), y = NA, w = 0), hold(2014, 12), run(2014, 2021), hold(2021, h21), run(2021, 2025), hold(2025, h25))
  tl <- tt$p; yc <- floor(tl + 0.5 + 1e-9); note <- ifelse(yc %in% 2021:2023, "2021", ifelse(yc %in% 2025, "2025", NA))   # 2021 note stays up through 2023
  na <- rep(0, length(tl)); for (n in names(NOTE)) { i <- which(note == n); k <- seq_along(i); na[i] <- pmin(k / 6, 1, if (max(i) < length(tl)) (length(i) + 1 - k) / 6 else 1) }   # fade over 6 frames, inside the on-screen window
  list(tt = tt, tl = tl, note = note, na = na)
}
# the 2021 hold is only what reading time needs (cold review): smallest hold that keeps the note up >= 3.5 s;
# the 2025 hold is the larger of the 3 s end hold (decided 2026-12-03) and the note's reading time
vis <- function(z, n) sum(z$note == n, na.rm = TRUE) / FPS
H21 <- 0L; while (vis(timeline(H21, 90L), "2021") < NOTE_MIN) H21 <- H21 + 1L
H25 <- 90L; while (vis(timeline(H21, H25), "2025") < NOTE_MIN) H25 <- H25 + 1L
z <- timeline(H21, H25); tt <- z$tt; tl <- z$tl; note <- z$note; na <- z$na
key <- ifelse(is.na(tl), "card", sprintf("%s_%.5f_%.1f_%s_%.2f", TIMING, tl, tt$w, note, na))
cat("frames", length(tl), "seconds", length(tl) / FPS, "unique", length(unique(key)), "\n")
cat(sprintf("holds: 2021 %d frames (%.2f s, draft 4: 36), 2025 %d frames (%.2f s)\n", H21, H21 / FPS, H25, H25 / FPS))
for (n in names(NOTE)) cat(sprintf("note %s: visible %.2f s, fully opaque %.2f s\n", n, vis(z, n), sum(note == n & na == 1, na.rm = TRUE) / FPS))
cat(sprintf("seam card %.2f s\n", sum(is.na(tl)) / FPS))
stopifnot(vis(z, "2021") >= NOTE_MIN, vis(z, "2025") >= NOTE_MIN, sum(is.na(tl)) == CARD_N, H21 < 120)
stopifnot("note durations differ" = abs(vis(z, "2021") - vis(z, "2025")) < 0.2)   # both notes on screen about equally long (decided 2026-12-05)
CUTS <- c(card = which(is.na(tl))[1] - 1L, part2 = max(which(is.na(tl))))   # 0-based frame index of the first card frame and of the first 2014 frame
stopifnot(is.na(tl[CUTS[["card"]] + 1]), !is.na(tl[CUTS[["card"]]]), !is.na(tl[CUTS[["part2"]] + 1]), tl[CUTS[["part2"]] + 1] == 2014)
FKF <- paste(sprintf("%.4f", (CUTS - 0.5) / FPS), collapse = ",")           # half a frame early: the first frame at or after each time is the cut frame
cat(sprintf("seam cuts at frames %d and %d; force_key_frames %s\n", CUTS[1], CUTS[2], FKF))
stopifnot(length(tl) / FPS >= 20, length(tl) / FPS <= 25)
AD <- file.path(PROC_DIR, "anim5")
if (DRY) {
  ok <- file.exists(file.path(RAW_DIR, "blackmarble", sprintf("VNP46A4_%d.tif", 2014:2025))); stopifnot(ok, nlyr(s1) >= 22)
  cat("year labels:", sapply(c(1992, 1993, 1999, 2013, 2014, 2025), year_lab), sep = " | "); cat("\n")
  cat("sensor tags:", TAG, sep = " | "); cat("\nnotes:", NOTE_TXT(2021), "|", NOTE_TXT(2025), "\nkey:", gsub("\n", " ", KEY), "\ncard:", gsub("\n", " ", CARD1), "/", gsub("\n", " ", CARD2), "\nsource:", gsub("\n", " ", SRC), "\n")
  hs <- tibble(text = names(TXT), font_px_1080 = unname(TXT), cap_H_px = sapply(names(TXT), function(k) glyph_px(k, "H", if (k == "year") "ss3sb" else "ss3")),
               x_height_px = sapply(names(TXT), function(k) glyph_px(k, "x", if (k == "year") "ss3sb" else "ss3"))) |> mutate(cap_at_400 = round(cap_H_px * 400 / 1080, 1), font_at_400 = round(font_px_1080 * 400 / 1080, 1))
  print(as.data.frame(hs))
  cat("DRY RUN ok: no frame rendered\n"); quit(save = "no", status = 0)
}
dir.create(AD, showWarnings = FALSE)
todo <- unique(key); if (NOTES) todo <- unique(key[!is.na(note) & na > 0]); if (SAMPLE) todo <- key[c(which(tt$w == .4)[1], which(na > .4 & na < .6)[1], which(na == 1)[1], which(is.na(tl))[1])]
t0 <- Sys.time()
if (!ENCODE) for (k in unique(todo)) {
  i <- match(k, key); image_write(if (k == "card") card_img() else frame_img(tl[i], tt$y[i], tt$w[i], note[i], na[i]), file.path(AD, paste0(k, ".png")))
  if (i %% 30 == 1) { cat(format(Sys.time(), "%H:%M:%S"), k, "\n"); flush(stdout()); gc(FALSE) }
}
cat("render", format(Sys.time() - t0), "\n")
if (!SAMPLE) {
  mp4 <- file.path(OUT_DIR, "ntl_timelapse_draft.mp4"); ff <- file.path(AD, paste0(key, ".png")); stopifnot(all(file.exists(ff)))
  d3 <- file.path(OUT_DIR, "ntl_timelapse_draft3.mp4"); stopifnot(file.exists(d3))   # draft 3 kept since 2026-12-03
  cs <- file.path(OUT_DIR, "ntl_timelapse_contact_sheet.png")
  d4 <- file.path(OUT_DIR, "ntl_timelapse_draft4.mp4"); if (!file.exists(d4)) stopifnot(file.copy(mp4, d4), file.copy(cs, sub("\\.png$", "_draft4.png", cs)))   # draft 4 CRF 14 master kept before draft 5 replaces it
  ffmpeg_encode(ff, mp4, FPS, crf = "14", xp = "bframes=0:mbtree=0:weightp=0", fkf = FKF)   # master settings decided 2026-12-04; keyframes forced at both seam cuts (2026-12-05)
  info <- av_media_info(mp4); print(info); cat("bytes", file.size(mp4), "\n")
  kt <- keyframe_types(mp4); cat("keyframes (0-based):", which(kt == "I") - 1L, "\n")
  stopifnot(length(kt) == length(tl), kt[CUTS + 1L] == "I")
  stopifnot(info$video$width == 1080, info$video$height == 1350, info$video$codec == "h264", abs(info$video$framerate - FPS) < .01, abs(info$duration - length(tl) / FPS) < .15)
  xd <- file.path(AD, "decoded"); unlink(xd, recursive = TRUE)      # derived, rebuilt each run
  dec <- av_video_images(mp4, destdir = xd, format = "png"); cat("decoded frames", length(dec), "\n"); stopifnot(abs(length(dec) - length(tl)) <= 1)
  pk <- seq(1, length(dec), by = 2 * FPS); stopifnot(any(is.na(tl[pk[pk <= length(tl)]])))   # one sample must fall in the seam card
  th <- lapply(pk, function(i) image_border(image_annotate(image_resize(image_read(dec[i]), "360x450!"), sprintf("%ds", (i - 1) / FPS), size = 18, color = "white", gravity = "northeast", location = "+8+6"), "#333333", "2x2"))
  image_write(image_convert(image_montage(do.call(c, th), tile = "4x", geometry = "364x454+3+3", bg = "#000000"), "png"), cs, format = "png")
}
}
