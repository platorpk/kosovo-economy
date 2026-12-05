# ==============================================================================
# 21_series_draft4.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Frame-change series for the draft 4 film (linear timing, label dissolve, note fades):
# PNG frames and frames decoded from the MP4, next to the draft 3 series (18_).
# Luminance and areas as in 18_flicker_diag.R. Renders no film frame.
# Writes: data/processed/flicker_series_draft4.csv, output/flicker_series_draft4.png
# Run from the piece root:  Rscript R/21_series_draft4.R [dry-run]
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
suppressWarnings(suppressMessages({ library(magick); library(ggplot2); library(patchwork); library(showtext) }))
AD <- file.path(PROC_DIR, "anim4"); MP4 <- file.path(OUT_DIR, "ntl_timelapse_draft.mp4")
tl <- local({ st <- function(y) c(y + (1:11) / 12, y + 1); w <- function(y) c(pmin(pmax((1:11 - 3) * .2, 0), 1), 0); run <- function(a, b) bind_rows(lapply(a:(b - 1), function(y) tibble(p = st(y), w = w(y))))
  h <- function(y, n) tibble(p = rep(y, n), w = 0)
  bind_rows(h(1992, 45), run(1992, 2013), h(2013, 12), tibble(p = rep(NA_real_, 75), w = 0), h(2014, 12), run(2014, 2021), h(2021, 36), run(2021, 2025), h(2025, 90)) })
yc <- floor(tl$p + 0.5 + 1e-9); tl$note <- ifelse(yc %in% 2021:2023, "2021", ifelse(yc %in% 2025, "2025", NA))
tl$na <- 0; for (n in c("2021", "2025")) { i <- which(tl$note == n); k <- seq_along(i); tl$na[i] <- pmin(k / 6, 1, if (max(i) < nrow(tl)) (length(i) + 1 - k) / 6 else 1) }
tl$f <- file.path(AD, paste0(ifelse(is.na(tl$p), "card", sprintf("linear_%.5f_%.1f_%s_%.2f", tl$p, tl$w, tl$note, tl$na)), ".png")); stopifnot(nrow(tl) == 654)
if ("dry-run" %in% commandArgs(TRUE)) { cat("frames", nrow(tl), "present", sum(file.exists(tl$f)), "\n"); quit(save = "no") }
dec <- list.files(file.path(AD, "decoded"), pattern = "png$", full.names = TRUE); stopifnot(file.exists(tl$f), length(dec) == 654)
# --- every frame --------------------------------------------------------------
lum <- function(f) { a <- as.integer(image_data(image_read(f), "rgb")); dim(a) <- c(1350, 1080, 3); .2126 * a[, , 1] + .7152 * a[, , 2] + .0722 * a[, , 3] }
m <- 1:1010; x <- 1016:1350; k <- ""; o <- list(); L0 <- D0 <- NULL
for (i in 1:654) { if (tl$f[i] != k) { L <- lum(tl$f[i]); k <- tl$f[i] }; D <- lum(dec[i]); e <- D - L
  dd <- function(a, b, r) if (i > 1) mean(abs(a[r, ] - b[r, ])) else NA
  o[[i]] <- tibble(frame = i, p = tl$p[i], w = tl$w[i], na = tl$na[i], map_src = mean(L[m, ]), map_dec = mean(D[m, ]), pan_src = mean(L[x, ]), pan_dec = mean(D[x, ]), dmap_src = dd(L, L0, m), dmap_dec = dd(D, D0, m), dpan_src = dd(L, L0, x), dpan_dec = dd(D, D0, x), mad = mean(abs(e)), psnr = 10 * log10(255^2 / mean(e^2)))
  L0 <- L; D0 <- D; if (i %% 100 == 0) gc(FALSE) }
s <- bind_rows(o); write_csv(s, file.path(PROC_DIR, "flicker_series_draft4.csv"))
# --- summary ------------------------------------------------------------------
options(width = 180); pv <- c(NA, head(s$p, -1)); s <- s |> mutate(cut = xor(is.na(p), is.na(pv)), mv = !is.na(p) & !is.na(pv) & abs(p - pv - 1 / 12) < 1e-6, ph = round((p - floor(p)) * 12), ph = ifelse(ph == 0, 12, ph), part = 1 + (p >= 2014), held = !is.na(dmap_src) & dmap_src == 0)
d3 <- read_csv(file.path(PROC_DIR, "flicker_series.csv"), show_col_types = FALSE); stopifnot(nrow(d3) == 654)
cat("PSNR mean", mean(s$psnr), "min", min(s$psnr), " mean abs diff", mean(s$mad), "\n")
cat("largest change off the seam cuts: draft 4 src", max(s$dmap_src[!s$cut], na.rm = TRUE), "dec", max(s$dmap_dec[!s$cut], na.rm = TRUE), "| draft 3 src", max(d3$dmap_src[!s$cut], na.rm = TRUE), "dec", max(d3$dmap_dec[!s$cut], na.rm = TRUE), "\n")
cat("largest decoded excess over source off the cuts:", max(abs(s$dmap_dec - s$dmap_src)[!s$cut], na.rm = TRUE), "| draft 3", max(abs(d3$dmap_dec - d3$dmap_src)[!s$cut], na.rm = TRUE), "\n")
cat("largest decoded change on a held frame:", max(s$dmap_dec[s$held]), "| draft 3", max(d3$dmap_dec[which(d3$dmap_src == 0)]), "\n")
cat("seam cuts (src):", s$dmap_src[which(s$cut)], "\n\nlargest 10 off the cuts\n")
print(as.data.frame(s |> filter(!cut) |> arrange(desc(dmap_dec)) |> select(frame, p, w, na, dmap_src, dmap_dec) |> head(10)))
cat("\nmoving frames by step within the year (12 = year reached)\n")
print(as.data.frame(s |> filter(mv) |> mutate(d3s = d3$dmap_src[frame], d3d = d3$dmap_dec[frame]) |> group_by(part, ph) |> summarise(d4_src = mean(dmap_src), d4_dec = mean(dmap_dec), d3_src = mean(d3s), d3_dec = mean(d3d), pan_dec = mean(dpan_dec), .groups = "drop") |> mutate(across(where(is.numeric), ~ round(.x, 3)))))
cat("\nframes 130-142 (1999 to 2000)\n"); print(as.data.frame(s |> slice(130:142) |> select(frame, p, w, dmap_src, dmap_dec) |> mutate(across(where(is.numeric), ~ round(.x, 3)))))
# --- plot ---------------------------------------------------------------------
font_add_google("Source Sans 3", "ss3"); showtext_auto(); showtext_opts(dpi = 300)
cd <- range(which(is.na(s$p))); yb <- which(!is.na(s$p) & s$p == floor(s$p) & !duplicated(s$p)); nb <- tibble(n = tl$note, i = 1:654) |> filter(!is.na(n)) |> group_by(n) |> summarise(a = min(i), b = max(i))
pl <- function(a, b, nm, t, cap) { d <- bind_rows(tibble(frame = 1:654, v = pmin(b, cap), g = nm[2]), tibble(frame = 1:654, v = pmin(a, cap), g = nm[1])); ggplot(d, aes(frame, v, colour = g)) + geom_rect(data = nb, aes(xmin = a, xmax = b, ymin = -Inf, ymax = Inf), inherit.aes = FALSE, fill = "#F2E2C4", alpha = .6) + annotate("rect", xmin = cd[1], xmax = cd[2], ymin = -Inf, ymax = Inf, fill = "#D5D9DE") +
  geom_vline(xintercept = yb, colour = "#E4E4E0", linewidth = .25) + geom_line(linewidth = .4, na.rm = TRUE) + scale_colour_manual(values = setNames(c("#1A4E8A", "#C0552E"), nm), name = NULL) + labs(title = t, x = NULL, y = NULL) + theme_minimal(base_family = "ss3", base_size = 9) + theme(legend.position = "top", panel.grid.minor = element_blank(), panel.grid.major.x = element_blank()) }
sd <- c("PNG frames", "decoded MP4")
fig <- pl(s$dmap_src, s$dmap_dec, sd, "Draft 4, map: mean absolute change to previous frame (cut at 1.5)", 1.5) / pl(d3$dmap_src, d3$dmap_dec, sd, "Draft 3, map: same scale", 1.5) / pl(s$dpan_src, s$dpan_dec, sd, "Draft 4, panel: mean absolute change (cut at 1)", 1) / pl(s$map_src, s$map_dec, sd, "Draft 4, map: mean luminance (0-255)", 255) +
  plot_annotation(caption = "Light lines: year reached. Grey band: seam card. Sand bands: notes.  |  Analysis: Plator Krasniqi") & theme(plot.background = element_rect(fill = "#F7F5F2", colour = NA), text = element_text(family = "ss3"), plot.caption = element_text(size = 7))
ggsave(file.path(OUT_DIR, "flicker_series_draft4.png"), fig, width = 2000 / 300, height = 2600 / 300, dpi = 300, bg = "#F7F5F2")
