# ==============================================================================
# 06_test_frames.R
# RECORD ONLY: a test or diagnostic from development, kept as the record of what was tested (DESIGN.md).
# Not needed to render the film; its outputs are not published. Do not rerun as part of the pipeline.
# Renders four test frames (2011, 2012, 2013, 2014) of the Western Balkans
# crop with ONE fixed colour scale, plus texture diagnostics for 2012 vs 2013.
# Reads:  data/processed/wb_crop.tif, data/processed/wb_adm0.gpkg
# Writes: output/frame_<year>.png (2000 px), output/frames_2011_2014.png,
#         output/diff_2013_minus_2012.png, data/processed/frame_scale.json,
#         data/processed/texture_2011_2014.csv
# Scale: asinh(value). Limits fixed from the POOLED 1992–2025 distribution of
#   all cells in the 13–24°E, 39–47°N window: lower = asinh(0) = 0, upper =
#   asinh(q99.9 of pooled positive values); values above are clamped. The same
#   limits are used for every frame.
# Texture diagnostics (within the six analysis countries + HRV, land cells):
#   share of cells lit (>0), number of distinct values, share of lit cells whose
#   value is an integer, and global Moran's I (rook) of asinh values.
# Test frames only — no animation.
# Run from the piece root:  Rscript R/06_test_frames.R
# ==============================================================================
source("C:/Users/plato/Documents/kosovo-economy/ntl-timelapse/R/01_functions.R")
suppressWarnings(suppressMessages({ library(showtext); library(patchwork) }))
font_add_google("Source Sans 3", "ss3"); showtext_auto(); showtext_opts(dpi = 300)

s <- rast(file.path(PROC_DIR, "wb_crop.tif"))
stopifnot(nlyr(s) == 34, identical(names(s), paste0("y", YEARS)))
stopifnot(crs(s, describe = TRUE)$code == "4326")
adm0 <- st_read(file.path(PROC_DIR, "wb_adm0.gpkg"), quiet = TRUE)

# --- pooled scale ------------------------------------------------------------
v   <- values(s, mat = FALSE)
v   <- v[!is.na(v)]
pos <- v[v > 0]
q999 <- unname(quantile(pos, 0.999))
scale_info <- list(transform = "asinh", lower_raw = 0, upper_raw = q999,
                   lower = 0, upper = asinh(q999),
                   pooled_cells = length(v), pooled_positive = length(pos),
                   pooled_max = max(v), pooled_q99 = unname(quantile(pos, 0.99)),
                   pooled_q50_positive = unname(median(pos)))
write_json(scale_info, file.path(PROC_DIR, "frame_scale.json"), auto_unbox = TRUE, digits = NA, pretty = TRUE)
rm(v, pos); invisible(gc())

frame_years <- 2011:2014
ramp <- c("#000000", "#2B1B0E", "#7A3E14", rust, "#F2B66D", "#FFF4D6")

frame_plot <- function(yr) {
  r  <- s[[paste0("y", yr)]]
  df <- as.data.frame(r, xy = TRUE, na.rm = FALSE) |> setNames(c("x", "y", "v")) |>
    mutate(a = pmin(asinh(pmax(v, 0)), scale_info$upper))
  ggplot(df) + geom_raster(aes(x, y, fill = a)) +
    geom_sf(data = adm0, fill = NA, colour = "#6E7F99", linewidth = 0.15) +
    scale_fill_gradientn(colours = ramp, limits = c(0, scale_info$upper),
                         na.value = grey_na, guide = "none") +
    coord_sf(xlim = c(13, 24), ylim = c(39, 47), expand = FALSE) +
    labs(title = as.character(yr)) +
    theme_void(base_family = "ss3") +
    theme(plot.title = element_text(colour = ink, face = "bold", hjust = 0.02, size = 11))
}

frames <- lapply(frame_years, frame_plot)
for (i in seq_along(frame_years)) {
  ggsave(file.path(OUT_DIR, sprintf("frame_%d.png", frame_years[i])), frames[[i]],
         width = 2000 / 300, height = 2000 / 300,   # 11° x 8° at ~43°N is ~square
         dpi = 300, bg = off)
}
cap <- sprintf("Fixed scale: asinh, limits 0 to asinh(%.1f) = %.2f (99.9th pct of pooled positive cells, 1992–2025, crop window). Source: Chiovelli et al. (2026), Zenodo 20558766  |  Analysis: Plator Krasniqi",
               scale_info$upper_raw, scale_info$upper)
grid <- wrap_plots(frames, ncol = 2) +
  plot_annotation(title = "bloomtopcode_fix test frames, 2011–2014",
                  caption = paste(strwrap(cap, 140), collapse = "\n"),
                  theme = theme(text = element_text(family = "ss3", colour = ink),
                                plot.caption = element_text(colour = subc, size = 7)))
ggsave(file.path(OUT_DIR, "frames_2011_2014.png"), grid, width = 2000 / 300, height = 1700 / 300,
       dpi = 300, bg = off)

# --- difference map 2013 - 2012 (asinh units) --------------------------------
d  <- asinh(clamp(s[["y2013"]], lower = 0)) - asinh(clamp(s[["y2012"]], lower = 0))
dd <- as.data.frame(d, xy = TRUE) |> setNames(c("x", "y", "d"))
lim <- unname(quantile(abs(dd$d), 0.999, na.rm = TRUE))
pd <- ggplot(dd) + geom_raster(aes(x, y, fill = pmax(pmin(d, lim), -lim))) +
  geom_sf(data = adm0, fill = NA, colour = ink, linewidth = 0.15) +
  scale_fill_gradient2(low = navy, mid = off, high = rust, midpoint = 0, limits = c(-lim, lim),
                       name = "asinh(2013) −\nasinh(2012)") +
  coord_sf(xlim = c(13, 24), ylim = c(39, 47), expand = FALSE) +
  labs(title = "Change 2012 → 2013, asinh units") +
  theme_void(base_family = "ss3") +
  theme(plot.title = element_text(colour = ink, face = "bold"),
        legend.title = element_text(colour = subc, size = 7), legend.text = element_text(colour = subc, size = 6))
ggsave(file.path(OUT_DIR, "diff_2013_minus_2012.png"), pd, width = 2000 / 300, height = 1500 / 300,
       dpi = 300, bg = off)

# --- texture diagnostics -----------------------------------------------------
zone <- rasterize(vect(adm0), s[[1]], field = 1)
tex <- lapply(frame_years, function(yr) {
  r  <- mask(s[[paste0("y", yr)]], zone)
  x  <- values(r, mat = FALSE); x <- x[!is.na(x)]
  lit <- x[x > 0]
  tibble(year = yr, land_cells = length(x),
         share_lit = mean(x > 0),
         distinct_values = length(unique(x)),
         share_lit_integer = mean(lit == round(lit)),
         median_lit = median(lit), p99_lit = unname(quantile(lit, 0.99)),
         max = max(x),
         morans_i = autocor(asinh(clamp(r, lower = 0)), method = "moran", global = TRUE)[[1]])
}) |> bind_rows()
write_csv(tex, file.path(PROC_DIR, "texture_2011_2014.csv"))

options(width = 200)
cat("\n--- fixed scale (pooled 1992–2025, crop window) ---\n"); str(scale_info)
cat("\n--- texture, land cells of the seven ADM0 polygons ---\n")
print(tex |> mutate(across(where(is.double), \(x) signif(x, 4))))
