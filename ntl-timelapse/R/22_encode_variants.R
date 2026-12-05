# ==============================================================================
# 22_encode_variants.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Re-encodes the existing draft 4 PNG frames with several x264 settings and measures
# the decoded per-frame change by position within the year, near borders (within about
# 8 px of a drawn border of the six) and far from them, against the source frames.
# Year label, subtitle and note areas are left out. Renders no film frame.
# Reference only: d4 (current MP4) and "lossless" (CRF 0, what 8-bit yuv420p allows).
# Writes: data/processed/anim_test/v22_<name>.mp4, data/processed/encode_positions.csv
# Run from the piece root:  Rscript R/22_encode_variants.R [dry-run]
# ==============================================================================
options(ntl.lib = TRUE); DRY22 <- "dry-run" %in% commandArgs(TRUE)
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/15_animation.R")
AD <- file.path(PROC_DIR, "anim4"); TD <- file.path(PROC_DIR, "anim_test")
s <- read_csv(file.path(PROC_DIR, "flicker_series_draft4.csv"), show_col_types = FALSE); stopifnot(nrow(s) == 654)
yc <- floor(s$p + 0.5 + 1e-9); note <- ifelse(yc %in% 2021:2023, "2021", ifelse(yc %in% 2025, "2025", NA))
ff <- file.path(AD, paste0(ifelse(is.na(s$p), "card", sprintf("linear_%.5f_%.1f_%s_%.2f", s$p, s$w, note, s$na)), ".png")); stopifnot(file.exists(ff))
V <- list(a = list("14", "bframes=0:mbtree=0:weightp=0", NULL), b = list("14", "bframes=0:mbtree=0:weightp=0", "grain"), c = list("16", "bframes=0", NULL), lossless = list("0", "", NULL))
if (DRY22) { cat("frames", length(ff), "variants", names(V), "\nDRY RUN ok: nothing encoded\n"); quit(save = "no") }
for (n in names(V)) { o <- file.path(TD, sprintf("v22_%s.mp4", n)); ffmpeg_encode(ff, o, FPS, crf = V[[n]][[1]], xp = V[[n]][[2]], tune = V[[n]][[3]]) }
file.copy(file.path(OUT_DIR, "ntl_timelapse_draft.mp4"), file.path(TD, "v22_d4.mp4"), overwrite = TRUE)
# --- masks (map area, 1080 px) ------------------------------------------------
mk <- function(im) { m <- matrix(as.integer(image_data(image_resize(im, "1080x1012!"), "rgba"))[1:(1012 * 1080) + 3 * 1012 * 1080], 1012); m[1:1010, ] > 0 }
near <- mk(png_gg(mapbase(geom_path(data = xo, aes(X, Y, group = grp), colour = "white", linewidth = 3.6), geom_path(data = xi, aes(X, Y, group = grp), colour = "white", linewidth = 3.6)), MAP_H2))
txt <- Reduce(`|`, lapply(c(1992:2025), function(y) mk(year_o(y)))) | mk(note_o[[1]]) | mk(note_o[[2]])
land_s <- mk(image_read(as.raster(matrix(ifelse(land_m, "#FFFFFFFF", "#00000000"), nrow = MAP_H2, byrow = TRUE))))
iN <- which(near & !txt); iF <- which(!near & !txt & land_s); cat("near px", length(iN), "far land px", length(iF), "\n")
lum <- function(f) { a <- as.integer(image_data(image_read(f), "rgb")); dim(a) <- c(1350, 1080, 3); (.2126 * a[, , 1] + .7152 * a[, , 2] + .0722 * a[, , 3])[1:1010, ] }
ser <- function(fl) { k <- ""; L0 <- NULL; o <- matrix(NA, length(fl), 2); for (i in seq_along(fl)) { if (fl[i] != k) { L <- lum(fl[i]); k <- fl[i]; d <- if (is.null(L0)) NULL else abs(L - L0); if (!is.null(d)) o[i, ] <- c(mean(d[iN]), mean(d[iF])); L0 <- L } else o[i, ] <- 0; if (i %% 200 == 0) gc(FALSE) }; o }
src <- ser(ff); pv <- c(NA, head(s$p, -1)); mv <- !is.na(s$p) & !is.na(pv) & abs(s$p - pv - 1 / 12) < 1e-6; ph <- round((s$p - floor(s$p)) * 12); ph[which(ph == 0)] <- 12; part <- 1 + (s$p >= 2014)
out <- list()
for (n in c("d4", names(V))) { m <- file.path(TD, sprintf("v22_%s.mp4", n)); d <- file.path(TD, "d22"); unlink(d, recursive = TRUE); invisible(utils::capture.output(dec <- av_video_images(m, d, "png"))); if (length(dec) == 655) { stopifnot(mean(abs(lum(dec[655]) - lum(dec[654]))) == 0); dec <- dec[1:654] }; stopifnot(length(dec) == 654)   # av repeats the last frame of streams without B-frames
  x <- ser(dec); unlink(d, recursive = TRUE)
  for (z in 1:2) out[[length(out) + 1]] <- tibble(variant = n, zone = c("near", "far")[z], part, ph, src = src[, z], dec = x[, z], mv) |> filter(mv) |> group_by(variant, zone, part, ph) |> summarise(src = mean(src), dec = mean(dec), n = n(), .groups = "drop") |> mutate(ratio = dec / src, bytes = file.size(m), kbps = file.size(m) * 8 / 21.8 / 1000)
  write_csv(bind_rows(out), file.path(PROC_DIR, "encode_positions.csv")); cat(n, "done\n") }
r <- bind_rows(out); options(width = 200)
print(as.data.frame(r |> group_by(variant) |> summarise(bytes = first(bytes), kbps = round(first(kbps)), min_ratio = min(ratio), max_ratio = max(ratio), worst = max(abs(ratio - 1)), n_outside10 = sum(abs(ratio - 1) > .1), positions = n())))
for (pt in 1:2) for (z in c("near", "far")) { cat("\nratio decoded / source, part", pt, z, "\n"); print(as.data.frame(r |> filter(part == pt, zone == z) |> mutate(ratio = round(ratio, 2)) |> select(variant, ph, ratio) |> tidyr::pivot_wider(names_from = variant, values_from = ratio) |> left_join(r |> filter(part == pt, zone == z, variant == "d4") |> transmute(ph, src = round(src, 3)), by = "ph"))) }
