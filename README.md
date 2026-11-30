# Boobook spatial demo

**From owl records to a survey plan, one step at a time.**

This repository is a teaching example. It walks through the methods behind
the talk *Improving survey design and distribution estimates for Powerful
Owl using passive acoustic monitoring, occupancy modelling, and spatial
optimisation* (Ecological Society of Australia conference, 2026), using a
common and widespread owl, the Southern Boobook (*Ninox boobook*), in
south-east Queensland.

It is written for someone who has done a little R and wants to see how the
pieces fit together. Every script explains what it does at the top, and has
a comment on every step.

> **Why the Boobook and not the Powerful Owl?** Powerful Owl nest sites are
> sensitive, so their locations are not published. The Boobook is not
> threatened, and exactly the same methods apply.

## The steps

Each step lives in its own folder, with its own guide. You can read them in
order, or start at any step.

| Step | What you learn | Written in |
|---|---|---|
| [1. Occurrence records](01_occurrence_records) | Download records from the Atlas of Living Australia and clean them | R |
| [2. AlphaEarth satellite data](02_alphaearth) | Get Google AlphaEarth embeddings: latest year, mean over years, neighbourhood functions, values at points | Earth Engine (JavaScript or Python) |
| [3. Habitat model](03_habitat_model) | Train a simple model on the embeddings, test it fairly, compare it with MaxEnt, draw the map and a map of how sure it is | R, plus two Earth Engine scripts in Python |
| [4. Occupancy model](04_occupancy_model) | Combine sound-recorder detections and public records, allowing for owls that were present but missed | R |
| [5. Where to put recorders](05_where_to_put_recorders) | An optimisation problem: place recorders to improve the map most, with a minimum number in every region | R |
| [6. Population model](06_population_model) | Follow territories through time and choose early-warning sites | R |
| [7. Bird communities](07_bird_communities) | Beyond one species: model 16 birds from public records, then place sentinel and reference recorders to watch three bird communities change | R |

Sound processing (uploading recordings, building a call recogniser,
clustering similar sounds) is not covered here. Those tools are being built
into [Ecosounds](https://www.ecosounds.org) and
[Open Ecoacoustics](https://openecoacoustics.org), and we recommend using
them there.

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

## What to install

**R, version 4.2 or newer.** This installs every R package the repository
uses:

```
Rscript install_packages.R
```

| R package | What it is for | Steps |
|---|---|---|
| `httr`, `jsonlite` | Downloading from web services | 1, 3, 4, 7 |
| `terra` | Reading, writing and drawing maps | 3, 4, 5, 6, 7 |
| `glmnet` | The linear classifier | 3, 7 |
| `maxnet` | MaxEnt | 3 |
| `spOccupancy` | Occupancy models | 4 |

**Python 3.10 or newer, only for Google Earth Engine.** Earth Engine has
official tools for JavaScript and Python, not for R. Python is used for
step 2, two scripts in step 3 and one optional script in step 4:

```
pip install -r requirements.txt
```

You also need a free Google Earth Engine account for those scripts. The
[step 2 guide](02_alphaearth) explains how to get one. Without it you can
still run steps 1, 5, 6 and 7, and follow step 3 by reading: its finished
maps are included.

Each step's guide repeats exactly what that step needs.

### How to run a script

Every script is run from inside its own folder. From a terminal:

```
cd 01_occurrence_records
Rscript download_ala_records.R
```

In RStudio, open the script, choose *Session > Set Working Directory > To
Source File Location*, then click *Source*.

## What is real and what is made up

| Item | Real or made up |
|---|---|
| Boobook occurrence records (step 1) | Real, downloaded by you from the Atlas of Living Australia |
| AlphaEarth satellite embeddings (step 2) | Real, from Google Earth Engine |
| Sound-recorder results (step 4) | Real. A person listened to and confirmed every detection |
| "Night surveys" and their zeros (step 4) | Real records, but the zeros are **inferred**, not observed. Step 4 explains how |
| Territory size, survival and breeding rates in the population model (step 6) | **Made up.** They are placeholders to show how the model works. Do not quote results from that step as findings. |

Each step says clearly which of its inputs are real.

## What runs today

| Step | Runs for anyone? |
|---|---|
| 1 | Yes |
| 2, 3 | Yes, with a free Earth Engine account |
| 4 | Yes. The spatial version of the model takes about three hours, so its maps are included |
| 5, 6 | Yes, using the maps included from steps 3 and 4 |
| 7 | Yes, with R alone and no accounts |

## Data sources and credit

- **Atlas of Living Australia** and its data providers, including BirdLife
  Australia (Birdata), Queensland WildNet and iNaturalist. Each record
  carries its own licence.
- **Five open map layers** used in step 4 (Copernicus, ETH Zurich, NASA,
  Queensland Government, European Commission): credits and licences are in
  [`data/README.md`](data/README.md).
- **AlphaEarth Foundations Satellite Embedding dataset**: produced by Google
  and Google DeepMind, licensed under CC-BY 4.0.

This repository does not contain copies of the records or embeddings. The
scripts download them from the source.

## Licence

The code and guides in this repository are released under the
[Apache License 2.0](LICENSE).

That licence covers what we wrote. It does not cover the data the scripts
download: those keep the licences set by their providers (see "Data sources
and credit" above).

## Contact

Rob Clemens, Australian Research Data Commons. Please use the Issues tab for
questions and corrections.
