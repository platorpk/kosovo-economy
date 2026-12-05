# ==============================================================================
# 23_pchip_clip.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Test clip 2011-2013, seam card, 2014-2016: monotone cubic (PCHIP, Fritsch-Carlson)
# interpolation across years in asinh space, against linear (existing draft 4 frames).
# PCHIP runs per display pixel on the per-year light arrays (asinh / limit, upsampled,
# glow added), separately in each part: no slope uses a year across the seam.
# Panel, label dissolve and timing are unchanged. Both versions are encoded with
# variants (a) and (b) of 22_encode_variants.R.
# Writes: output/test_pchip_{a,b}.mp4, output/test_linear_{a,b}.mp4,
#         data/processed/anim_test/pchip_*.png, data/processed/pchip_positions.csv
# Run from the piece root:  Rscript R/23_pchip_clip.R [dry-run]
# ==============================================================================
options(ntl.lib = TRUE); DRY23 <- "dry-run" %in% commandArgs(TRUE)
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/15_animation.R")
AD <- file.path(PROC_DIR, "anim4"); TD <- file.path(PROC_DIR, "anim_test")
st <- function(y) tibble(p = c(y + (1:11) / 12, y + 1), y = c(rep(y, 11), y + 1), w = c(pmin(pmax((1:11 - 3) * .2, 0), 1), 0))
h <- function(y, n) tibble(p = rep(y, n), y = y, w = 0)
cl <- bind_rows(h(2011, 1), st(2011), st(2012), h(2013, 12), tibble(p = rep(NA_real_, 75), y = NA, w = 0), h(2014, 12), st(2014), st(2015), h(2016, 2)); stopifnot(nrow(cl) == 150)
fl <- file.path(AD, ifelse(is.na(cl$p), "card.png", sprintf("linear_%.5f_%.1f_NA_0.00.png", cl$p, cl$w)))
cl$mv <- cl$p != floor(cl$p) & !is.na(cl$p); fp <- ifelse(cl$mv, file.path(TD, sprintf("pchip_%.5f_%.1f.png", cl$p, cl$w)), fl); stopifnot(file.exists(fl))
if (DRY23) { cat("clip frames", nrow(cl), "to render", length(unique(fp[cl$mv])), "\nDRY RUN ok: nothing rendered\n"); quit(save = "no") }
# --- PCHIP (unit spacing) -----------------------------------------------------
L <- list(); lt <- function(y) { k <- as.character(y); if (is.null(L[[k]])) L[[k]] <<- light(y); L[[k]] }
slope <- function(d1, d2) { z <- d1 * d2; ifelse(z > 0, 2 * z / (d1 + d2), 0) }            # harmonic mean; 0 at a local extremum
endsl <- function(d1, d2) { m <- (3 * d1 - d2) / 2; m <- ifelse(m * d1 <= 0, 0, m); ifelse(d1 * d2 <= 0 & abs(m) > 3 * abs(d1), 3 * d1, m) }   # one-sided at a part's ends
dsl <- function(y) { lo <- if (y >= 2014) 2014 else 1992; hi <- if (y >= 2014) 2025 else 2013
  if (y == lo) endsl(lt(y + 1) - lt(y), lt(y + 2) - lt(y + 1)) else if (y == hi) endsl(lt(y) - lt(y - 1), lt(y - 1) - lt(y - 2)) else slope(lt(y) - lt(y - 1), lt(y + 1) - lt(y)) }
pch <- function(p) { a <- floor(p); u <- p - a; x0 <- lt(a); x1 <- lt(a + 1); if (is.null(S[[as.character(a)]])) S[[as.character(a)]] <<- list(dsl(a), dsl(a + 1)); s <- S[[as.character(a)]]
  x <- (2 * u^3 - 3 * u^2 + 1) * x0 + (u^3 - 2 * u^2 + u) * s[[1]] + (3 * u^2 - 2 * u^3) * x1 + (u^3 - u^2) * s[[2]]
  stopifnot(all(x >= pmin(x0, x1) - 1e-9), all(x <= pmax(x0, x1) + 1e-9)); x }                # monotone: no overshoot
S <- list()
stopifnot(max(abs(slope(c(1, -1, 2), c(1, 1, 2)) - c(1, 0, 2))) < 1e-12)
map_img <- function(p) { x <- pch(p); ix <- cls * NLUT + pmin(as.integer(x * (NLUT - 1) + 0.5), NLUT - 1L) + 1L; image_read(array(LUTR[, ix], dim = c(3, W2, MAP_H2))) }
for (i in which(cl$mv & !duplicated(fp))) { image_write(frame_img(cl$p[i], cl$y[i], cl$w[i], NA, 0), fp[i]); if (i %% 12 == 0) { S <- S[names(S) %in% as.character(floor(cl$p[i]))]; L <- L[as.integer(names(L)) >= floor(cl$p[i]) - 2]; gc(FALSE) } }
# --- encode and measure -------------------------------------------------------
x22 <- readLines("R/22_encode_variants.R", encoding = "UTF-8"); eval(parse(text = x22[grep("^mk <- ", x22):grep("^ser <- ", x22)]))
E <- list(a = list("14", "bframes=0:mbtree=0:weightp=0", NULL), b = list("14", "bframes=0:mbtree=0:weightp=0", "grain")); K <- list(linear = fl, pchip = fp)
pv <- c(NA, head(cl$p, -1)); mv <- !is.na(cl$p) & !is.na(pv) & abs(cl$p - pv - 1 / 12) < 1e-6; ph <- round((cl$p - floor(cl$p)) * 12); ph[which(ph == 0)] <- 12; part <- 1 + (cl$p >= 2014)
out <- list()
for (k in names(K)) { s <- ser(K[[k]])
  for (e in names(E)) { m <- file.path(OUT_DIR, sprintf("test_%s_%s.mp4", k, e)); ffmpeg_encode(K[[k]], m, FPS, crf = E[[e]][[1]], xp = E[[e]][[2]], tune = E[[e]][[3]])
    d <- file.path(TD, "d23"); unlink(d, recursive = TRUE); invisible(utils::capture.output(dec <- av_video_images(m, d, "png"))); if (length(dec) == 151) { stopifnot(mean(abs(lum(dec[151]) - lum(dec[150]))) == 0); dec <- dec[1:150] }; stopifnot(length(dec) == 150)
    x <- ser(dec); unlink(d, recursive = TRUE)
    for (z in 1:2) out[[length(out) + 1]] <- tibble(interp = k, enc = e, zone = c("near", "far")[z], part, ph, src = s[, z], dec = x[, z], mv) |> filter(mv) |> group_by(interp, enc, zone, part, ph) |> summarise(src = mean(src), dec = mean(dec), n = n(), .groups = "drop") |> mutate(bytes = file.size(m)) } }
r <- bind_rows(out); write_csv(r, file.path(PROC_DIR, "pchip_positions.csv")); options(width = 200)
print(as.data.frame(r |> group_by(interp, enc, part, zone) |> summarise(bytes = first(bytes), src_maxmin = max(src) / min(src), dec_maxmin = max(dec) / min(dec), ratio_mean = mean(dec) / mean(src), ratio_maxmin = max(dec / src) / min(dec / src), dec_first = dec[ph == 1] / mean(dec), dec_last = dec[ph == 12] / mean(dec), .groups = "drop") |> mutate(across(where(is.numeric), ~ round(.x, 2)))))
for (pt in 1:2) { cat("\nfar, part", pt, "\n"); print(as.data.frame(r |> filter(part == pt, zone == "far") |> transmute(ph, v = paste(interp, enc, sep = "_"), src = round(src, 3), dec = round(dec, 3)) |> tidyr::pivot_wider(names_from = v, values_from = c(src, dec)) |> select(-src_linear_b, -src_pchip_b))) }
