# ==============================================================================
# 18_flicker_diag.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Draft 3 flicker diagnosis. Reads the rendered PNG frames and the frames decoded
# from the draft MP4 (written by 15_animation.R); renders nothing.
# Luminance = 0.2126 R + 0.7152 G + 0.0722 B of the stored 8-bit values (0-255).
# Map area rows 1-1010, panel rows 1016-1350 (the join at 1012.5 is left out).
# Writes: data/processed/flicker_{series,mp4_structure,sparkle}.csv,
#         output/flicker_series.png
# Run from the piece root:  Rscript R/18_flicker_diag.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
suppressWarnings(suppressMessages({ library(magick); library(terra); library(sf); library(ggplot2); library(patchwork); library(showtext) }))
AD <- file.path(PROC_DIR, "anim"); MP4 <- file.path(OUT_DIR, "ntl_timelapse_draft.mp4")
# timeline, as in 15_animation.R
STEP <- 12L; run <- function(a, b) a + rep(0:(b - a - 1), each = STEP) + rep(seq_len(STEP), b - a) / STEP
tl <- c(rep(1992, 45), run(1992, 2013), rep(2013, 12), rep(NA, 75), rep(2014, 12), run(2014, 2021), rep(2021, 36), run(2021, 2025), rep(2025, 90))
yc <- floor(tl + 0.5 + 1e-9); note <- ifelse(yc %in% 2021:2023, "2021", ifelse(yc %in% 2025, "2025", NA))
key <- ifelse(is.na(tl), "card", sprintf("%.4f_%s", tl, note)); src <- file.path(AD, paste0(key, ".png")); stopifnot(length(tl) == 654, file.exists(src))
dec <- list.files(file.path(AD, "decoded"), pattern = "png$", full.names = TRUE)
# --- MP4 boxes: bitrate, keyframes, faststart, timing -------------------------
b <- readBin(MP4, "raw", file.size(MP4)); u32 <- function(i) sum(as.numeric(as.integer(b[i:(i + 3)])) * 256^(3:0))
box <- function(from, to) { r <- list(); i <- from; while (i + 7 <= to) { n <- u32(i); r[[length(r) + 1]] <- data.frame(type = rawToChar(b[(i + 4):(i + 7)]), a = i, n = n); i <- i + n }; bind_rows(r) }
top <- box(1, length(b)); print(top); kid <- function(p, t) { k <- box(p$a + 8, p$a + p$n - 1); k[k$type == t, ][1, ] }
moov <- top[top$type == "moov", ]; stbl <- kid(kid(kid(kid(moov, "trak"), "mdia"), "minf"), "stbl")
g <- function(t) kid(stbl, t)$a
sz <- sapply(seq_len(u32(g("stsz") + 16)) - 1, function(i) u32(g("stsz") + 20 + 4 * i)); ns <- length(sz)
ks <- if (is.na(g("stss"))) seq_len(ns) else sapply(seq_len(u32(g("stss") + 12)) - 1, function(i) u32(g("stss") + 16 + 4 * i))
stts <- t(sapply(seq_len(u32(g("stts") + 12)) - 1, function(i) c(n = u32(g("stts") + 16 + 8 * i), dur = u32(g("stts") + 20 + 8 * i)))); print(tapply(stts[, 1], stts[, 2], sum))
cat("samples", ns, "keyframes", length(ks), "interval", unique(diff(ks)), "\nkeyframes at:", ks, "\nkbit/s", sum(sz) * 8 / (length(tl) / 30) / 1000, "file kbit/s", file.size(MP4) * 8 / (length(tl) / 30) / 1000, "\n")
cat("faststart:", which(top$type == "moov") < which(top$type == "mdat"), "\n")
ki <- rep(NA, ns); ki[ks] <- TRUE; write_csv(tibble(sample = seq_len(ns), bytes = sz, key = !is.na(ki)), file.path(PROC_DIR, "flicker_mp4_structure.csv"))
cat("median bytes: key", median(sz[ks]), "other", median(sz[-ks]), "\n")
# --- per-frame series ---------------------------------------------------------
lum <- function(f) { a <- as.integer(image_data(image_read(f), "rgb")); dim(a) <- c(1350, 1080, 3); .2126 * a[, , 1] + .7152 * a[, , 2] + .0722 * a[, , 3] }
R_M <- 1:1010; R_P <- 1016:1350
sharp <- function(m) mean(abs(m[, -1] - m[, -ncol(m)]))
L0 <- NULL; D0 <- NULL; k0 <- ""; out <- list()
# align on the hard cut into the card: only shift 0 fits both sides of the cut (the extra decoded frame is a duplicate at the end)
SH <- 0L; ic <- which(is.na(tl))[1]; stopifnot(length(dec) - length(tl) == 1, mean(abs(lum(dec[ic]) - lum(src[ic]))) < 1, mean(abs(lum(dec[ic - 1]) - lum(src[ic - 1]))) < 2, mean(abs(lum(dec[655]) - lum(dec[654]))) < .01)
for (i in seq_along(tl)) {
  if (key[i] != k0) { L <- lum(src[i]); k0 <- key[i] }
  D <- lum(dec[min(i + SH, length(dec))]); e <- D - L
  out[[i]] <- tibble(frame = i, p = tl[i], map_src = mean(L[R_M, ]), pan_src = mean(L[R_P, ]), map_dec = mean(D[R_M, ]), pan_dec = mean(D[R_P, ]),
    dmap_src = if (i > 1) mean(abs(L[R_M, ] - L0[R_M, ])) else NA, dpan_src = if (i > 1) mean(abs(L[R_P, ] - L0[R_P, ])) else NA,
    dmap_dec = if (i > 1) mean(abs(D[R_M, ] - D0[R_M, ])) else NA, dpan_dec = if (i > 1) mean(abs(D[R_P, ] - D0[R_P, ])) else NA,
    sh_src = sharp(L[R_M, ]), sh_dec = sharp(D[R_M, ]), static_txt_src = if (i > 1) mean(abs(L[1300:1350, ] - L0[1300:1350, ])) else NA,
    mad_comp = mean(abs(e)), mad_map = mean(abs(e[R_M, ])), bias_map = mean(e[R_M, ]), psnr = 10 * log10(255^2 / mean(e^2)))
  L0 <- L; D0 <- D; if (i %% 100 == 0) { cat(i, ""); gc(FALSE) }
}
s <- bind_rows(out) |> mutate(key = frame %in% ks); write_csv(s, file.path(PROC_DIR, "flicker_series.csv"))
print(s |> summarise(psnr_mean = mean(psnr), psnr_min = min(psnr), mad = mean(mad_comp), mad_max = max(mad_comp), bias = mean(bias_map)))
# --- sparkle: land cells switching, as displayed but on native cells ----------
land <- st_read(file.path(PROC_DIR, "window_land_display.gpkg"), quiet = TRUE); yh <- 11 * cos(43 * pi / 180) * (2025 / 2160) / 2; ex <- ext(13, 24, 43 - yh, 43 + yh)
UP <- c(fromJSON(file.path(PROC_DIR, "frame_scale_part1.json"))$upper, fromJSON(file.path(PROC_DIR, "frame_scale_part2.json"))$upper)
s1 <- rast(file.path(PROC_DIR, "wb_crop.tif")); r0 <- crop(s1[[1]], ex); r2 <- crop(rast(file.path(RAW_DIR, "blackmarble", "VNP46A4_2014.tif")), ex)
mk <- function(r) list(all = !is.na(values(rasterize(vect(land), r, field = 1), mat = FALSE)), six = !is.na(values(rasterize(vect(land[land$wb6, ]), r, field = 1), mat = FALSE)))
M1 <- mk(r0); M2 <- mk(r2)
val <- function(y) { v <- if (y >= 2014) values(crop(rast(file.path(RAW_DIR, "blackmarble", sprintf("VNP46A4_%d.tif", y))), ex), mat = FALSE) else values(crop(mean(s1[[paste0("y", intersect((y - 1):(y + 1), 1992:2013))]]), ex), mat = FALSE); v[is.na(v)] <- 0; v }
sp <- list(); for (pt in 1:2) { ys <- if (pt == 1) 1992:2013 else 2014:2025; M <- list(M1, M2)[[pt]]; V <- lapply(ys, val); names(V) <- ys
  T <- lapply(V, function(v) pmin(asinh(pmax(v, 0)) / UP[pt], 1))
  for (a in names(M)) for (k in 2:length(ys)) { m <- M[[a]]; x <- V[[k - 1]][m]; y <- V[[k]][m]; tx <- T[[k - 1]][m]; ty <- T[[k]][m]
    rv <- if (k < length(ys)) { tz <- T[[k + 1]][m]; mean((ty - tx) * (tz - ty) < 0 & abs(ty - tx) > .05 & abs(tz - ty) > .05) } else NA
    sp[[length(sp) + 1]] <- tibble(part = pt, area = a, from = ys[k - 1], to = ys[k], cells = sum(m), on = mean(x <= 0 & y > 0), off = mean(x > 0 & y <= 0), up_mid = mean(tx <= .5 & ty > .5), down_mid = mean(tx > .5 & ty <= .5), change_gt05 = mean(abs(ty - tx) > .05), reverse_gt05 = rv) } }
sp <- bind_rows(sp) |> mutate(zero_switch = on + off, mid_switch = up_mid + down_mid); write_csv(sp, file.path(PROC_DIR, "flicker_sparkle.csv"))
options(width = 200); print(sp |> filter(part == 2) |> mutate(across(on:mid_switch, ~ round(100 * .x, 2))), n = 99)
print(sp |> group_by(part, area) |> summarise(across(c(on:mid_switch), ~ round(100 * mean(.x, na.rm = TRUE), 2)), .groups = "drop"))
# --- summary by phase ---------------------------------------------------------
s <- read_csv(file.path(PROC_DIR, "flicker_series.csv"), show_col_types = FALSE) |> mutate(u = p - floor(p), ph = round(u * 12), prevp = lag(p), moving = !is.na(p) & !is.na(prevp) & abs(p - prevp - 1 / 12) < 1e-6)
cat("\nMAP diff by phase (12 = year reached), moving frames only\n")
print(as.data.frame(s |> filter(moving) |> mutate(ph = ifelse(ph == 0, 12, ph), part = ifelse(p >= 2014, 2, 1)) |> group_by(part, ph) |> summarise(n = n(), src = mean(dmap_src), dec = mean(dmap_dec), pan_src = mean(dpan_src), sharp_src = mean(sh_src), sharp_dec = mean(sh_dec), lum = mean(map_src), .groups = "drop") |> mutate(across(where(is.numeric), ~ round(.x, 3)))))
cat("\nheld frames (source identical): decoded change\n"); h <- s |> filter(dmap_src == 0); print(h |> summarise(n = n(), mean = mean(dmap_dec), max = max(dmap_dec), n_gt_0.1 = sum(dmap_dec > .1)))
cat("\nlargest decoded changes not matched by source\n"); print(as.data.frame(s |> mutate(ex = dmap_dec - dmap_src) |> arrange(desc(abs(ex))) |> select(frame, p, dmap_src, dmap_dec, sh_src, sh_dec, map_src, map_dec, key) |> head(12)))
cat("\nkeyframes: sharpness before and at\n"); print(as.data.frame(s |> mutate(sh_prev = lag(sh_dec), bias_prev = lag(bias_map), mad_prev = lag(mad_map)) |> filter(key) |> select(frame, p, sh_src, sh_prev, sh_dec, mad_prev, mad_map, dmap_src, dmap_dec)))
cat("\nsource spikes\n"); print(as.data.frame(s |> arrange(desc(dmap_src)) |> select(frame, p, dmap_src, dmap_dec, dpan_src, map_src) |> head(12)))
cat("static text rows 1300-1350: max source change outside card cuts", max(s$static_txt_src[!is.na(s$p) & !is.na(s$prevp)]), "\n")
cat("sum of map lum: range of frame-to-frame luminance steps while moving", range(diff(s$map_src)[s$moving[-1]]), "\n")
font_add_google("Source Sans 3", "ss3"); showtext_auto(); showtext_opts(dpi = 300)
yb <- which(!is.na(s$p) & abs(s$u) < 1e-9 & !duplicated(s$p)); cd <- range(which(is.na(s$p))); nt <- which(!is.na(note)); n1 <- rle(!is.na(note)); ne <- cumsum(n1$lengths); ns1 <- c(1, head(ne, -1) + 1); bn <- tibble(a = ns1[n1$values], b = ne[n1$values])
pl <- function(x, y, t) ggplot(x, aes(frame, value, colour = name)) + geom_rect(data = bn, aes(xmin = a, xmax = b, ymin = -Inf, ymax = Inf), inherit.aes = FALSE, fill = "#F2E2C4", alpha = .6) + annotate("rect", xmin = cd[1], xmax = cd[2], ymin = -Inf, ymax = Inf, fill = "#D5D9DE") +
  geom_vline(xintercept = yb, colour = "#E4E4E0", linewidth = .25) + geom_vline(xintercept = which(s$key), colour = "#5C636B", linetype = 2, linewidth = .3) + geom_line(linewidth = .4) + scale_colour_manual(values = c("PNG frames" = "#1A4E8A", "decoded MP4" = "#C0552E"), name = NULL) + labs(title = t, x = NULL, y = NULL) + theme_minimal(base_family = "ss3", base_size = 9) + theme(legend.position = "top", panel.grid.minor = element_blank(), panel.grid.major.x = element_blank())
g <- function(a, b) bind_rows(tibble(frame = s$frame, value = s[[b]], name = "decoded MP4"), tibble(frame = s$frame, value = s[[a]], name = "PNG frames"))
cap <- function(x, m) mutate(x, value = pmin(value, m))
fig <- pl(g("map_src", "map_dec"), 1, "Map area: mean luminance (0-255)") / pl(g("pan_src", "pan_dec"), 1, "Panel area: mean luminance") / pl(cap(g("dmap_src", "dmap_dec"), 3), 1, "Map area: mean absolute change to previous frame (cut at 3)") / pl(cap(g("dpan_src", "dpan_dec"), 1), 1, "Panel area: mean absolute change (cut at 1)") / pl(g("sh_src", "sh_dec"), 1, "Map area: fine detail (mean absolute change between neighbouring pixels)") +
  plot_annotation(caption = "Light lines: year reached. Grey band: seam card. Sand bands: notes.
Dashed: MP4 keyframes.  |  Analysis: Plator Krasniqi") & theme(plot.background = element_rect(fill = "#F7F5F2", colour = NA), text = element_text(family = "ss3"), plot.caption = element_text(size = 7))
ggsave(file.path(OUT_DIR, "flicker_series.png"), fig, width = 2000 / 300, height = 3000 / 300, dpi = 300, bg = "#F7F5F2")
