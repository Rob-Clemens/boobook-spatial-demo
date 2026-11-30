# Step 4. An occupancy model: allowing for owls that were missed

**Goal:** a map of the chance that each 1 km cell is occupied by Boobooks,
and a second map of how sure we are.

## Why not stop at the habitat model?

The habitat model in step 3 learns from places where owls were *recorded*.
But a quiet owl in a place nobody visits leaves no record. An occupancy
model asks two questions at once:

- Is the species present at this site?
- If it is, how likely were we to detect it on one visit?

It separates the two using **repeat visits**. If a site is visited ten
times and the owl is found on three, the owl was there on the other seven
visits too and was missed. From many such sites the model learns how often
owls are missed, and corrects the map.

## Two kinds of visit

| Source | One visit is | Detected means | Where it comes from |
|---|---|---|---|
| Sound recorders | One week at one recorder | A person listened and confirmed a Boobook call | 114 recorders, 2020 to 2023 |
| Night surveys | One 1 km cell in one week | A Boobook record that week | Public records, built in step 4a |

### Pseudo zeros

Public records rarely say "I looked and found nothing". So we build
stand-in surveys. If someone recorded another night bird (an
Owlet-nightjar, a Barking Owl) in a cell in a given week, somebody was out
there at night. If no Boobook was recorded there that week, we count it as
a visit that did not find one: a **pseudo zero**.

Tawny Frogmouths need care. They are often seen by day at a roost, and
once a roost is known they are recorded on every daytime visit. So a Tawny
Frogmouth record only counts when it carries a time of day after dark.
That keeps 1,100 of 6,694 records.

## What to install

**R** (version 4.2 or newer), with four packages:

```r
install.packages(c("httr", "jsonlite", "terra", "spOccupancy"))
```

| Package | Used for |
|---|---|
| `httr`, `jsonlite` | Downloading night-bird records from the Atlas of Living Australia |
| `terra` | Reading maps and converting coordinates |
| `spOccupancy` | Fitting the occupancy models |

The optional script that rebuilds the map layers is in Python, because it
reads from Google Earth Engine. You do not need to run it. If you want to:

```
pip install earthengine-api numpy rasterio matplotlib requests scipy pillow
```

## Run it

Run each script from inside this folder.

| Order | Script | What it does | Time |
|---|---|---|---|
| a | [`make_night_survey_table.R`](make_night_survey_table.R) | Public records into night surveys with pseudo zeros | 5 minutes |
| b | [`make_occupancy_inputs.R`](make_occupancy_inputs.R) | Puts recorders and surveys on the 1 km grid and looks up the map layers | seconds |
| c | [`fit_occupancy.R`](fit_occupancy.R) | Fits the model: versions A, B or Bs | 3 minutes for A or B |
| d | [`map_occupancy.R`](map_occupancy.R) | Draws the two maps | 1 minute |
| optional | [`make_map_layers.py`](make_map_layers.py) | Rebuilds the five map layers from open sources (Python) | 10 minutes |

```
Rscript make_night_survey_table.R
Rscript make_occupancy_inputs.R
Rscript fit_occupancy.R B
Rscript map_occupancy.R B
```

Every script in this step runs for anyone. The recorder results are in the
repository as [`../data/recorder_weeks_1km.csv`](../data/recorder_weeks_1km.csv):
one row for each recorder and week, with each recorder placed by the 1 km
cell it sat in. They are shared with the agreement of BirdLife Australia.

## The map layers

The occupancy part of the model uses five ordinary map layers, all rebuilt
from open sources by `make_map_layers.py`, plus the habitat map from step 3.

![The five map layers](figures/map_layers.png)

| Layer | What it measures | Source |
|---|---|---|
| `tree_cover_nearby_pct` | Tree cover within about 5 km | Copernicus Global Land Cover 2019 |
| `canopy_height_m` | Mean height of the vegetation | ETH Global Canopy Height 2020 |
| `ndvi` | Greenness, average of 2019 to 2023 | MODIS MOD13Q1 |
| `remnant_cover_pct` | Percent of the cell that is remnant native vegetation | Queensland Government, regional ecosystem mapping version 13.1 |
| `people_per_km2_log10` | City to bush gradient | GHSL population grid 2020 |

Full credits and licences are in [`../data/README.md`](../data/README.md).

## What we found

**The data.** 114 recorders gave 854 site-weeks, with a Boobook confirmed
in 198 of them at 75 sites. Public records gave 2,221 night surveys in
1,046 cells: 956 with a Boobook and 1,265 pseudo zeros.

**Three versions of the model**, as in the Powerful Owl work:

| Version | Occupancy explained by | WAIC (lower is better) | Settled? |
|---|---|---|---|
| A | The five ordinary layers | 3219.8 | Yes |
| B | A plus the AlphaEarth habitat map | 3222.1 | Yes |
| Bs | B plus a spatial effect | **3187.2** | Nearly, after a long run (see below) |

- **The spatial version fits best.** Nearby cells are alike in ways the map
  layers do not explain.
- **Boobooks are at more sites than we confirmed.** All three versions
  estimate about 81 of the 114 recorder sites are occupied (77 to 87). We
  confirmed 75.
- **Recording longer finds more.** At an occupied site, the chance of
  confirming a Boobook in a week is about 23% with 10 hours of recording,
  44% with 25 hours and 62% with 50 hours.
- **Adding the AlphaEarth habitat map did not help** (version B is no
  better than A). For this common, widespread owl the ordinary layers
  already carry the signal. For the Powerful Owl, a habitat specialist, the
  result was different.
- **In version A, occupancy is higher** where there is more tree cover
  nearby, where the land is greener, and where more people live. The last
  one may be real (Boobooks use leafy suburbs) or may be leftover observer
  bias from the night surveys. Version B shows the same pattern, a little
  less clearly.
- **In the spatial version the same effects point the same way but are no
  longer clear-cut.** Once the model can say "nearby cells are alike", it
  is less sure how much credit the map layers deserve.

![Occupancy maps, spatial version](figures/occupancy_maps_Bs.png)

*The spatial version (Bs). Left: chance a cell is occupied. Right: how
unsure we are.*

## The spatial version takes patience

Version Bs lets nearby cells be alike for reasons the map layers miss. It
is the most realistic and by far the slowest.

The model is fitted by three separate runs ("chains") that start in
different places. If they end up agreeing, the model has **settled**. The
script measures that with a number called Rhat: 1.0 is perfect agreement,
and below 1.1 is the usual target.

- **A short run had not settled.** With 30,000 samples (19 minutes) the
  chains still disagreed badly: Rhat 1.9.
- **A long run nearly had.** With 300,000 samples (nearly three hours) the
  effects of the map layers were at 1.05 or better and the detection part
  at 1.00. One of the two numbers that describe the spatial effect was
  still at 1.12, just over the line.

```
Rscript fit_occupancy.R Bs 300000
```

Is that good enough to use? We checked in a second way. An earlier long
run, fitted separately with a slightly different habitat map, gave almost
the same two maps: its occupancy map agrees with this one cell by cell
(correlation 0.996), and so does its uncertainty map (0.992). So the maps
are steady even though one number is not quite there. For a paper we would
run it longer still.

Always read the "Has it settled?" line before you trust a result, and say
so plainly when the answer is "nearly".

## Two maps of uncertainty

![Occupancy maps, version B](figures/occupancy_maps_B.png)

*Version B, for comparison.*

Compare the right-hand maps. Version B looks confident everywhere (average
spread 0.08). The spatial version is far less sure (average spread 0.27),
and least sure away from the recorders and surveys. The spatial version is
the more honest of the two, which is why step 5 uses it.

## Read the results with care

- **Pseudo zeros are a rough stand-in.** A night survey only exists if a
  night bird was recorded. Nights when someone looked and recorded nothing
  at all are missing, so detection in the night surveys is overstated.
- **Most records have no time of day.** Only some sources give one. We
  cannot check that the other night birds were recorded at night.
- **The habitat map has already seen these records.** The same public
  Boobook records trained the map in step 3 and appear as night surveys
  here. The recorder data are independent, the night surveys are not.
- **Step 3 warned us about that habitat map.** It scored no better than
  survey effort alone. So it is no surprise that adding it here did not
  help.
- **The model assumes a cell stays occupied or empty** for the whole
  period (recorders 2020 to 2023, night surveys since 2019).
- **About 1 cell in 20 is unlike any place we surveyed.** There the map is
  a guess.
- **The uncertainty map from version B is too confident.** It only reflects
  uncertainty about the effects of the map layers.
- **Almost everywhere looks more likely occupied than not.** The Boobook is
  widespread, and the pseudo zeros are weak evidence of absence, so treat
  the map as showing where Boobooks are more or less likely, not as a count
  of occupied cells.

## Things to try

- Run version A and compare its "Occupancy effects" table with B.
- In `make_night_survey_table.R`, remove a species from `night_birds`.
  How many pseudo zeros do you lose?
- Run `fit_occupancy.R B 5000`. Does the "Has it settled?" line change?

## Credit

Occupancy models are fitted with the
[spOccupancy](https://www.jeffdoser.com/files/spoccupancy-web/) R package.
Records: Atlas of Living Australia and its data providers. Map layers: see
[`../data/README.md`](../data/README.md).
