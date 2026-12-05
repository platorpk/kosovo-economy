# Ballkani Perëndimor natën — Western Balkans at night, 1992–2025

A short film of night-time lights across the six Western Balkan countries (Albania, Bosnia and
Herzegovina, Kosova, Montenegro, North Macedonia and Serbia), in two parts built from two different
satellite records.

**The film shows where light is seen from space, year by year, in two parts that cannot be compared
with each other: harmonised DMSP data for 1992–2013 and NASA Black Marble (VIIRS) for 2014–2025.
It makes no growth claim for any country, and the light it shows is not a measure of prosperity.**

<img src="output/ntl_cover_2013.png" width="400" alt="Cover still: the Western Balkans at night, 2012–2013 average">

Film: [`output/ntl_timelapse.mp4`](output/ntl_timelapse.mp4) (1080 × 1350, H.264).

## What the film shows

- **Part 1, 1992–2013:** the harmonised night-lights series of Chiovelli et al. (2026), corrected for
  blooming and top-coding (`bloomtopcode_fix`). Each frame is a 3-year centred average, and the year
  label on screen names the years averaged ("1998–2000"; "1992–1993" and "2012–2013" at the ends).
- **A title card at the seam:** "From 2014: a different sensor and data product. Brightness before and
  after this point is not comparable."
- **Part 2, 2014–2025:** NASA Black Marble VNP46A4, the annual near-nadir snow-free composite
  (`NearNadir_Composite_Snow_Free`), one year per frame.
- Each part has its own fixed colour scale (asinh of the value, capped at the part's pooled 99.9th
  percentile), so brightness is comparable across years within a part and never across the seam.
- The six countries are drawn at full brightness. Neighbouring countries are dimmed and drawn in a cool
  blue-grey, and the film says so on screen. The dimming is a display choice: it does not mean the
  neighbours are darker.
- On-screen notes at 2021 and 2025 (see below). Each part carries a sensor tag ("DMSP satellites,
  harmonised" / "VIIRS, NASA Black Marble").

## Data sources (all open)

- **Chiovelli, G., Michalopoulos, S., Papaioannou, E. and Regan, T. (2026).** "Illuminating the Global
  South." *The Economic Journal*, 136(680), 2822–2853. doi:[10.1093/ej/ueaf134](https://doi.org/10.1093/ej/ueaf134).
  Dataset: Chiovelli, Michalopoulos, Papaioannou and Regan, *Harmonized Nighttime Lights, 1992–2025*,
  Zenodo, doi:[10.5281/zenodo.20558766](https://doi.org/10.5281/zenodo.20558766), licence CC BY 4.0. File used:
  `bloomtopcode_fix.zip` (`DMSP<year>_bltcfix.tif`), MD5 checked against the record. Only 1992–2013 is
  used in the film.
- **NASA Black Marble VNP46A4, Collection 2** (VIIRS/NPP Lunar BRDF-Adjusted Nighttime Lights Yearly L3
  Global 15 arc second Linear Lat Lon Grid, version 002), NASA LAADS DAAC,
  doi:[10.5067/VIIRS/VNP46A4.002](https://doi.org/10.5067/VIIRS/VNP46A4.002). Layer
  `NearNadir_Composite_Snow_Free`, nW/(cm² sr), 2014–2025. Product name, version and DOI are taken from the
  granule metadata of the downloaded tiles.
- **geoBoundaries** gbOpen ADM0 boundaries, pinned to commit `9469f09`, for the six countries, Croatia
  and the display neighbours.

Deliberately not used: the harmonised series for 2014–2025 (see the next section).

## Why the film switches source at 2014

In the harmonised series the years from 2014 are not DMSP observations. The authors predict DMSP-like
values from VIIRS with an extremely randomised trees model trained on 2013, the one full year in which
both sensors overlap (Chiovelli et al. 2026, section 1.2.1). Over the Western Balkans those predicted
years show a near-complete floor of low positive values: from 2014 almost every land cell in the six
countries is above zero, and the floor stops at some national borders (Romania, Hungary, Bulgaria). The
published code is consistent with this — the model takes a world-region input and rounds its
predictions to whole numbers — but which countries fall in which region was not verified here
(`DESIGN.md`, section 1.2). With a threshold the floor was smaller, but the change in texture at
the seam remained, and a large share of genuinely lit 1992–2013 cells was lost (`DESIGN.md`, section 2).

So the film uses the harmonised DMSP series up to 2013 and NASA Black Marble directly from 2014, each on
its own scale, with a title card between them. No line, index or growth figure spans the seam.

## Method

1. `R/02_pull_zenodo.R`, `R/03_pull_geoboundaries.R`, `R/10_pull_blackmarble.R` — downloads, saved raw
   before parsing; MD5 check for the Zenodo zip; 2-second delay between requests.
2. `R/04_inventory.R`, `R/05_build_sol.R` — inventory of the rasters and the crop to the window
   (13–24°E, 39–47°N).
3. `R/11_part1_check.R`, `R/14_part2_check.R` — country series per part (mean brightness per land cell;
   `data/processed/panel_part1.csv`, `panel_part2.csv`) and year-on-year changes.
4. `R/14_part2_check.R`, then `R/12_part_frames.R` — the fixed colour limit of each part (12 reads the
   Part 2 outputs of 14, so 14 runs first).
5. `R/14b_part2_jumps.R`, `R/14d_part2_bright_floor.R` — the 2021 and 2025 checks behind the notes.
6. `R/15_animation.R` — renders the film; `R/16_cover_seam.R` renders the cover.

**3-year averaging in Part 1, and why.** The control countries outside the six (Italy, Greece, Austria,
Slovenia, Hungary) also jump in 1993, 1995, 1998 and 2006, in the same direction as the six
(`R/13_part1_controls.R`). That is consistent with a shared sensor or processing component; it does not
identify one. A 3-year centred average spreads these jumps over neighbouring years rather than removing
them, and the year label names the averaging window so that no frame is read as a single year.

**The 2021 and 2025 notes, and why.** In Black Marble, measured brightness rises in 2021 and again in 2025
in most of the 14 countries in the window, including the EU neighbours, and the share of cells above zero
rises from 2021. The platform code, quality flags and observation counts do not change. Restricting the
comparison to cells that were already bright in 2014, or applying a floor, leaves both rises smaller but
still present (`DESIGN.md`, sections 7 and 8). The cause is not identified, so the film says exactly
that: "measured brightness jumps across most of the region, EU neighbours included. Cause not
identified." The script checks this wording against the data before it renders.

**Light per area is not prosperity, and it is not comparable in level between countries.** Mean
brightness per land cell depends on how densely a country is settled, its terrain, its share of empty
mountain land and how a sensor records dim cells, as much as on economic activity. Henderson, Storeygard
and Weil (2012) develop a statistical framework that uses night lights to augment official measures of
income *growth*, combined with national accounts; this film makes no such estimate, for any country.

The film carries no panel or chart. The country series in `data/processed/` and the panel code in
`R/15_animation.R` are published as supporting material; an earlier draft drew them, and a cold-context
review found that their separate scales exaggerated the 2014–2025 slopes (`DESIGN.md`, section 9).

## Reproduce

- R ≥ 4.5. Packages: `dplyr`, `tidyr`, `readr`, `ggplot2`, `terra`, `sf`, `curl`, `jsonlite`,
  `showtext`, `magick`, `av`, `patchwork`, `blackmarbler`. Encoding uses `ffmpeg` (called from R).
- Set `PROJ` in `R/01_functions.R` (and the `source()` path at the top of each script) to your checkout.
- **NASA Earthdata token:** create a token at NASA Earthdata and store it as the user environment variable
  `BEARER_NASA` (on Windows: a user variable; the script reads it from the environment or the registry and
  never prints it). LAADS refused downloads until the Earthdata profile's **Organization** field was filled
  in.
- Run from the piece root, in order:

```
Rscript R/02_pull_zenodo.R
Rscript R/03_pull_geoboundaries.R
Rscript R/04_inventory.R
Rscript R/05_build_sol.R
Rscript R/10_pull_blackmarble.R
Rscript R/11_part1_check.R
Rscript R/14_part2_check.R
Rscript R/12_part_frames.R
Rscript R/14b_part2_jumps.R
Rscript R/14d_part2_bright_floor.R
Rscript R/15_animation.R linear dry-run
Rscript R/15_animation.R linear
Rscript R/16_cover_seam.R
```

`R/13_part1_controls.R`, `R/14a_fill_check.R` and `R/14c_part2_layer.R` are checks behind statements in
this README and `DESIGN.md`. Scripts marked RECORD ONLY in their headers are tests from development and
are not part of the pipeline. Downloads and intermediate files under `data/` are not published (see
`.gitignore`).

## Outputs

- `output/ntl_timelapse.mp4` — the film.
- `output/ntl_cover_2013.png` — cover still (the 2012–2013 average frame).
- `data/processed/panel_part1.csv`, `data/processed/panel_part2.csv` — mean brightness per land cell by
  country and year, Part 1 (with its 3-year average) and Part 2; supporting material, not shown in the film.
- `DESIGN.md` — the full design record: every test, decision and review.

## Limitations

- **The two parts are not comparable.** Different sensors, different products, different units and
  different colour scales. A brighter or darker look at the seam is not a change on the ground.
- **Brightness conflates channels.** It mixes population, settlement pattern, electrification, street
  lighting technology and economic activity; separating them needs data on each (population grids,
  electricity use, lighting inventories). Changes to LED lighting, for instance, can alter measured
  radiance without any change in activity.
- **Shared jumps are unexplained.** Part 1 jumps in 1993, 1995, 1998 and 2006 and Part 2 rises in 2021 and
  2025 also appear in countries outside the six. They are shown as measured, flagged (Part 2) or spread by
  averaging (Part 1), and not corrected.
- **Averaging blurs timing.** A 3-year window can make a single bad year look better than it was, or move
  a change into the neighbouring frames; the year label names the window for this reason.
- **Display choices are not measurement.** The colour limits, the asinh scale, the glow, the upsampling
  and the dimming of neighbours are display only; nothing on screen is a number.
- **Region membership in the harmonised model is not verified** (which countries the model groups
  together), so the 2014+ floor in that series is described, not explained.
- **Neighbours are window-clipped.** Countries outside the six enter the 2021/2025 checks only with the
  part of their land inside the map window.

Design, decisions and verification by the author; code written with AI assistance (Claude Code). One
cold-context review of the film was run before publication.

Data: Chiovelli, Michalopoulos, Papaioannou & Regan (2026), CC BY 4.0; NASA Black Marble VNP46A4 (Collection 2);
geoBoundaries. Analysis: Plator Krasniqi.
