# ==============================================================================
# 19_test_transition.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Tests for the draft 3 flicker diagnosis. Does not touch the film or its frames.
#   1. Re-encodes the existing PNG frames: x264 CRF 16, yuv420p, keyframe every 30,
#      +faststart, BT.709 tagged, exact 1/30 s timing; compares decoded with source.
#      CRF 16 with keyframes only at hard cuts (gop 999) is compared: it has no keyframe pulse.
#   2. 5 s clip 2011-2013, seam card, 2014-2016: 4 hold + 8 smoothstep frames per
#      year, year label dissolved over 4 frames, same encode.
#   3. The same 5 s with draft 3 timing (existing PNGs) and the new encode, so that
#      timing and encoding can be judged apart.
# Encoded with ffmpeg (ffmpeg_encode() in 01_functions.R) since 2026-12-03; the first run
# used a C helper on Rtools, since removed. The gop-30 comparison is in flicker_reencode_g30.csv.
# Writes: output/test_transition.mp4, output/test_transition_linear.mp4,
#         data/processed/anim_test/ , data/processed/flicker_{reencode,eased}.csv
# Run from the piece root:  Rscript R/19_test_transition.R
# ==============================================================================
options(ntl.lib = TRUE)
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/15_animation.R")
AD <- file.path(PROC_DIR, "anim"); TD <- file.path(PROC_DIR, "anim_test"); dir.create(TD, showWarnings = FALSE)
lum_a <- function(a) .2126 * a[, , 1] + .7152 * a[, , 2] + .0722 * a[, , 3]
rgb_a <- function(f) { a <- as.integer(image_data(if (is.character(f)) image_read(f) else f, "rgb")); dim(a) <- c(1350, 1080, 3); a }
enc <- function(ff, out) { ffmpeg_encode(ff, out); cat(basename(out), file.size(out), "bytes;", length(ff), "frames;", round(file.size(out) * 8 / (length(ff) / 30) / 1000), "kbit/s\n") }
decode <- function(mp4, d) { unlink(d, recursive = TRUE); suppressMessages(utils::capture.output(x <- av_video_images(mp4, d, "png"))); x }
cmp <- function(ff, dd) { L0 <- D0 <- NULL; k <- ""; o <- list()
  for (i in seq_along(ff)) { if (ff[i] != k) { L <- lum_a(rgb_a(ff[i])); k <- ff[i] }; D <- lum_a(rgb_a(dd[i])); e <- D - L; m <- 1:1010; x <- 1016:1350
    o[[i]] <- tibble(frame = i, dmap_src = if (i > 1) mean(abs(L[m, ] - L0[m, ])) else NA, dmap_dec = if (i > 1) mean(abs(D[m, ] - D0[m, ])) else NA, dpan_src = if (i > 1) mean(abs(L[x, ] - L0[x, ])) else NA, dpan_dec = if (i > 1) mean(abs(D[x, ] - D0[x, ])) else NA, map_src = mean(L[m, ]), map_dec = mean(D[m, ]), mad = mean(abs(e)), bias = mean(e), psnr = 10 * log10(255^2 / mean(e^2))); L0 <- L; D0 <- D }
  bind_rows(o) }
# --- timelines ----------------------------------------------------------------
STEP <- 12L; run <- function(a, b) a + rep(0:(b - a - 1), each = STEP) + rep(seq_len(STEP), b - a) / STEP
tl <- c(rep(1992, 45), run(1992, 2013), rep(2013, 12), rep(NA, 75), rep(2014, 12), run(2014, 2021), rep(2021, 36), run(2021, 2025), rep(2025, 90))
yc <- floor(tl + 0.5 + 1e-9); note <- ifelse(yc %in% 2021:2023, "2021", ifelse(yc %in% 2025, "2025", NA)); ff <- file.path(AD, paste0(ifelse(is.na(tl), "card", sprintf("%.4f_%s", tl, note)), ".png")); stopifnot(length(tl) == 654, file.exists(ff))
# --- 1. re-encode of the whole film's frames ----------------------------------
for (G in 999L) { cat("
== CRF 16, gop", G, "
")
re <- file.path(TD, sprintf("reencode_crf16_g%d.mp4", G)); enc(ff, re); dd <- decode(re, file.path(TD, "dec_re")); cat("decoded", length(dd), "\n"); stopifnot(length(dd) %in% 654:655)
cr <- cmp(ff, dd); write_csv(cr, file.path(PROC_DIR, sprintf("flicker_reencode_g%d.csv", G))); print(as.data.frame(cr |> summarise(psnr_mean = mean(psnr), psnr_min = min(psnr), mad_mean = mean(mad), mad_max = max(mad), bias_mean = mean(bias))))
cr$p <- tl; cr <- cr |> mutate(mv = !is.na(p) & !is.na(lag(p)) & abs(p - lag(p) - 1 / 12) < 1e-6, ph = round((p - floor(p)) * 12), ph = ifelse(ph == 0, 12, ph))
print(as.data.frame(cr |> filter(mv) |> group_by(part = 1 + (p >= 2014), ph) |> summarise(src = mean(dmap_src), dec = mean(dmap_dec), .groups = "drop") |> mutate(across(c(src, dec), ~ round(.x, 3)))))
cat("held frames, decoded change: "); print(as.data.frame(cr |> filter(dmap_src == 0) |> summarise(mean = mean(dmap_dec), max = max(dmap_dec)))); print(as.data.frame(cr |> mutate(ex = dmap_dec - dmap_src) |> filter(!is.na(ex)) |> arrange(desc(abs(ex))) |> select(frame, dmap_src, dmap_dec) |> head(5)))
}
# --- 2. eased clip ------------------------------------------------------------
smooth <- function(u) 3 * u^2 - 2 * u^3; tw <- function(y) tibble(p = y + smooth((1:8) / 9), y0 = y, w = c(0, 0, .2, .4, .6, .8, 1, 1)); hd <- function(y, n) tibble(p = rep(y, n), y0 = y, w = 0)
cl <- bind_rows(hd(2011, 4), tw(2011), hd(2012, 4), tw(2012), hd(2013, 12), tibble(p = rep(NA, 75)), hd(2014, 12), tw(2014), hd(2015, 4), tw(2015), hd(2016, 7)); cl <- mutate(cl, k = ifelse(is.na(p), "card", sprintf("e_%.5f", p))); stopifnot(nrow(cl) == 150)
disk <- function(im) { t <- tempfile(fileext = '.png'); image_write(im, t); image_read(t) }   # same rounding as the frames on disk
ef <- function(r) { mm <- map_img(r$p); pn <- panel(r$p); one <- function(y) image_append(c(image_composite(image_composite(mm, lines_o), year_o(y)), pn), stack = TRUE)
  x <- fin(one(r$y0)); if (r$w > 0) { b <- fin(one(r$y0 + 1)); a1 <- rgb_a(disk(x)); b1 <- rgb_a(disk(b)); z <- round((1 - r$w) * a1 + r$w * b1); x <- image_read(array(as.raw(aperm(z, c(3, 2, 1))), dim = c(3, 1080, 1350))) }; x }
for (i in which(!duplicated(cl$k))) { f <- file.path(TD, paste0(cl$k[i], ".png")); image_write(if (cl$k[i] == "card") card_img() else ef(cl[i, ]), f) }
cf <- file.path(TD, paste0(cl$k, ".png")); cat("2012 hold frame vs draft 3 frame, MAD:", mean(abs(lum_a(rgb_a(cf[13])) - lum_a(rgb_a(file.path(AD, "2012.0000_NA.png"))))), "\n")
o1 <- file.path(OUT_DIR, "test_transition.mp4"); enc(cf, o1); d1 <- decode(o1, file.path(TD, "dec_e")); ce <- cmp(cf, d1) |> mutate(p = cl$p); write_csv(ce, file.path(PROC_DIR, "flicker_eased.csv"))
print(as.data.frame(ce |> summarise(psnr_mean = mean(psnr), psnr_min = min(psnr), mad_mean = mean(mad)))); print(as.data.frame(ce |> slice(c(4:30, 110:140)) |> mutate(across(where(is.numeric), ~ round(.x, 3)))))
# --- 3. draft 3 timing, new encode --------------------------------------------
ix <- c(which(abs(tl - 2011) < 1e-9)[1] - 1 + 1:24, which(tl == 2013)[1:13], which(is.na(tl)), which(tl == 2014)[1:12]); ix <- c(ix, max(ix) + 1:24); ix <- c(ix, rep(max(ix), 150 - length(ix))); stopifnot(length(ix) == 150, all(is.na(tl[ix]) | (tl[ix] >= 2011 & tl[ix] <= 2016)))
enc(ff[ix], file.path(OUT_DIR, "test_transition_linear.mp4"))
for (f in c(o1, re)) { print(av_media_info(f)$video); b <- readBin(f, "raw", 3e5); s <- rawToChar(b[b != 0]); cat("faststart:", regexpr("moov", s, useBytes = TRUE) > 0 && regexpr("moov", s, useBytes = TRUE) < regexpr("mdat", s, useBytes = TRUE), "\n") }
