# ==============================================================================
# 01_functions.R  —  Shared constants and helpers for the night-lights timelapse
# film (Part 1 harmonised DMSP 1992-2013, Part 2 NASA Black Marble VNP46A4 2014-2025).
# Source: Chiovelli, Michalopoulos, Papaioannou & Regan, "Harmonized Nighttime
#   Lights, 1992–2025", Zenodo record 20558766 (CC-BY-4.0), file
#   bloomtopcode_fix.zip. Borders: geoBoundaries gbOpen ADM0, pinned commit.
# Sourced by every numbered script; NOT runnable on its own.
# ==============================================================================
suppressWarnings(suppressMessages({
  library(dplyr); library(tidyr); library(readr); library(ggplot2)
  library(terra); library(sf); library(curl); library(jsonlite)
}))

if (getRversion() < "4.5.0") stop("Requires R >= 4.5.0; running ", getRversion())

PROJ     <- "C:/Users/plato/Documents/kosovo-economy/ntl-timelapse"
DATA_DIR <- file.path(PROJ, "data")              # gitignored (see repo .gitignore)
RAW_DIR  <- file.path(DATA_DIR, "raw")
UNZ_DIR  <- file.path(RAW_DIR, "bloomtopcode_fix")
PROC_DIR <- file.path(DATA_DIR, "processed")
OUT_DIR  <- file.path(PROJ, "output")
for (d in c(RAW_DIR, PROC_DIR, OUT_DIR)) dir.create(d, recursive = TRUE, showWarnings = FALSE)

POLITE_SLEEP <- 2   # house rule §5

# --- Zenodo ------------------------------------------------------------------
ZEN_RECORD <- "20558766"
ZEN_FILE   <- "bloomtopcode_fix.zip"
ZEN_URL    <- sprintf("https://zenodo.org/api/records/%s/files/%s/content", ZEN_RECORD, ZEN_FILE)
ZEN_API    <- sprintf("https://zenodo.org/api/records/%s", ZEN_RECORD)
ZIP_OUT    <- file.path(RAW_DIR, ZEN_FILE)

YEARS <- 1992:2025

# --- geoBoundaries ADM0, pinned to the commit used elsewhere in the repo ------
GB_SHA  <- "9469f09"
ISO_WB  <- c("XKX", "ALB", "SRB", "MNE", "MKD", "BIH")   # analysis set
ISO_CTX <- c("HRV")                                     # context only
# Display / land mask only (Phase 1b): the rest of the land in the 13–24°E,
# 39–47°N window. Never summed, never in the panel.
ISO_DISP <- c("ITA", "GRC", "ROU", "HUN", "BGR", "SVN", "AUT")
gb_url  <- function(iso) sprintf(
  "https://github.com/wmgeolab/geoBoundaries/raw/%s/releaseData/gbOpen/%s/ADM0/geoBoundaries-%s-ADM0.geojson",
  GB_SHA, iso, iso)

# House-style names (source codes stay as published; this is the lookup)
HOUSE_NAME <- c(XKX = "Kosova", ALB = "Albania", SRB = "Serbia", MNE = "Montenegro",
                MKD = "North Macedonia", BIH = "Bosnia and Herzegovina", HRV = "Croatia")

# Western Balkans crop window (lon/lat)
WB_EXT <- terra::ext(13, 24, 39, 47)

# Rural strips ~0.3° either side of four borders (hand-placed; used by 07_, 08_).
# wb_side = TRUE for the WB6 side of each pair.
FLOOR_BOXES <- tibble::tribble(
  ~box,            ~border,   ~wb_side, ~xmin, ~xmax, ~ymin, ~ymax,
  "SRB_Banat",     "SRB|ROU", TRUE,     20.9,  21.2,  45.0,  45.4,
  "ROU_Banat",     "SRB|ROU", FALSE,    21.6,  21.9,  45.0,  45.4,
  "SRB_Vojvodina", "SRB|HUN", TRUE,     19.5,  19.9,  45.9,  46.1,
  "HUN_south",     "SRB|HUN", FALSE,    19.5,  19.9,  46.25, 46.45,
  "MKD_east",      "MKD|BGR", TRUE,     22.6,  22.9,  41.4,  41.8,
  "BGR_west",      "MKD|BGR", FALSE,    23.1,  23.4,  41.4,  41.8,
  "ALB_south",     "ALB|GRC", TRUE,     20.2,  20.5,  39.9,  40.2,
  "GRC_northwest", "ALB|GRC", FALSE,    20.7,  21.0,  39.6,  39.85)

# Zone raster on the crop grid: one integer per ADM0 polygon, XKX rasterized
# last so it takes any SRB|XKX overlap sliver (see 05_build_sol.R header).
make_zone <- function(adm0, template) {
  ord  <- c("HRV", "BIH", "MNE", "ALB", "MKD", "SRB", "XKX")
  adm0 <- adm0[match(ord, adm0$iso), ]
  adm0$zone <- seq_len(nrow(adm0))
  list(zone = rasterize(vect(adm0), template, field = "zone"),
       key  = sf::st_drop_geometry(adm0)[, c("zone", "iso", "name", "context_only")])
}

# --- house figure palette (§6) -------------------------------------------------
navy <- "#1A4E8A"; rust <- "#C0552E"; off <- "#F7F5F2"; grey_na <- "#C4C4BD"
ink  <- "#23282D"; subc <- "#5C636B"; gridc <- "#E4E4E0"

# Map each unzipped raster to its year; errors if a file has no parsable year.
list_year_rasters <- function(dir = UNZ_DIR) {
  f <- list.files(dir, pattern = "[.]tiff?$", recursive = TRUE, full.names = TRUE, ignore.case = TRUE)
  yr <- as.integer(regmatches(basename(f), regexpr("(19|20)[0-9]{2}", basename(f))))
  if (length(yr) != length(f)) stop("Could not parse a year from: ",
                                    paste(basename(f)[!grepl("(19|20)[0-9]{2}", basename(f))], collapse = ", "))
  tibble(year = yr, file = f) |> arrange(year)
}

# NASA Earthdata token: Windows USER environment variable BEARER_NASA. A process
# started before the variable was set does not inherit it, so fall back to the
# user environment in the registry. Never print the value.
nasa_token <- function() {
  tok <- Sys.getenv("BEARER_NASA")
  if (!nzchar(tok)) tok <- tryCatch(readRegistry("Environment", "HCU")[["BEARER_NASA"]], error = function(e) "")
  if (is.null(tok) || !nzchar(tok)) stop("BEARER_NASA is not set as a Windows user environment variable.")
  trimws(tok)
}
# --- ffmpeg encode (winget Gyan.FFmpeg), PNG frames -> H.264 -------------------
# CRF 16, keyframes only at scene cuts (keyint 999), yuv420p, BT.709, faststart.
# Frames are hard-linked into a numbered sequence, so repeats cost nothing.
# fkf: optional -force_key_frames value (e.g. timestamps of hard cuts; added for draft 5).
# keyframe_types(): picture type per decoded frame, from ffprobe next to the ffmpeg used.
ffmpeg_encode <- function(ff, out, fps = 30L, crf = "16", xp = "", tune = NULL, fkf = NULL) {
  exe <- Sys.which("ffmpeg"); if (!nzchar(exe)) exe <- Sys.glob(file.path(Sys.getenv("LOCALAPPDATA"), "Microsoft/WinGet/Packages/Gyan.FFmpeg*/ffmpeg-*/bin/ffmpeg.exe"))[1]
  stopifnot(!is.na(exe), file.exists(exe), file.exists(ff)); d <- file.path(dirname(ff[1]), "seq"); unlink(d, recursive = TRUE); dir.create(d); stopifnot(file.link(ff, file.path(d, sprintf("f%05d.png", seq_along(ff)))))
  st <- system2(exe, c("-y", "-hide_banner", "-loglevel", "error", "-framerate", fps, "-i", shQuote(file.path(d, "f%05d.png")), "-vf", "scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p",
    "-c:v", "libx264", "-preset", "slow", "-crf", crf, if (!is.null(tune)) c("-tune", tune), if (!is.null(fkf)) c("-force_key_frames", fkf), "-x264-params", paste0("keyint=999:min-keyint=1:scenecut=40:colorprim=bt709:transfer=bt709:colormatrix=bt709", if (nzchar(xp)) paste0(":", xp)), "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv", "-movflags", "+faststart", shQuote(out)))
  unlink(d, recursive = TRUE); stopifnot(st == 0, file.exists(out)); invisible(exe)
}
keyframe_types <- function(mp4) {
  exe <- Sys.which("ffprobe"); if (!nzchar(exe)) exe <- Sys.glob(file.path(Sys.getenv("LOCALAPPDATA"), "Microsoft/WinGet/Packages/Gyan.FFmpeg*/ffmpeg-*/bin/ffprobe.exe"))[1]
  stopifnot(!is.na(exe), file.exists(exe), file.exists(mp4))
  x <- system2(exe, c("-v", "error", "-select_streams", "v:0", "-show_entries", "frame=pict_type", "-of", "csv=p=0", shQuote(mp4)), stdout = TRUE)
  trimws(x[nzchar(trimws(x))])
}
