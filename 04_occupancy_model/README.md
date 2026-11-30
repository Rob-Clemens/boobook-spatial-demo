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

## Three kinds of visit

The model draws on three kinds of evidence. Each is a different way of
looking, so each gets its own detection model.

| Source | One visit is | Detected means | Where it comes from |
|---|---|---|---|
| Sound recorders | One week at one recorder | A person listened and confirmed a Boobook call | 114 recorders, 2020 to 2023: [`../data/recorder_weeks_1km.csv`](../data/recorder_weeks_1km.csv) |
| Birdata surveys | One 1 km cell in one week | A survey that week recorded a Boobook | BirdLife Australia's Birdata, 2019 on, around the recorders: [`../data/birdata_survey_weeks_1km.csv`](../data/birdata_survey_weeks_1km.csv) |
| Public records | One 1 km cell in one week | A Boobook record that week | Other records in the Atlas of Living Australia, 2019 on, whole study area: built by script 01 |

### Pseudo zeros

Bird records rarely say "I looked and found nothing". So we build stand-in
surveys. If someone recorded a night bird (a Boobook, an Owlet-nightjar, a
Barking Owl) in a cell in a given week, somebody was out there at night.
That cell and week is a visit. It counts as a detection if one of the
records was a Boobook, and as a **pseudo zero** if none was. Both the
Birdata surveys and the public records are built this way.

**This has a cost, and it is a large one.** A week in which the only night
bird recorded was a Boobook is a visit *only because the Boobook was
found*. It could never have been a zero. That is true of 831 of the 956
weeks with a Boobook in the public records, and of 443 of the 760 Birdata
surveys with a Boobook. A visit that can only ever be a detection says
nothing about how often owls are missed. So the detection chances for these two sources come out much too
high, and these visits teach the model less than their numbers suggest.
The recorders do not have this problem: a week of recording is a visit
whether or not anything called.

A stricter rule would count a visit only when a night bird *other than*
the Boobook was recorded. That would keep 125 of the 956 public-record
weeks with a Boobook, and 317 of the 760 Birdata surveys. We have not
refitted the model that way.

The Birdata table knows more about each visit: how many surveys there
were that week, and what share of them started in daylight. The model uses
both.

Tawny Frogmouths need care in the public records. They are often seen by
day at a roost, and once a roost is known they are recorded on every
daytime visit. So a Tawny Frogmouth record only counts when it carries a
time of day after dark. That keeps 1,100 of 6,694 records.

### No double counting

Many Birdata sightings also reach the Atlas of Living Australia, so the
same night out could turn up in two of our sources. Where a cell and week
is already in the Birdata table, script 02 drops it from the public
records: 334 of 2,221 cell-weeks.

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

## Run it

Run the scripts in RStudio (open the project file, open a script, click
*Source*) or with `Rscript` from a terminal. Every table they need is
included, so you can start at script 01, 02 or 03. Script 04 needs the
fitted model that script 03 saves, which is too large to include.

| Script | What it does | Time |
|---|---|---|
| [`00_optional_make_map_layers.R`](00_optional_make_map_layers.R) | Optional: rebuilds the five map layers from open sources (see "The map layers" below) | 20 minutes |
| [`01_make_night_survey_table.R`](01_make_night_survey_table.R) | Public records into night surveys with pseudo zeros | 5 minutes |
| [`02_make_occupancy_inputs.R`](02_make_occupancy_inputs.R) | Puts the three sources on the 1 km grid, removes double counting, looks up the map layers | seconds |
| [`03_fit_occupancy.R`](03_fit_occupancy.R) | Fits the model: versions A, B or Bs | 3 minutes for A or B; see below for Bs |
| [`04_map_occupancy.R`](04_map_occupancy.R) | Draws the two maps | 1 minute for A or B, 11 minutes for Bs |

```
Rscript 01_make_night_survey_table.R
Rscript 02_make_occupancy_inputs.R
Rscript 03_fit_occupancy.R B
Rscript 04_map_occupancy.R B
```

In RStudio, *Source* fits and maps version B. To run A or Bs, or to run
for longer, change one line near the top of the script: its header says
which. Each run replaces that version's files in `results/`. For Bs those
files are from our long run, and steps 5 and 6 are built on them.

## The tables this step uses

All are in [`outputs/`](outputs), frozen as we used them. This is the
shape an occupancy model wants: one table of sites, and one table of
visits for each source.

**`occupancy_sites.csv`**: one row per site, 1,400 rows. A site is one
recorder, or one 1 km cell with surveys or records.

| site_key | cell | kind | lon | lat | tree_cover_nearby_pct | ... | ae_suitability_logit |
|---|---|---|---|---|---|---|---|
| rec_001 | 145447 | recorder | 152.62813 | -26.6202 | 88.0 | ... | 1.12 |
| rec_002 | 146922 | recorder | 152.618 | -26.64726 | 86.9 | ... | 1.53 |
| cell_41960 | 41960 | cell | 150.98318 | -24.71077 | 68.0 | ... | 0.52 |

| Column | Meaning |
|---|---|
| `site_key` | The site's label: `rec_` for a recorder, `cell_` for a 1 km cell |
| `cell` | The 1 km cell of the study grid the site is in |
| `kind` | `recorder` or `cell` |
| `lon`, `lat` | The centre of that cell, in degrees |
| five map layers | See "The map layers" below |
| `ae_suitability_logit` | The habitat map from step 3 at that cell, on the logit scale: a score p between 0 and 1 rewritten as log(p / (1 - p)), which spreads out values near 0 and 1 |

**The three visit tables**: one row per visit.

| File | Rows | Columns after `site_key`, `iso_year`, `iso_week` |
|---|---|---|
| `visits_recorders.csv` | 854 | `effort_hours` (hours recorded that week), `boobook_detected` |
| `visits_birdata_surveys.csv` | 1,421 | `n_surveys`, `day_share` (share of the surveys that started in daylight), `boobook_detected` |
| `visits_public_records.csv` | 1,867 | `n_records` (night-bird records that week), `boobook_detected` |

For example, the first rows of `visits_recorders.csv`:

| site_key | iso_year | iso_week | effort_hours | boobook_detected |
|---|---|---|---|---|
| rec_001 | 2022 | 33 | 6.42 | 0 |
| rec_001 | 2022 | 34 | 32.11 | 1 |

`night_survey_cell_weeks.csv` is the table script 01 makes from the public
records, before the double counting is removed.

## The map layers

The occupancy part of the model uses five ordinary map layers, all from
open sources, plus the habitat map from step 3. They are included as
`../data/covariates_1km.tif`.

![The five map layers](figures/map_layers.png)

| Layer | What it measures | Source |
|---|---|---|
| `tree_cover_nearby_pct` | Tree cover within about 5 km | Copernicus Global Land Cover 2019 |
| `canopy_height_m` | Mean height of the vegetation | ETH Global Canopy Height 2020 |
| `ndvi` | Greenness, average of 2019 to 2023 | MODIS MOD13Q1 |
| `remnant_cover_pct` | Percent of the cell that is remnant native vegetation | Queensland Government, regional ecosystem mapping version 13.1 |
| `people_per_km2_log10` | City to bush gradient | GHSL population grid 2020 |

Full credits and licences are in [`../data/README.md`](../data/README.md).

### Rebuilding the layers yourself

[`00_optional_make_map_layers.R`](00_optional_make_map_layers.R) rebuilds
all five in R, with no account, by reading each source from its public
home. Use it to see where every number comes from, or to make the same
layers for another region.

The included file was made earlier through Google Earth Engine, from the
same sources. The rebuild is close to it but not identical, because the
two routes average fine pixels into 1 km cells in slightly different ways.
Across the 72,564 cells of the study area:

| Layer | Correlation, rebuild against included | Average difference |
|---|---|---|
| `tree_cover_nearby_pct` | 0.9998 | 0.17 percentage points |
| `canopy_height_m` | 0.9985 | 0.28 m |
| `ndvi` | 0.9997 | 0.0014 |
| `remnant_cover_pct` | 1.0000 | 0.0001 percentage points |
| `people_per_km2_log10` | 0.9973 | 0.02 |

Single cells can differ by much more than the average, mostly along
coasts and the edges of towns. Every result in this guide was fitted with
the included file. If you run the script it replaces that file, and your
results will shift a little.

## What we found

**The data the model was fitted to:**

| Source | Sites | Visits | Visits with a Boobook |
|---|---|---|---|
| Sound recorders | 114 recorders | 854 | 198, at 75 of the recorders |
| Birdata surveys | 419 cells | 985 | 515 |
| Public records | 999 cells | 1,829 | 694 |

The visit tables hold more rows than this (1,421 and 1,867). A few cells
are visited week after week, and so that they do not dominate, the model
uses at most 20 weeks from any one cell, chosen at random.

**How to read the results.** The model is fitted by drawing thousands of
plausible values for every number in it. These are called **samples**.
For each effect we give the **interval** that holds the middle 95% of its
samples: if the interval does not include zero, the effect is clear.
**WAIC** is a score for comparing models fitted to the same data, and
lower is better. This way of fitting is called **Bayesian**.

**Three versions of the model**, as in the Powerful Owl work:

| Version | Occupancy explained by | WAIC (lower is better) | Settled? |
|---|---|---|---|
| A | The five ordinary layers | 4181.3 | Yes |
| B | A plus the AlphaEarth habitat map | 4182.8 | Yes |
| Bs | B plus a spatial effect | **4153.7** | Yes, after a long run (see below) |

- **The spatial version fits best.** Nearby cells are alike in ways the map
  layers do not explain. The model puts the reach of that likeness at
  about 23 km, but cannot pin it down: anywhere from 5 to 64 km fits. (We
  worked the reach out from the saved model. The script does not print
  it.)
- **Boobooks are at more sites than we confirmed.** All three versions
  estimate that about 82 of the 114 recorder sites are occupied (their
  intervals run from 77 to 88). We confirmed 75. Of the 1,286 cells with
  surveys or records, they estimate about 970 are occupied (intervals from
  927 to 1,016). A Boobook was recorded in 639. Read the second figure
  with the warning about pseudo zeros in mind.
- **Recording longer finds more.** At an occupied site, the chance of
  confirming a Boobook in a week is about 23% with 10 hours of recording,
  44% with 25 hours and 62% with 50 hours.
- **The three sources find owls at different rates**, which is why each
  needs its own detection model. In an occupied cell, one Birdata survey
  that started in daylight (7 am to 5 pm) records a Boobook about 50% of
  the time, and any other Birdata survey about 75%. "Other" means dusk,
  night, dawn or no start time given: about a quarter of the surveys give
  none. A week with one public record finds a Boobook about 47% of the
  time. But most of these visits hold a single survey or record, which
  either is a Boobook or is not. So these three figures mostly describe
  how the visits were built (see "Pseudo zeros" above). Do not read them
  as how often an observer misses an owl.
- **Adding the AlphaEarth habitat map did not help** (version B is no
  better than A, and the effect of the habitat map is indistinguishable
  from zero). For this common, widespread owl the ordinary layers already
  carry the signal. For the Powerful Owl, a habitat specialist, the talk
  reports a different result. Those data are not public, so it cannot be
  checked from this repository.
- **In versions A and B, occupancy is higher** where the land is greener
  and where more people live. Tree cover nearby points the same way and
  sits right on the line: its interval just includes zero in version A
  and just excludes it in version B. The effect of people may be real
  (Boobooks use leafy suburbs) or may be leftover observer bias.
- **In the spatial version only greenness stays clear-cut.** The other
  effects point the same way, but their intervals now include zero. Once
  the model can say "nearby cells are alike", it is less sure how much
  credit the map layers deserve.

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

- **A short run had not settled.** With 30,000 samples (21 minutes) the
  chains still disagreed: Rhat 1.49.
- **A long run had.** With 300,000 samples (three and a half hours) every
  Rhat the script checks is below 1.1. It checks the effects of the map
  layers, the detection part, and the two numbers that describe the
  spatial effect, its strength and its reach. The first two groups are at
  1.01 or better. The two spatial numbers are the slowest to settle, at
  1.05 and 1.07.

```
Rscript 03_fit_occupancy.R Bs 300000
```

Rhat is not the only thing to read. The script also prints the smallest
**effective sample size** (ESS): how many independent samples the run is
worth for the number it knows least well. Here that is 190, for the reach
of the spatial effect. A few hundred or more is comfortable, so 190 is on
the low side. That is why the reach is so loosely pinned down.

So we checked in a second way, by hand from the saved model. We took the
occupancy of the 1,400 sites from each of the three chains separately. The
three answers agree closely
(correlations of 0.996 to 0.998), and no site differs between chains by
more than 0.05. The maps are steady. For a paper we would still run it
longer.

Always read the "Has it settled?" line before you trust a result, and say
so plainly when the answer is "nearly".

## Two maps of uncertainty

![Occupancy maps, version B](figures/occupancy_maps_B.png)

*Version B, for comparison.*

Compare the right-hand maps, which use the same colour scale. Version B
looks confident everywhere (average spread 0.07). The spatial version is far less sure (average spread 0.25),
and least sure away from the recorders and surveys. The spatial version is
the more honest of the two, which is why step 5 uses it.

## Run it twice: answers that change a little each time

These models work by drawing random numbers. Run the same script twice
and you can get two slightly different answers. That is normal, and easy
to miss if you only ever run a script once.

**Where the randomness is, in this step:**

| Script | Same answer every time? |
|---|---|
| `03_fit_occupancy.R` | It fixes the starting point of the random numbers (`set.seed`). On our computer a second run of version A then gave exactly the same numbers. Another computer, or another version of R or of a package, can still differ. We did not repeat the long run of Bs to check it |
| `04_map_occupancy.R`, versions A and B | Yes |
| `04_map_occupancy.R`, version Bs | **Not as we ran it.** The spatial map uses fresh random draws, and to save time the script spreads the work over four processor threads. With four threads, fixing the starting point does not make it repeat. With one thread it does: we checked both on 1,200 places. One thread takes about twice as long. To get a map that repeats, set `threads <- 1` near the top of the script |

**How much does the spatial map change?** We drew it twice from the same
fitted model, on four threads.

| | Two draws compared |
|---|---|
| Chance a cell is occupied | A typical cell differs by 0.004, the worst by 0.03 (correlation 0.999) |
| How unsure we are | A typical cell differs by 0.003, the worst by 0.02 (correlation 0.995) |
| The 100 least certain cells | 78 are the same in both draws |
| The 120 recorder sites of step 5 | 70 are the same in both plans. Another 30 moved less than 5 km |

The two maps are almost the same. The two lists of sites are not. Why?
Much of the map is nearly tied for "least certain", and step 5 picks the
single highest cells. A difference in the third decimal place is enough to
change which cell comes first.

**What to do about it:**

1. **Run it more than once before you report anything.** If a finding
   changes between runs, it is not yet a finding.
2. **Report what stays the same.** Here that is the overall pattern, the
   number of recorders in each region to within about three, and the price
   of the regional rule (under one percent both times). It is not the
   exact 120 cells.
3. **Average several runs.** The average of two draws gave a plan that
   shared 91 of its 120 sites with each single-draw plan, where the two
   single-draw plans shared only 70 with each other. More draws steady it
   further: four draws halve the noise, and nine cut it to a third.
   Average the occupancy maps directly. Combine the spread maps as
   variances: square them, average them, add the variance between the
   occupancy maps (dividing by the number of maps, not by one less), and
   take the square root.
4. **Treat near-ties as ties.** When many cells are within the noise of
   each other, choose among them on other grounds, such as access or land
   tenure, or keep the sites that are chosen in most runs.
5. **Fix the seed where you can, and keep the files you used.** A seed is
   not always enough: work shared among several processor threads can
   still come out differently, as it did here. If you need an exact
   repeat, use one thread. The maps in `results/` are the ones steps 5 and
   6 were run from, so those steps give the same answer every time.
6. **Say which it was.** In a report, state what was fixed, what was
   averaged and what was a single run.

The maps in this repository are a single draw on four threads, as the
script is set up to give.

## Read the results with care

- **Pseudo zeros are a rough stand-in, and they flatter detection.** A
  Birdata survey or a public record only counts as a visit if a night bird
  was recorded, and the Boobook is one of those night birds. Nights when
  someone looked and recorded nothing at all are missing, and most visits
  with a Boobook exist only because of the Boobook. So detection in those
  two sources is overstated, as "Pseudo zeros" above explains. The
  recorder data are the sound part of this model.
- **Most public records have no time of day.** Only some sources give
  one. We cannot check that the other night birds were recorded at night.
- **The habitat map has already seen many of these records.** The public
  Boobook records that trained the map in step 3 appear again here as
  visits, and some Birdata sightings are among them. The recorder data are
  independent, the other two sources are not.
- **A recorder and the 1 km cell around it count as two sites.** The model
  does not know that one sits inside the other, except that the spatial
  version lets near neighbours be alike.
- **Step 3 warned us about that habitat map.** It scored no better than
  survey effort alone. So it is no surprise that adding it here did not
  help.
- **The model assumes a cell stays occupied or empty** for the whole
  period (recorders 2020 to 2023, surveys and records since 2019).
- **About 1 cell in 20 has a map layer outside the range at the places we
  surveyed.** There the map is a guess. The check looks at one layer at a
  time, so a cell inside every range can still be an unusual mix.
- **The starting beliefs (priors) for the effects are the package's
  defaults.** We did not test how much they matter.
- **The uncertainty map from version B is too confident.** It only reflects
  uncertainty about the effects of the map layers.
- **Almost everywhere looks more likely occupied than not.** The Boobook is
  widespread, and the pseudo zeros are weak evidence of absence, so treat
  the map as showing where Boobooks are more or less likely, not as a count
  of occupied cells.

## Things to try

- Run version A and compare its "Occupancy effects" table with B.
- In `01_make_night_survey_table.R`, remove a species from `night_birds`.
  How many pseudo zeros do you lose?
- Run `03_fit_occupancy.R B 5000`. Does the "Has it settled?" line change?

## Credit

Occupancy models are fitted with the
[spOccupancy](https://www.jeffdoser.com/files/spoccupancy-web/) R package.
Records: Atlas of Living Australia and its data providers. Map layers: see
[`../data/README.md`](../data/README.md).
