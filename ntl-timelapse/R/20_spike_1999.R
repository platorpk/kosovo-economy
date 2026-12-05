# ==============================================================================
# 20_spike_1999.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Explains the 0.97 map-area change at film position 1999.5 (frame 135, draft 3).
#   a) Where the pixels change, frame 134 -> 135, against the frames around it.
#   b) Whether the 1999 and 2000 three-year averages differ unusually.
# Reads existing frames and wb_crop.tif; renders no film frame.
# Writes: data/processed/spike_1999_{blocks,pairs}.csv, output/spike_1999.png
# Run from the piece root:  Rscript R/20_spike_1999.R
# ==============================================================================
options(ntl.lib = TRUE)
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/15_animation.R")
suppressWarnings(suppressMessages(library(patchwork)))
AD <- file.path(PROC_DIR, "anim"); L <- function(p) { a <- as.integer(image_data(image_read(file.path(AD, sprintf("%.4f_NA.png", p))), "rgb")); dim(a) <- c(1350, 1080, 3); (.2126 * a[, , 1] + .7152 * a[, , 2] + .0722 * a[, , 3])[1:1010, ] }
# label area: every pixel any of the year or subtitle overlays touches (2x overlay, halved)
am <- function(y) { x <- image_resize(year_o(y), "1080x1012!"); (matrix(as.integer(image_data(x, "rgba"))[, , 4], 1012) > 0)[1:1010, ] }
lab_m <- Reduce(`|`, lapply(1992:2013, am)); cat("label pixels", sum(lab_m), "share of map", round(mean(lab_m), 4), "\n")
o <- list(); for (Y in 1992:2012) { A <- L(Y + 5 / 12); B <- L(Y + 6 / 12); P <- L(Y + 4 / 12); d <- abs(B - A); d0 <- abs(A - P)
  o[[as.character(Y)]] <- tibble(from = Y, to = Y + 1, at_switch = mean(d), frame_before = mean(d0), label_part = sum(d[lab_m]) / length(d), rest_part = sum(d[!lab_m]) / length(d), rest_frame_before = sum(d0[!lab_m]) / length(d), px_gt20 = sum(d > 20), px_gt20_in_label = sum(d[lab_m] > 20))
  if (Y == 1999) { D <- d; Dl <- cut(row(d), c(0, 250, 500, 750, 1010)); } }
o <- bind_rows(o); s1a <- s1; r <- crop(s1a, map_ext, snap = "out"); w <- vect(land[land$wb6, ])
st <- function(y) mean(r[[paste0("y", smooth_years(y))]])
pairs <- bind_rows(lapply(1992:2012, function(y) { a <- mask(asinh(st(y)) / UP1, vect(land)); b <- mask(asinh(st(y + 1)) / UP1, vect(land)); d <- values(b - a, mat = FALSE); d <- d[!is.na(d)]; tibble(from = y, mean_abs = mean(abs(d)), mean_signed = mean(d), gt10 = mean(abs(d) > .1), max_abs = max(abs(d))) }))
o <- o |> left_join(pairs, by = "from"); stopifnot(!anyNA(o)); write_csv(o, file.path(PROC_DIR, "spike_1999_pairs.csv")); options(width = 200); print(as.data.frame(o |> mutate(across(where(is.numeric), ~ round(.x, 4)))))
cat("rank of 1999->2000 among", nrow(o), "pairs: at_switch", rank(-o$at_switch)[o$from == 1999], " rest_part", rank(-o$rest_part)[o$from == 1999], " data mean_abs", rank(-o$mean_abs)[o$from == 1999], "\n")
bk <- expand.grid(rb = 1:10, cb = 1:8) |> as_tibble() |> rowwise() |> mutate(m = sum(D[((rb - 1) * 101 + 1):(rb * 101), ((cb - 1) * 135 + 1):(cb * 135)])) |> ungroup() |> mutate(share = m / sum(m)) |> arrange(desc(share)); write_csv(bk, file.path(PROC_DIR, "spike_1999_blocks.csv")); print(head(bk, 6))
cat("bounding box of pixels changing > 20: rows", range(which(D > 20, arr.ind = TRUE)[, 1]), "cols", range(which(D > 20, arr.ind = TRUE)[, 2]), "\n")
f <- function(m, t, lim) { i <- seq(1, 1010, 2); j <- seq(1, 1080, 2); g <- expand.grid(y = i, x = j); g$v <- pmin(pmax(as.vector(m[i, j]), -lim), lim); ggplot(g, aes(x, -y, fill = v)) + geom_raster() + scale_fill_gradient2(low = navy, mid = "white", high = rust, limits = c(-lim, lim), name = NULL) + coord_fixed(expand = FALSE) + labs(title = t) + theme_void(base_family = "ss3", base_size = 9) + theme(legend.position = "bottom", legend.key.height = unit(2, "mm")) }
dm <- function(a, b) { t <- resample(asinh(st(b)) / UP1 - asinh(st(a)) / UP1, tmpl, method = "bilinear"); m <- matrix(values(t, mat = FALSE), nrow = MAP_H2, byrow = TRUE); m[!matrix(land_m, nrow = MAP_H2, byrow = TRUE)] <- 0; m[seq(1, 2019, 2) , seq(1, W2, 2)] }
p <- f(L(1999.5) - L(1999 + 5 / 12), "Rendered: frame 134 to 135", 60) + f(dm(1999, 2000), "Data: 2000 minus 1999 (3-year avg.)", .15) + f(dm(1998, 1999), "Data: 1999 minus 1998, same scale", .15) + f(dm(2000, 2001), "Data: 2001 minus 2000, same scale", .15) + plot_layout(ncol = 2) + plot_annotation(caption = "Source: Chiovelli, Michalopoulos, Papaioannou & Regan (2026)  |  Analysis: Plator Krasniqi", theme = theme(plot.background = element_rect(fill = "#F7F5F2", colour = NA), plot.caption = element_text(family = "ss3", size = 7)))
ggsave(file.path(OUT_DIR, "spike_1999.png"), p, width = 2000 / 300, height = 2100 / 300, dpi = 300, bg = "#F7F5F2")
