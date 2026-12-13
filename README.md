# Boobook spatial demo

**From owl records to a survey plan, one step at a time.**

This repository is a teaching example. It walks through the methods behind
the talk [*Improving survey design and distribution estimates for Powerful
Owl using passive acoustic monitoring, occupancy modelling, and spatial
optimisation*](https://docs.google.com/presentation/d/1QAqZnFyeXFMSmILoPHg_epnGlCajdICS/edit?usp=sharing&ouid=101585741968576316721&rtpof=true&sd=true) (Ecological Society of Australia conference, 2026), using a
common and widespread owl, the Southern Boobook (*Ninox boobook*), in
south-east Queensland.

It is written for someone who has done a little R and wants to see how the
pieces fit together. Every script explains what it does at the top, and has
a comment on every step. Every step runs in R with no accounts, except the
optional step 2.

> **Why the Boobook and not the Powerful Owl?** Powerful Owl nest sites are
> sensitive, so their locations are not published. The Boobook is not
> threatened, and the same methods apply, with the differences set out
> below.

## If you came from the talk

| In the talk (slide, as presented on 2 December 2026) | In this repository |
|---|---|
| From 430,000 recordings to calls confirmed by ear (6) | Not here: see "Two differences" below. The repository starts from the confirmed detections, in [`data/recorder_weeks_1km.csv`](data/recorder_weeks_1km.csv) |
| Google's AlphaEarth (7) | [Step 2](02_alphaearth) |
| Nest hollows and the 10 m predictions (8, 9) | [Step 3](03_habitat_model): the same model, trained on Boobook records |
| Where to listen for chicks in new areas (10) | No step of its own. It ranks places by the occupancy map (step 4) multiplied by the 10 m habitat map (step 3) |
| Following every territory, and where to monitor (11, 12) | [Step 6](06_population_model) |
| Bayesian occupancy model: where owls are, and how sure we are (13) | [Step 4](04_occupancy_model) |
| Where to place new sensors, 120 sensors, and the scenarios (14 to 16) | [Step 5](05_where_to_put_recorders), for one species. Its regional rule is the idea behind the talk's "at least 10 a region" scenario: plan 2 here uses 15, and 10 is a row of its price table |
| Early detection of changes in community condition (17) | [Step 7](07_bird_communities) |

### Two differences from the talk

1. **The sound processing is not here.** The talk starts with recordings:
   call recognisers, grouping similar sounds, and people confirming calls
   by ear. Those tools live elsewhere:
   [Ecosounds](https://www.ecosounds.org) and
   [Open Ecoacoustics](https://openecoacoustics.org) for storing and
   analysing recordings,
   [pardalote](https://github.com/callanalexander/pardalote) for
   clustering similar sounds, and
   [Call Detective](https://powerful-owl.calldetective.org/) for
   verifying calls. This repository begins after that work is done.
2. **Most maps here are at 1 km, not 10 m.** The Powerful Owl nest map in
   the talk is drawn at 10 m, fine enough to pick out a stand of nest
   trees. Here the satellite data are bundled at 1 km
   (`data/alphaearth_1km.tif`), which keeps the repository small and every
   step quick on a laptop. Step 3 trains on 10 m values and includes a
   10 m close-up, so you can see the fine-scale version too.

### Why the Boobook results differ from the Powerful Owl results

In the talk, the nest-habitat model for the Powerful Owl scores 0.99 on
country it has never seen (0.975 on the stricter test used here, with
survey effort held constant). The score is the AUC: 0.5 is a coin toss and
1 is perfect. Those two figures are from the talk: the Powerful Owl data
are not public, so they cannot be checked here. In this repository the
Boobook habitat map scores 0.86, which is no better than knowing where
birdwatchers go, and adding it to the occupancy model does not help.

That is not a failure. We think three differences explain it:

| | Powerful Owl in the talk | Southern Boobook here |
|---|---|---|
| The species | A specialist that nests in large hollows in tall forest | A generalist found from forest to suburban gardens |
| What the model learned from | Nest trees, each checked on the ground | Sightings from wherever people happened to be |
| The question | Where could they nest? | Where have they been recorded? |

A sharp question about a specialist, answered with careful data, gives a
sharp map. A loose question about a generalist, answered with chance
sightings, mostly maps the observers. The three differences come
together, so this repository cannot say which matters most. Steps 3 and 4
show how to tell a map of habitat from a map of observers.

## The steps

Each step lives in its own folder, with its own guide. You can read them in
order, or start at any step: the tables and maps each step needs are
included.

| Step | What you learn |
|---|---|
| [1. Occurrence records](01_occurrence_records) | Download records from the Atlas of Living Australia and clean them |
| [2. AlphaEarth satellite data](02_alphaearth) | Get Google AlphaEarth embeddings: latest year, mean over years, neighbourhood functions, values at points (optional: needs Google Earth Engine) |
| [3. Habitat model](03_habitat_model) | Train a simple model on the embeddings, test it fairly, compare it with MaxEnt, draw the map and maps of how sure it is |
| [4. Occupancy model](04_occupancy_model) | Combine sound recorders, bird surveys and public records, allowing for owls that were present but missed |
| [5. Where to put recorders](05_where_to_put_recorders) | An optimisation problem: place recorders to improve the map most, with a minimum number in every region |
| [6. Population model](06_population_model) | Follow territories through time and choose early-warning sites |
| [7. Bird communities](07_bird_communities) | Beyond one species: model 16 birds from public records, then place sentinel and reference recorders to watch three bird communities change |

```
1 records ------+
                +--> 3 habitat model --+
2 AlphaEarth ---+                      +--> 4 occupancy model --+--> 5 where to put recorders
                                       |                        |
     recorders and bird surveys -------+                        +--> 6 population model

7 bird communities   (stands alone: public counts, 1 km AlphaEarth, threat layers)
```

## Every map comes with a map of how sure we are

One idea runs through all the steps. A prediction on a map is half the
result. The other half is where to trust it, and we think that half is
left out too often.

![Boobook occupancy, and how unsure we are](04_occupancy_model/figures/occupancy_maps_Bs.png)

*From step 4. Left: the chance each 1 km cell holds Boobooks. Right: how
unsure we are, lowest near the recorders and surveys and highest far from
them.*

| Step | What its uncertainty map shows |
|---|---|
| [3](03_habitat_model) | Four ways the habitat map could have come out differently: another sample of records, fewer records, another method, another choice of records |
| [4](04_occupancy_model) | Two models of the same data. One looks sure everywhere. The other admits how little it knows away from the recorders |
| [5](05_where_to_put_recorders) | The uncertainty map put to work: it decides where the next recorders go |
| [7](07_bird_communities) | Sixteen species maps, each with its own map of uncertainty |

## Looking for one method?

| Method | Script |
|---|---|
| Elastic-net classifier with spatial block cross-validation, scored with survey effort held constant | [`03_habitat_model/04_fit_habitat_models.R`](03_habitat_model/04_fit_habitat_models.R) |
| MaxEnt on the same folds, with `maxnet` | the same script |
| Applying a linear model to embeddings, at 1 km and at 10 m read straight from cloud-optimised files | [`03_habitat_model/05_map_habitat.R`](03_habitat_model/05_map_habitat.R) |
| Uncertainty maps: block bootstrap, and disagreement between methods and between record sets | [`03_habitat_model/06_map_uncertainty.R`](03_habitat_model/06_map_uncertainty.R) |
| Building 1 km map layers in R from large public rasters, a catalogue search and a map service, with no accounts | [`04_occupancy_model/00_optional_make_map_layers.R`](04_occupancy_model/00_optional_make_map_layers.R) |
| Pseudo-absences built from records of night birds, and what is wrong with them | [`04_occupancy_model/01_make_night_survey_table.R`](04_occupancy_model/01_make_night_survey_table.R) |
| Integrated occupancy model of recorders, surveys and public records, with and without a spatial effect (`spOccupancy`) | [`04_occupancy_model/03_fit_occupancy.R`](04_occupancy_model/03_fit_occupancy.R) |
| How much a result changes from run to run, and how to report it | [Step 4 guide, "Run it twice"](04_occupancy_model#run-it-twice-answers-that-change-a-little-each-time) |
| Greedy spatial optimisation with spacing rules and a regional minimum | [`05_where_to_put_recorders/01_choose_recorder_sites.R`](05_where_to_put_recorders/01_choose_recorder_sites.R) |
| Individual-based territory model with floaters | [`06_population_model/02_run_population_model.R`](06_population_model/02_run_population_model.R) |
| Many species at once from Atlas counts, with bootstrap uncertainty | [`07_bird_communities/02_fit_species_models.R`](07_bird_communities/02_fit_species_models.R) |
| Sentinel and reference sites shared among communities | [`07_bird_communities/03_choose_sensor_sites.R`](07_bird_communities/03_choose_sensor_sites.R) |
| Earth Engine recipes for the embeddings | [`02_alphaearth`](02_alphaearth) |

## Get the files

1. At the top of this page on GitHub, click the green **Code** button,
   then **Download ZIP**.
2. Unpack the ZIP file: on Windows, right-click it and choose **Extract
   All**. Do not work from inside the ZIP, because the scripts need to
   save files.
3. Open the unpacked folder and double-click `boobook-spatial-demo.Rproj`.
   RStudio opens in the right folder.

If you use git, clone the repository instead.

## What to install

**R and RStudio.** We used R 4.6. Versions back to 4.2 should work, but we
have not tested them.

**The R packages.** In RStudio, open `install_packages.R` and click
**Source**. It installs every package the repository uses, and lists the
versions you have. From a terminal, the same thing is:

```
Rscript install_packages.R
```

| R package | What it is for | Steps |
|---|---|---|
| `httr`, `jsonlite` | Downloading from web services, reading model files | 1, 3, 4, 7 |
| `terra` | Reading, writing and drawing maps | 3, 4, 5, 6, 7 |
| `glmnet` | The linear classifier | 3, 7 |
| `maxnet` | MaxEnt | 3 |
| `spOccupancy` | Occupancy models | 4 |

That is all you need. Step 2 is the only part that uses anything else: it
shows how to work with the embeddings in Google Earth Engine, in the
browser or in Python, and its guide says what to install. No other step
depends on it.

### How to run a script

In RStudio, open `boobook-spatial-demo.Rproj`, open a script and click
*Source*. From a terminal:

```
Rscript 01_occurrence_records/01_download_ala_records.R
```

Scripts are numbered in the order they run. Each one moves into its own
folder before it starts, so it does not matter whether you start in the
project folder or in the step's folder.

**A good first run:** open `01_occurrence_records/02_clean_records.R` and
click *Source*. It needs no packages and no internet, takes a few seconds,
and redraws the two pictures in that step's `figures` folder.

A few scripts take a choice, such as which version of a model to fit. From
a terminal you add it after the script's name (`Rscript
04_occupancy_model/03_fit_occupancy.R A`). In RStudio you change one line
near the top of the script: each script's header says which.

**Expect small differences when you run things yourself.** Several of
these methods draw random numbers, and people add records to the Atlas
every day. Most scripts fix their random numbers so that you get our
answer, but not all can. The
[step 4 guide](04_occupancy_model#run-it-twice-answers-that-change-a-little-each-time)
measures how much one result changes between runs, and says what to do
about it.

## Where things live

| Folder | What is in it | Included? |
|---|---|---|
| `data/` | Inputs shared by several steps: the study grid, map layers, satellite embeddings, the recorder and survey tables | Yes |
| `<step>/outputs/` | Tables and files that the step's scripts make | The tables the models are fitted to are included, frozen as we used them. Large files and files that are quick to remake are not |
| `<step>/results/` | Finished products: maps, model summaries, site plans | Yes |
| `<step>/figures/` | The pictures in the guides | Yes |

Many numbers in the guides are in a file in `results/`. The others are
printed on the screen by the script when it runs.

Because the model-ready tables are included, you can open any step, see
exactly what went into it, and run it without running the steps before it
or going online. If you run an earlier script yourself, it replaces the
frozen table with a fresh one, and your numbers will then differ a little
from ours: people add records to the Atlas every day.

## What is real and what is made up

| Item | Real or made up |
|---|---|
| Boobook occurrence records (step 1) | Real, from the Atlas of Living Australia |
| AlphaEarth satellite embeddings (step 2) | Real, produced by Google and Google DeepMind |
| Sound-recorder results (step 4) | Real. A person listened to and confirmed every detection |
| Birdata surveys (step 4) | Real surveys from BirdLife Australia's Birdata. The zeros are **inferred**: step 4 explains how |
| "Night surveys" from public records and their zeros (step 4) | Real records, but the zeros are **inferred**, not observed |
| Territory size, survival and breeding rates in the population model (step 6) | **Made up.** They are placeholders to show how the model works. Do not quote results from that step as findings |
| The "shift index" for bird communities (step 7) | **Our own illustration**, not a fitted forecast |

Each step says clearly which of its inputs are real.

## Data sources and credit

- **Atlas of Living Australia** and its data providers, including BirdLife
  Australia (Birdata), Queensland WildNet and iNaturalist. Each record
  keeps its own licence: see [`data/README.md`](data/README.md).
- **BirdLife Australia**, for the Birdata survey table and for agreeing to
  the publication of the sound-recorder results.
- **Five open map layers** used in step 4 (Copernicus, ETH Zurich, NASA,
  Queensland Government, European Commission) and **three threat layers**
  used in step 7 (Queensland Government, Australian Government): credits
  and licences are in [`data/README.md`](data/README.md).
- **AlphaEarth Foundations Satellite Embedding dataset**: produced by Google
  and Google DeepMind, licensed under CC-BY 4.0. The 10 m values in step 3
  are read from the open copy hosted by
  [Source Cooperative](https://source.coop/tge-labs/aef).

## Citing this repository

Use the "Cite this repository" button on GitHub, which reads
[`CITATION.cff`](CITATION.cff). Please also credit the data providers
above.

## Licence

The code and guides in this repository are released under the
[Apache License 2.0](LICENSE).

That licence covers what we wrote. It does not cover the data: the tables
and layers keep the licences set by their providers, listed in
[`data/README.md`](data/README.md).

## Contact

Rob Clemens, Australian Research Data Commons. Please use the Issues tab for
questions and corrections.
