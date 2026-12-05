# ==============================================================================
# 24_platform_sim.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Masters from the existing draft 4 PNG frames (no re-render): settings (a) of
# 22_encode_variants.R (bframes=0, mbtree=0, weightp=0) at CRF 12 and 10. Then a
# simulated platform pass on each master and on draft 4, (a) CRF 14 and lossless:
# x264 defaults (preset medium, B-frames on), 4 Mbit/s average bitrate, 1080x1350, yuv420p.
# Measures unevenness by position within the year (max / min of decoded change divided
# by source change, Part 1 and 2, near / far from borders; label and note areas left out).
# The platform pass re-encodes an MP4: a quality test, allowed for ffmpeg in the repository's package list since 2026-12-04.
# Writes: data/processed/anim_test/v24_*.mp4, data/processed/platform_sim.csv
# Run from the piece root:  Rscript R/24_platform_sim.R [dry-run]
# ==============================================================================
options(ntl.lib = TRUE); DRY24 <- "dry-run" %in% commandArgs(TRUE)
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/15_animation.R")
TD <- file.path(PROC_DIR, "anim_test"); AD <- file.path(PROC_DIR, "anim4")
x22 <- readLines("R/22_encode_variants.R", encoding = "UTF-8")
eval(parse(text = x22[grep("^s <- read_csv", x22):grep("^ff <- file.path", x22)]))
XP <- "bframes=0:mbtree=0:weightp=0"
M <- c(d4 = "v22_d4.mp4", a14 = "v22_a.mp4", a12 = "v24_a12.mp4", a10 = "v24_a10.mp4", lossless = "v22_lossless.mp4")
if (DRY24) { cat("frames", length(ff), "masters", names(M), "existing", file.exists(file.path(TD, M)), "\nDRY RUN ok: nothing encoded\n"); quit(save = "no") }
for (k in c("12", "10")) { o <- file.path(TD, sprintf("v24_a%s.mp4", k)); if (!file.exists(o)) ffmpeg_encode(ff, o, FPS, crf = k, xp = XP) }
stopifnot(file.exists(file.path(TD, M)))
fx <- Sys.which("ffmpeg"); if (!nzchar(fx)) fx <- Sys.glob(file.path(Sys.getenv("LOCALAPPDATA"), "Microsoft/WinGet/Packages/Gyan.FFmpeg*/ffmpeg-*/bin/ffmpeg.exe"))[1]
plat <- function(i, o) { st <- system2(fx, c("-y", "-hide_banner", "-loglevel", "error", "-i", shQuote(i), "-vf", "scale=1080:1350,format=yuv420p", "-c:v", "libx264", "-b:v", "4M", "-maxrate", "4M", "-bufsize", "8M", "-movflags", "+faststart", "-an", shQuote(o))); stopifnot(st == 0, file.exists(o)) }
for (n in names(M)) { o <- file.path(TD, sprintf("v24_plat_%s.mp4", n)); if (!file.exists(o)) plat(file.path(TD, M[[n]]), o) }
# --- measure ------------------------------------------------------------------
eval(parse(text = x22[grep("^mk <- ", x22):grep("^ser <- ", x22)]))
src <- ser(ff); pv <- c(NA, head(s$p, -1)); mv <- !is.na(s$p) & !is.na(pv) & abs(s$p - pv - 1 / 12) < 1e-6; ph <- round((s$p - floor(s$p)) * 12); ph[which(ph == 0)] <- 12; part <- 1 + (s$p >= 2014)
out <- list()
for (n in names(M)) for (stage in c("master", "platform")) {
  m <- file.path(TD, if (stage == "master") M[[n]] else sprintf("v24_plat_%s.mp4", n)); d <- file.path(TD, "d24"); unlink(d, recursive = TRUE)
  invisible(utils::capture.output(dec <- av_video_images(m, d, "png"))); if (length(dec) == 655) { stopifnot(mean(abs(lum(dec[655]) - lum(dec[654]))) == 0); dec <- dec[1:654] }; stopifnot(length(dec) == 654)
  x <- ser(dec); unlink(d, recursive = TRUE)
  for (z in 1:2) out[[length(out) + 1]] <- tibble(master = n, stage, zone = c("near", "far")[z], part, ph, src = src[, z], dec = x[, z], mv) |> filter(mv) |> group_by(master, stage, zone, part, ph) |> summarise(src = mean(src), dec = mean(dec), .groups = "drop") |> mutate(bytes = file.size(m), kbps = file.size(m) * 8 / 21.8 / 1000)
  write_csv(bind_rows(out), file.path(PROC_DIR, "platform_sim.csv")); cat(n, stage, "done\n"); gc(FALSE) }
r <- bind_rows(out) |> mutate(ratio = dec / src); options(width = 200)
u <- r |> group_by(master, stage, part, zone) |> summarise(uneven = max(ratio) / min(ratio), bytes = first(bytes), kbps = round(first(kbps)), .groups = "drop") |> mutate(cell = paste0("p", part, "_", zone)) |> select(-part, -zone) |> tidyr::pivot_wider(names_from = cell, values_from = uneven)
print(as.data.frame(u |> mutate(across(starts_with("p"), ~ round(.x, 2)))))
L <- u |> filter(master == "lossless", stage == "platform"); cs <- c("p1_near", "p1_far", "p2_near", "p2_far")
rel <- u |> filter(stage == "platform") |> mutate(across(all_of(cs), ~ .x / L[[cur_column()]] - 1)) |> mutate(worst = pmax(p1_near, p1_far, p2_near, p2_far), ok = worst <= .10)
master_bytes <- u |> filter(stage == "master") |> select(master, master_bytes = bytes)
rel <- rel |> left_join(master_bytes, by = "master") |> arrange(master_bytes); stopifnot(nrow(rel) == 5)
cat("\nafter the platform pass, unevenness relative to the lossless master's (0.10 = 10% more uneven)\n"); print(as.data.frame(rel |> select(master, master_bytes, all_of(cs), worst, ok) |> mutate(across(c(all_of(cs), worst), ~ round(.x, 3)))))
cat("\nsmallest master within 10%:", (rel |> filter(ok))$master[1], "\n")
