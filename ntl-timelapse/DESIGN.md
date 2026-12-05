# DESIGN - night-lights timelapse (ntl-timelapse)

Working design record, published with the piece as the full account of what was tested and decided.
The final film is draft 5 (section 9). Files named here that are not in the repository (test frames,
test clips, logs, intermediate tables, everything under `data/` except the two panel CSVs) were working
outputs and are not published; the scripts that wrote them are marked RECORD ONLY or CHECK in their headers.
Earlier sections are kept as the record and are partly superseded by later ones, as each section says.

## 0. Decision (Plator, 2026-12-02): no threshold, a film in two parts

- **Part 1:** harmonised `bloomtopcode_fix`, 1992-2013, k = 0.
- **Part 2:** NASA Black Marble VNP46A4, 2014-2025, on its own fixed scale.
- A seam title card separates the parts. No line, index or growth figure spans it.
- **Panel: no index** (Phase 1d). Average brightness per grid cell (country sum /
  cell count), log y-axis (no tick values since 2026-12-03, section 8), one line per country, separate y-axes for Part 1 and
  Part 2, gap at the seam. The index was rejected: every candidate base year is a
  conflict or post-conflict year for at least one country.
- **Part 1 scale:** asinh, upper limit = 99.9th percentile of the smoothed lit cells,
  1992-2013 (`frame_scale_part1.json`). Part 2 gets its own pooled 2014-2025 limit.
- **Dimming:** (d) cool ramp (navy to pale blue-grey) outside the six, intensity x 0.4
  before the ramp, accepted 2026-12-03; also rendered next to (a) warm x 0.25 (`part1_2013_dimming_ad.png`).
  Part 2 frames use (d).
- **Panel title (Part 1):** "3-year centred average (2-year at ends)". Part 2 is annual, subtitle "annual composite".
- **No Kosova 2014-2025 multiple on any frame or panel label** (decision 2026-12-03).
- **Part 1 smoothing:** 3-year centred average, for frames and panel; 1992 and 2013
  average the two available years. On-screen line under the year names
  the years averaged ("average of 1993-1995"; "1992-1993" and "2012-2013" at the ends). **Reason:** control countries outside the six (ITA,
  GRC, AUT, SVN, HUN) also jump in 1993, 1995, 1998 and 2006, in the same direction
  (`part1_controls_summary.csv`). That is consistent with a shared sensor or
  processing component; it does not identify one.

**Why k = 1 was rejected**
- The texture seam remains (`output/style_seam_zoom_k1_k2.png`).
- Serbia|Romania and Serbia|Hungary still widen (`threshold_border.csv`).
- About 30% of WB6 lit DMSP cell-years are lost (`threshold_dmsp_loss.csv`).
- The code for 2024-25 is not in the repository at the commit read (section 1.2).

**This section supersedes** the threshold choice in section 2, the one-series
seam handling in section 3, the panel metric and the single 0..asinh(123) scale
in section 4 (Part 2 has its own scale), and decisions 1-3 in section 6. Those
sections are kept as the record of what was tested.

---
## 1. Data

| Item | Value |
|---|---|
| Series | Chiovelli, Michalopoulos, Papaioannou & Regan, *Harmonized Nighttime Lights, 1992–2025*, Zenodo record 20558766, CC-BY-4.0 |
| File | `bloomtopcode_fix.zip`, which holds `DMSP<year>_bltcfix.tif` for 1992–2025. The MD5 matches Zenodo (`R/02_pull_zenodo.R`) |
| Paper | Chiovelli et al. (2026), "Illuminating the Global South", *The Economic Journal*, doi:10.1093/ej/ueaf134. Read 2026-12-05: section 1.2.1 describes the 2014+ values as DMSP-like predictions from VIIRS, an extremely randomised trees model trained on 2013 (cited in the README). |
| Code | `github.com/tannerregan/world_nightlights` at commit `bf1af16808786b1d2ba71445481104eeb6bf476b`. The files read are copied to `data/raw/world_nightlights_code/` |
| Grid | Global, 30″, EPSG:4326, INT4S, no nodata flag (sea = 0). Inventory: `data/processed/inventory.csv` |
| Borders | geoBoundaries gbOpen ADM0 at commit `9469f09`. The WB6 plus HRV are summed; ITA, GRC, ROU, HUN, BGR, SVN and AUT are used for display and the land mask only |

### 1.1 The sensor seam is 2013/14

Every file is named "DMSP", but the series changes method between 2013 and
2014. Up to 2013 the values are DMSP corrected for blooming and top-coding.
From 2014 they are VIIRS, downgraded to look like DMSP by an extra-trees
regression (ETR) that was trained on 2013. The inventory is consistent with this: the maximum
is capped at the same value every year to 2013, and takes different values
from 2014 (`inventory.csv`). The original brief expected the seam at 2012/13.

### 1.2 Why there is a 2014+ floor: confirmed in the code

In `code/downgrade_viirs.py` at `bf1af16`:

- `open_viirs_data()` reads a region raster and passes it as the feature
  `"AOI Regions"` (lines 41–42, 69–70).
- `train_ETR()` one-hot encodes it, `pd.get_dummies(df, columns=['AOI Regions'])`
  (line 241). `etr_predict_save()` does the same at prediction (line 338). The
  region therefore enters the model as a set of dummy variables.
- `write_predictions_to_raster()` bottom-codes at 0 and rounds to whole numbers:
  `dmsp_hat[(dmsp_hat<0)]=0` and `np.around(dmsp_hat, decimals=0)` (lines
  294–295). Any cell predicted at 0.5 or more is stored as 1.
- The regions are the 24 world regions listed in `code/_0_runme.py`. They are
  read from `source/admin_boundaries/world_regions.shp` (an ArcGIS world-regions
  layer, README line 103), selected by the `REGION` field (`prep_inputs.py`
  line 21). The list includes `'Southern Europe'` and `'Eastern Europe'`.

So, as written, the model can give dark cells a different predicted value in
each region, and the rounding turns a prediction of 0.5 or more into a floor of
1. The data show this pattern. From 2014 almost every WB6 land cell is above 0.
At k = 1 that share drops back near its 2013 level, so most of those cells hold
exactly 1. Across the ROU, HUN and BGR borders there is no such full floor
(`threshold_lit_share.csv`, `threshold_border.csv`).

**Not verified:** which countries `world_regions.shp` puts in "Southern Europe"
and which in "Eastern Europe". The shapefile is hosted on Google Drive and has
not been opened. The observed boundary (WB6 and GRC lit; ROU, HUN and BGR not)
fits the UN M49 grouping, but that is an inference. Open the shapefile before
stating the membership in anything public.

**Observed in the published code, not reconciled:**
- Line 245 builds `best_params` as a dict literal that contains
  `random_state=2406`. That is not valid Python, so the file as committed cannot
  run unchanged.
- The prediction loop covers 2014–2023 (line 383), yet the Zenodo record holds
  2024 and 2025. The zip lists those two files with 2026-06-10 timestamps
  against 2025-10 for the rest. The code that produced 2024–2025 is not this
  file as committed.

---

## 2. Threshold rule

**Rule:** for a chosen whole number k, every cell with value ≤ k is set to 0 in
**every** year 1992–2025. The same rule applies to the DMSP and the VIIRS-derived
years, so the map, the panel and any sum use one definition throughout.

Tested by `R/08_threshold_test.R` for k = 0 to 4:

| Check | Output |
|---|---|
| a) Share of lit land cells, 2012–2015, for the window and for the WB6 | `threshold_lit_share.csv` |
| b) Border strips (`FLOOR_BOXES`, shared with R/07): share lit on each side, and the gap (WB side minus other side) for 2013, 2014, 2015 and 2025 | `threshold_border.csv` |
| c) 1992–2013 lit cell-years, and their summed light, removed by the threshold | `threshold_dmsp_loss.csv` |
| d) Log change 2013→14 by country, against the largest year-on-year change in 2001–2020 | `threshold_seam_change.csv` |
| Country sums for every k and year (k = 0 reproduces `05_build_sol.R` exactly) | `sol_country_year_k.csv` |

**Decision pending (Plator):** the value of k. The test results and a
recommendation are in the Phase 1b report. The pipeline takes k as a parameter;
`R/09_style_frames.R` takes it as its first argument.

**What a threshold cannot fix:**
- From 2014 the texture changes. Isolated lit cells look blocky and square after
  upsampling, and lit areas are larger and more connected. DMSP blooms through
  2013 are soft and round. This shows at every k tested
  (`output/style_seam_zoom_k1_k2.png`). The seam stays visible in the animation
  whatever k is.
- The level shift in the country series at 2013→14 is smaller after the
  threshold but does not disappear (`threshold_seam_change.csv`).
- The Serbia | Hungary widening is present at k = 1 to 4, and Serbia | Romania
  still widens at k = 1
  (`threshold_border.csv`). The cause is not identified here.

---

## 3. Seam handling

- **Panel lines are broken at 2013/14.** The two segments, DMSP 1992–2013 and
  VIIRS-derived 2014–2025, are drawn as separate lines. A dashed hairline at
  2013.5 is labelled "satellite change".
- **No growth figures across the seam.** No percentage, index or "×-fold"
  number may span 2013→2014, in the animation, the caption or any accompanying
  text. Growth within a segment (e.g. 1992–2013) is allowed and must name the
  segment.
- The map itself is continuous: there is no fade to black and no title card at
  the seam. Whether to add an on-map note at 2014 is open (see §6).

---

## 4. Style

Implemented for test frames in `R/09_style_frames.R`; the constants live at the
top of that script.

**Canvas**
- 1080 × 1350 final. Rendered at 2160 × 2700 and downscaled with magick
  (house rule §6: render once, downscale the raster).
- Map in the top 75% (2025 px at 2×), edge to edge. The panel takes the bottom
  25%. The two are rendered separately at exact pixel sizes and stacked.
- Map extent 13–24°E. The latitude span is solved so the map fills its area
  with a cos(43°) aspect correction, giving about 39.23–46.77°N.

**Colour and layers**
- Background and sea: near-black navy `#0A1020`. Land: `#121B2F`, slightly
  lighter than the sea, from the 14 ADM0 polygons clipped to the window.
- Borders: white hairlines at 15% alpha.
- Light ramp: black → `#C0552E` (rust) → amber `#F2A541` → near-white `#FFF6E5`,
  in Lab space. Fixed scale: asinh(value) mapped onto 0 … asinh(123). The 123
  is the 99.9th percentile of pooled positive cells, 1992–2025, in the window
  (`frame_scale.json`, written by `R/06_test_frames.R`). It is the same for
  every frame. Values above it are clamped.
- Lights are added to the base colour with a screen blend.
- WB6 at full brightness. Outside the WB6, light is dimmed to about 40% in two
  steps: intensity × 0.6 before the ramp, colour × 0.667 after it. A single
  rgb × 0.4 turns the near-white end grey. If the 40% should be literal, this is
  a one-line change.
- Display only, never in any number: 3× bilinear upsample, bilinear resample to
  the pixel grid, then a Gaussian glow (σ = 7 px at 2×, added at 0.35 × to
  intensity before the ramp).

**Type** (Source Sans 3 throughout)
- Year counter: large, Light (weight 300), near-white, at the bottom-left of
  the map over the Tyrrhenian Sea.
- Country names only (WB6, house names: Kosova, Albania, Serbia, Montenegro,
  North Macedonia, Bosnia and Herzegovina), in bold light grey with a faint
  dark under-print. No city names. Positions are hand-set in `labels_df`.

**Panel**
- Proposed metric: mean brightness per land cell (country sum ÷ cell count) at
  the chosen k, on a log scale with no y-axis numbers. **To confirm.** The brief
  did not specify a metric.
- WB6 only: five countries in grey, Kosova in rust and labelled at the right end.
- Full lines are shown from the first frame. A vertical year marker with dots
  moves along them.
- Caption: `Source: Chiovelli, Michalopoulos, Papaioannou & Regan (2026),
  harmonised night lights; geoBoundaries  |  Analysis: Plator Krasniqi`.
- Background is navy, not the house `off` (§6). This piece is a dark-map design,
  which is a deliberate exception for this explainer.

**Timing** (not yet implemented)
- About 0.4 s per year, with crossfade tweens between years.
- Hold 1992 for 1.5 s and 2025 for 3 s.

---

## 5. Files

| Script | Role |
|---|---|
| `R/01_functions.R` | Constants, `FLOOR_BOXES`, `make_zone()`, palette; sourced only |
| `R/02_pull_zenodo.R` | Download, MD5 check, unzip |
| `R/03_pull_geoboundaries.R` | ADM0 for the WB6 plus HRV; display neighbours |
| `R/04_inventory.R` | Years, CRS, grid, value range; guards on year count and CRS |
| `R/05_build_sol.R` | Crop, country sums, 2008–2016 diagnostic chart |
| `R/06_test_frames.R` | Phase 1 plain test frames and pooled scale |
| `R/07_floor_check.R` | Border-strip floor check (k = 0) |
| `R/08_threshold_test.R` | Threshold test, k = 0 to 4 |
| `R/09_style_frames.R` | Style test frames: `Rscript R/09_style_frames.R <k> <year>...` |

---

## 6. Open decisions

1. The value of k (§2).
2. The panel metric (§4). Mean brightness per cell on a log scale is proposed.
3. Whether to add an on-map note at 2014 ("satellite change"), given that the
   texture seam stays visible at every k.
4. Whether the panel should show Croatia as context (it is excluded now).
5. Open `world_regions.shp` to confirm the region membership (§1.2) before any
   public text names it.
6. Read the paper's section on the VIIRS downgrade before writing about the
   method.

---

## 7. Phase 1c record

- **Black Marble pulled** (2026-12-02, LAADS only, no cloud host): 48 tiles, 2014-2025,
  Collection 2. Earlier refusals ended once the Earthdata profile's missing Organization
  field was filled in (author's finding). Token: Windows user variable `BEARER_NASA`.
  `blackmarbler` is not on the repository's package list; added at the author's request.
- **Part 1 seams** (`R/11_part1_check.R`, `part1_yoy.csv`). The authors' satellite
  list (`source_data_download.py`) describes the raw OLS series. The main series
  is built from `Harmonized_DN_NTL` (Li et al. 2020, `clean_dmsp.py`); its
  satellite per year is not verified. The top-coding reference image changes at
  1998, 2000, 2002, 2004, 2005, 2009 and 2012 (`topcoding_correction.py`,
  `unzip_rc_viirs()`); from 2012 it is VIIRS 2013.
- **Controls** (`R/13_part1_controls.R`, `part1_controls_summary.csv`): ITA, GRC, AUT,
  SVN and HUN, full national territory.
- **Fill value:** -999.9 is declared in the files and read as NaN; scale 1, offset 0 in all
  48 tiles; real fill cells exist and none leaks as negative; none on land
  (`R/14a_fill_check.R`, `part2_fill_check.csv`).
- **Part 2 shared jumps** (`R/14_part2_check.R`, `R/14b_part2_jumps.R`, `part2_yoy.csv`,
  `part2_jumps.csv`): 2021 and 2025 are up in all 14 window countries (neighbours as
  window-clipped land); 2025 is the largest change for the six
  and Croatia except Kosova (2021).
  The share of cells above 0 also rises from 2021. Platform code, quality flags and
  observation counts do not change. Consistent with a shared sensor or processing
  component; not identified, and it does not explain country differences. Open.
- **Part 2 frames:** `R/12_part_frames.R` (2014, 2025; single-year, own scale from
  `frame_scale_part2.json`; 2x bilinear upsample).
- **Layer verified** (`R/14c_part2_layer.R`): the tifs equal NearNadir_Composite_Snow_Free
  in every cell of all 12 years; no other composite matches. No re-extraction needed.
- **Fixed bright set and floors** (`R/14d_part2_bright_floor.R`): the > 5 nW set (2014) and
  floors of 1 and 2 nW make the 2021 and 2025 rises smaller but do not remove them. A floor of 0.5
  changes nothing. Tables: `part2_bright_yoy.csv`, `part2_floor*.csv`. Treatment: section 8.

---

## 8. Phase 2 decisions and spec (2026-12-03)

- **Part 2: no floor, annual data.** Reasons: a 0.5 nW floor changes nothing; 1 and 2 nW
  trim Kosova's 2021 and 2025 jumps only slightly while removing more 2014 light from
  Kosova than from any other country; the jumps are smaller in the fixed bright set but they
  stay shared, and it leaves out newly lit places by construction.
- **On-screen notes:** "2021: lights rise across most of the region, including EU
  neighbours" and the same sentence for 2025 (draft review; first draft: "the whole"). The cause is not identified. The film
  makes no growth claim for any country.
- **No y-axis tick values in either panel part;** axis label "log scale".
- **Floor results, Kosova:**

| Floor, nW | jump 2021 / 2025 | cells lit 2020 -> 2025 | 2014 light removed |
|---|---|---|---|
| 0.5 | +0.30 / +0.28 | 29% -> 72% | 0.0% |
| 1 | +0.29 / +0.24 | 15% -> 37% | 17.1% |
| 2 | +0.28 / +0.23 | 9% -> 21% | 31.4% |

**Notes: supporting check.** Log change in brightness, all land cells against the fixed
set of cells above 5 nW in 2014 (neighbours are window-clipped). The set leaves out newly
lit places, and choosing it on 2014 pulls later changes downward.

| Country | 2021 all | 2021 fixed | 2025 all | 2025 fixed |
|---|---|---|---|---|
| Kosova | +0.30 | +0.15 | +0.28 | +0.12 |
| Albania | +0.14 | +0.08 | +0.28 | +0.13 |
| North Macedonia | +0.12 | +0.03 | +0.29 | +0.14 |
| Montenegro | +0.10 | +0.05 | +0.23 | +0.09 |
| Bosnia and Herzegovina | +0.13 | +0.04 | +0.16 | +0.09 |
| Serbia | +0.07 | +0.01 | +0.09 | +0.04 |
| Croatia | +0.05 | -0.00 | +0.08 | +0.03 |
| Greece | +0.11 | +0.07 | +0.21 | +0.09 |
| Bulgaria | +0.09 | +0.03 | +0.19 | +0.08 |
| Italy | +0.05 | +0.01 | +0.12 | +0.06 |
| Romania | +0.12 | +0.04 | +0.12 | +0.06 |
| Austria | +0.10 | +0.06 | +0.02 | +0.05 |
| Hungary | +0.08 | +0.01 | +0.06 | +0.04 |
| Slovenia | +0.10 | +0.05 | +0.01 | +0.00 |

**Animation** (`R/15_animation.R`): 1080 x 1350, 30 fps, H.264. 1992 held 1.5 s; 0.4 s per
year, linear in asinh values; hard cut to the seam card (2.5 s) and to 2014; 2021 held an
extra 1.2 s; 2025 held 3 s; 2013 and 2014 rest 0.4 s. Year counter and subtitle change
midway through each crossfade; the marker moves continuously. The 2021 note stays up
through 2023 so it can be read. Lines grow with the marker in both parts. Source line on every
frame, ending "Analysis: Plator Krasniqi".

**Draft review (2026-12-03).** Part 2 panel title "Different satellite (VIIRS), own scale.
Annual composite." Legend "Grey: other five Western Balkan countries". Seam card "From
2014: a different satellite. Brightness before and after this point is not comparable."
Cover: map only, title "Western Balkans at night, 1992–2025", 2013 and 2025 versions
(`R/16_cover_seam.R`; extent narrowed to 39-47N). **Open:** which cover.

**Seam-limit test (not adopted, open).** `seam_limit_test.csv`; `seam_test_current.png`,
`seam_test_matched.png`. The matched limit equates the share of land pixels above
mid-ramp (asinh / limit > 0.5, before glow and dimming) in 2014 with 2013's. It makes
the parts look alike, not comparable.

**Decided 2026-12-03:** cover = the 2013 map (`output/ntl_cover_2013.png`). The Part 2
limit stays at 113.5 nW; the matched limit is rejected. This closes both open points above.

### Draft 3 style (decided 2026-12-03; supersedes the colours, glow and type in section 4)

- **Ramp:** the 2024 map's gold hues, placed at the same brightness as the rust ramp at
  every level (guarded to 0.5 of 255). Hue changes, the tone curve does not.
- **Not adopted: the old piece's gamma 0.40.** `western_balkans_nightlights` uses
  (log1p / log1p(limit))^0.40, which puts a 0.5 nW cell near 0.38 of the ramp (limit near
  100 nW assumed) against 0.09 here. It lifts dim cells, the ones the 2021 and 2025
  region-wide rises affect most, so it would exaggerate those rises.
- **Background:** sea, canvas and card `#000000`; land `#0C0F14`.
- **Borders:** outline of the six, white 70% alpha; inner borders 45%; others 15%.
  Simplified with `st_simplify`, 500 m, EPSG:3035, gaps under 25 km2 filled, **display
  only**. The light mask and every sum use the unsimplified borders.
- **Glow:** 0.20, sigma 4 at 2x. **Type:** year in Source Sans 3 semibold `#F0B429`;
  country names white with black halo.
- **Kosova's panel line is gold `#F0B429`: a deliberate exception to house rust, this
  piece only.** Reason: series continuity with `western_balkans_nightlights` and coherence
  with the gold map.
- Limits, dimming (d), notes, panel layout and wording: unchanged.

### Encoding (decided 2026-12-04; encoding work closed)

- **Master:** `output/ntl_timelapse_draft.mp4`, ffmpeg/x264 from the draft 4 PNG frames: CRF 14, `bframes=0:mbtree=0:weightp=0`,
  keyframes only at scene cuts (keyint 999), yuv420p, BT.709 tags, +faststart. About 12.4 MB for 21.8 s.
- **Why:** draft 4 at CRF 16 with x264 defaults pulsed once per year: the decoded change was about half the source's on the
  first frame after a year and above it on the frame where the next year arrives. The source frames are steady and a lossless
  encode is flat (max / min across positions 1.05-1.10), so the pulse is encoder error (`R/22_encode_variants.R`).
- **Platform simulation** (`R/24_platform_sim.R`, x264 defaults with B-frames, 4 Mbit/s target, came out at 3.3-3.5): after the
  pass, (a) CRF 14 is the most even master (max / min 1.39-1.44 Part 1, 2.28-2.44 Part 2), 33-37% less uneven than the
  lossless master after the same pass; CRF 12 and 10 lie between; draft 4 at CRF 16 is 29-68% more uneven. The pass puts the
  pulse back for every master, so a real upload is the final check. The simulation is an assumption about platforms.
- **Not adopted:** keyframe every 30 frames (pulses each second), `-tune grain` (flattest master but most temporal noise),
  PCHIP interpolation (makes the source pulse: cells that reverse stop at the year).
- **Kept:** `ntl_timelapse_draft4_crf16.mp4` (previous master), `ntl_timelapse_draft3.mp4`.

---

## 9. Cold review of draft 4 and draft 5 (2026-12-04)

### 9.1 Cold review (draft 4 CRF 14 master, read-only)

A reviewer with no prior context extracted the frames and checked every on-screen text
and visual implication. The main findings:

- The cold review found that the Part 2 panel exaggerated slopes: each part was stretched to
  the full panel height, so a given rise looked considerably steeper in Part 2 than in Part 1,
  and Kosova's line dominated the end of the film. That rise consists largely of dim cells
  crossing zero (section 8), which is the part this analysis cannot identify. Decision: the
  panel was removed from the film (2026-12-04); the country series remain in data/processed/
  for reference.
- **Notes read as a real-world change** ("lights rise"); the region-wide rise is not
  identified (section 7). They also said "including EU neighbours" over neighbours drawn
  at x 0.4 in a cool ramp, so the picture hid the rise the note asserted.
- **Dimmed neighbours carried no key:** gold six against blue-grey neighbours reads as a
  level difference.
- **The Part 1 year label misdated the 3-year average.** Kosova's raw value falls from 1.45
  (1998) to 1.09 (1999), but the frame labelled "1999" (1998-2000 average, 1.47) was brighter
  than the one labelled "1998" (1.24). The only cue was a ~5 px subtitle at phone size.
- **The seam card was short** (2.5 s for 17 words) and said "a different satellite";
  Part 2 is a different sensor *and* a different data product. After it, nothing on screen
  named the sensor. 2014 looks much dimmer than 2013.
- **Legibility at ~400 px wide:** panel titles, axis labels, "log scale", the panel's Kosova
  label, the legend, the source line and the year subtitle were 3-5 px; notes and card about
  7-8 px. Every panel caveat was unreadable on a phone.
- **Cover:** undated 2013 map under "1992-2025".
- All on-screen texts used "Kosova"; no "Kosovo" anywhere.

### 9.2 Decisions (Plator, 2026-12-04): draft 5, no new data work

1. **No panel in the film.** The map fills the 1080 x 1350 frame in the cover's 4:5 crop
   (39.02-46.98N, centred on 19.2E). `panel()` and `panel_part{1,2}.csv` stay in the code
   for the repository; the film does not call `panel()`.
2. **Notes (2021, 2025):** "<year>: measured brightness jumps across the whole region, EU
   neighbours included. Cause not identified." At least about 36 px at 1080; on screen at
   least 3.5 s; no extra 2021 hold beyond what reading time needs.
3. **On-map key:** "Neighbouring countries shown dimmed".
4. **Part 1 year label = the averaging window** ("1998-2000"; "1992-1993" and "2012-2013" at
   the ends); Part 2 = the year. The subtitle line is dropped.
5. **Persistent sensor tag:** "DMSP satellites, harmonised" (Part 1) / "VIIRS, NASA Black
   Marble" (Part 2).
6. **Seam card:** "From 2014: a different sensor and data product. Brightness before and
   after this point is not comparable." Larger type, 4 s.
7. **Cover:** add "2013", small, in the year-label style.
8. **Source line:** "Source: Chiovelli, Michalopoulos, Papaioannou & Regan (2026), CC BY 4.0;
   NASA Black Marble VNP46A4 (C2); geoBoundaries | Analysis: Plator Krasniqi".

This supersedes in section 8: the panel spec, the note wording, the Part 2 subtitle
"annual composite", the seam card wording and its 2.5 s, and the 2021 hold of 1.2 s.

### 9.3 Implementation (`R/15_animation.R`, `R/16_cover_seam.R`)

- **Text sizes** are set as font size in px at 1080 (`TXT`) and converted to ggplot sizes;
  the dry-run renders a test "H" and "x" at each size and prints the measured heights.
  "At least 36 px" is read as the font size (em), not the cap height:

| Text | Font px at 1080 | Cap height px at 1080 | x-height px at 1080 | Font px at 400 wide |
|---|---|---|---|---|
| Year label (semibold) | 100 | 66 | 50 | 37.0 |
| Notes, key, sensor tag | 36 | 24 | 18 | 13.3 |
| Seam card, line 1 | 50 | 33 | 24 | 18.5 |
| Seam card, line 2 | 40 | 26 | 19 | 14.8 |
| Source line | 22 | 14 | 10 | 8.1 |
| Country names (bold) | 21 | 14 | 10 | 7.8 |

- **Layout:** note top-left in a black box (alpha 0.8), four lines, kept left of Serbia's
  northern tip; key top-right over the dimmed neighbours, two lines, blue-grey; year label
  and sensor tag bottom-left; source line two lines at the bottom. Key, tag, year and source
  have a thin black halo. Country names at size 3.6, as on the cover (draft 4: 3.1).
- **Note guards** now match the wording: on all land cells every one of the 14 window
  countries is up in 2021 and in 2025, the eight EU neighbours checked by name; the
  fixed-bright-set check (> 75% up) is kept.
- **Timing:** the holds are found by search, not typed: the 2021 hold is the smallest that
  keeps the 2021 note on screen 3.5 s; the 2025 hold is the larger of the 3 s end hold and
  the note's 3.5 s. Result (dry-run): 2021 hold 69 frames (2.30 s; draft 4: 36 frames, 1.2 s),
  2025 hold 98 frames (3.27 s). Notes visible 3.50 s each, fully opaque 3.17 s (2021) and
  3.33 s (2025); the 6-frame fades are inside the window. Seam card 120 frames (4 s).
  740 frames, 24.67 s (draft 4: 654, 21.8 s).
- **Cover:** "2013" in Source Sans 3 semibold, gold `#F0B429`, 44 px at 1080, above the title.
- **Kept:** `ntl_timelapse_draft4.mp4` and `ntl_timelapse_contact_sheet_draft4.png` (draft 4
  CRF 14 master and its sheet), `ntl_cover_2013_draft4.png`. Frames: `data/processed/anim5/`.
- **Render (2026-12-04/05):** 387 unique frames in 16.4 min (`output/15_animation_draft5.log`).
  The first encodes into `output/ntl_timelapse_draft.mp4` failed with "Permission denied": Windows
  Media Player held the file. A check encode with the same settings went to the scratchpad. Once
  the file was released, `Rscript R/15_animation.R linear encode` wrote the master (2026-12-05),
  byte-identical to the check encode: 740 frames, 24.67 s, 16.4 MB, 1080 x 1350, yuv420p, BT.709;
  seam card from frame 309 to 428 (hard cuts both sides). x264 placed keyframes at frames 0 and 429
  (the cut into 2014) but not at 309 (the cut into the card); draft 4 had both. Contact sheet
  rewritten from the decoded master.

### 9.4 Points raised on draft 5, and decisions (Plator, 2026-12-05)

Raised after the first draft 5 render:
- "Jumps across the whole region" was literal for 2021 and loose for 2025 in two countries:
  all 14 up in both years, but in 2025 Slovenia +0.005 and Austria +0.016 in log terms
  (window-clipped land; `part2_jumps.csv`).
- The 2021 hold was longer than in draft 4 (2.30 s against 1.2 s), all of it reading time.
- The cover said "2013" while its map is the 2012-2013 average.
- x264 put no keyframe at the cut into the seam card (frame 309), only at the cut into 2014.

Decisions:
1. **2021 hold accepted, as reading time only.** Both notes' on-screen time about equal; a
   guard now stops the script if they differ by 0.2 s or more. Result: each note visible 3.50 s;
   fully opaque 3.17 s (2021, fades in and out) and 3.33 s (2025, fades in only, the film ends on
   it). Holds: 2021 69 frames (2.30 s), 2025 98 frames (3.27 s).
2. **Notes say "most of the region" in both years:** "<year>: measured brightness jumps across
   most of the region, EU neighbours included. Cause not identified." The guard is back to the
   "most" test (more than 3 in 4 of the 14 up, on all land cells and on the fixed bright set),
   and the eight EU neighbours are still checked by name on all land cells.
3. **The cover label matches the frame shown.** The cover map is the 2013 Part 1 frame, which is
   the 2012-2013 average, so the label is "2012-2013", taken from `year_lab()` as in the film
   (`R/16_cover_seam.R`). "2013" would be right only for a single-year image.
4. **Keyframes forced at both seam cuts** with `-force_key_frames` (new `fkf` argument to
   `ffmpeg_encode()`), at the cut timestamps less half a frame (10.2833 s and 14.2833 s), taken
   from the timeline. CRF 14 settings otherwise unchanged. `keyframe_types()` (ffprobe) checks the
   result in the script: keyframes at frames 0, 309 and 429.

Implementation: the frame keys do not include the note text, so `R/15_animation.R` has a `notes`
mode that re-renders only the frames carrying a note (na > 0), then encodes. Run 2026-12-05:
note frames re-rendered in 2.6 min (`output/15_animation_draft5_notes.log`), none left from the
earlier text. Master `output/ntl_timelapse_draft.mp4`: 740 frames, 24.67 s, 16.4 MB, 1080 x 1350,
yuv420p, BT.709. The "whole region" master is kept as `ntl_timelapse_draft5_wholeregion.mp4`.
Cover re-rendered with "2012-2013".
