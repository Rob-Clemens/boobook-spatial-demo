# Step 6. A population model, and where to watch for a decline

> **The survival and breeding rates in this step are made up.**
> Nobody has measured them for Boobooks in this region. The territory size
> is made up too. This step shows how the method works and what kind of
> answer it gives. Do not quote its numbers as findings.

**Goal:** see what a decline would look like before it happens, and use
that to decide where to watch.

## What to install

**R** (version 4.2 or newer) and one package:

```r
install.packages("terra")
```

`terra` is only used by the first script, to read the maps. The model
itself uses nothing beyond R.

## Run it

You need the maps from steps 3 and 4, which are included. Run the scripts
in RStudio (open the project file, open a script, click *Source*) or with
`Rscript` from a terminal. Run them in order: script 03 reads the runs
that script 02 saves, which are not included.

```
Rscript 01_make_territories.R Bs       # seconds
Rscript 02_run_population_model.R      # about 3 minutes
Rscript 03_choose_monitoring_sites.R   # seconds
```

`Bs` says which occupancy map from step 4 to use (the spatial version). In
RStudio, *Source* uses Bs without being told.

## Why a population model?

Steps 3 to 5 describe where owls are now. A population model asks what
happens next. It follows every territory year by year, so it can show which
signs of trouble appear first, and where.

## The three scripts

| Script | What it does |
|---|---|
| [`01_make_territories.R`](01_make_territories.R) | Lays out 688 territories around Brisbane, closer together in better habitat |
| [`02_run_population_model.R`](02_run_population_model.R) | Follows every territory for 25 years, 100 times, into two futures |
| [`03_choose_monitoring_sites.R`](03_choose_monitoring_sites.R) | Reads the results and chooses where to watch |

![Territories](figures/territories.png)

The territories are saved as `results/territories.csv`, one row each:

| Column | Meaning |
|---|---|
| `x`, `y` | The centre of the territory in whole metres, in the map projection UTM zone 56 south (EPSG:32756) |
| `lon`, `lat` | The same centre in degrees, for Google Earth or a GIS |
| `area_km2` | The land the territory claims |
| `habitat` | The habitat index at its centre |
| `people_per_km2`, `suburban` | People nearby, and the same as an index from 0 (bush) to 1 (fully suburban) |

`results/monitoring_sites.csv` lists the chosen sites with the same
coordinate columns.

## How the model works

Each territory can hold one female and one male. Only a pair breeds. Each
year:

1. **Breed.** Every pair raises 0 to 3 young.
2. **Survive.** Every owl lives or dies, by chance.
3. **Settle.** Floaters, the adults without a territory, move into
   vacancies within reach.
4. **Move.** Floaters that found nothing drift to another territory nearby.

In the code, those four steps are the four numbered blocks inside the
function `one_year()`.

Two futures are compared:

- **No change:** survival stays as it is.
- **More suburban deaths:** survival falls where people live, more so in
  denser suburbs. In the densest suburbs adult survival falls from 0.90 to
  about 0.79 a year.

Each run lets the population settle for 100 years, then follows the same
population into both futures. That way the two futures start level, and,
averaged over the 100 runs, the difference between them is caused by the
extra deaths.

## What a decline looks like

![What a decline looks like](figures/what_a_decline_looks_like.png)

| What the model counts | After 10 years | After 20 years | 20% down in year |
|---|---|---|---|
| Floaters | 29% left | 18% left | 2 |
| Territories with a pair | 88% left | 75% left | 16 |
| Territories with any owl | 96% left | 86% left | Not within 25 years |

**In this model, with these made-up rates, presence is the last sign to
move.** When a territory holder dies, a floater takes its place, so the
territory still has an owl. The
pool of floaters drains first, then pairs break up, and only much later do
territories fall empty. A survey that only asks "is there an owl here?"
would still not see a 20% drop after 25 years. A survey that can tell a
pair from a single bird would see it in year 16.

## Where to watch

Territories differ in how soon they lose their pair, so we choose three
kinds of site:

| Kind | Rule | Why |
|---|---|---|
| Early warning | A quarter or more of pairs lost within 10 years | These show a decline first |
| Slower decline | Everything in between | To see the decline spread |
| Stronghold | A tenth or less lost after 20 years | A reference, to tell local change from change everywhere |

![Monitoring sites](figures/monitoring_sites.png)

At the early-warning sites, pairs are 20% down by **year 4**.
Across the whole region that takes until **year 16**.

### A fair check

The sites were chosen using half of the model runs. The chart shows what
those sites do in the *other* half. Choosing and checking on the same runs
would flatter the choice, because some sites look bad by chance. This
check guards against chance only. It cannot tell you whether the model
itself is right.

## Read the results with care

- **The rates are made up.** They were picked so that the population holds
  steady when nothing changes. With real rates the timing would differ.
- **The model assumes floaters cannot sense danger.** A vacancy in a risky
  suburb attracts them as strongly as a safe one. That is what makes the
  suburbs a sink.
- **How far a floater searches matters a lot.** It is set to 8 km, which is
  a guess.
- **Habitat does not change** in the model. Only survival does.
- **Early-warning sites are chosen for one imagined threat.** A different
  threat, such as fire or clearing, would point to different places.

## Things to try

- In `02_run_population_model.R`, set `floater_survival` to 0.7. With fewer
  floaters in reserve, how much sooner do pairs decline?
- Set `search_radius_km` to 3, then 15.
- Change `young_per_pair` so that pairs raise more young. Does the decline
  vanish?

## Credit

The Powerful Owl version of this model used breeding results from nest
monitoring by BirdLife Australia volunteers. This teaching version uses no
field data for its rates.
