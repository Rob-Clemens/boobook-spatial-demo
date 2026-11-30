# Step 3. A habitat model from AlphaEarth embeddings

**Goal:** a map of where the habitat looks like the places Boobooks are
recorded, with an honest test of how well it works.

Two questions are answered along the way:

1. **Which records should the model learn from?** Every place a Boobook was
   recorded, or only places that matter in the breeding season?
2. **Which method?** A simple linear classifier, or MaxEnt, the method most
   ecologists know?

## What to install

This step is written in R, apart from the two scripts that talk to Google
Earth Engine.

**R** (version 4.2 or newer), with these packages:

```r
install.packages(c("terra", "glmnet", "maxnet", "jsonlite", "httr"))
```

| Package | Used for |
|---|---|
| `terra` | Reading maps and converting coordinates |
| `glmnet` | The linear classifier (penalised regression) |
| `maxnet` | MaxEnt |
| `httr`, `jsonlite` | Downloading from the Atlas of Living Australia; saving the fitted model |

**Python**, only for the two Earth Engine scripts (see
[step 2](../02_alphaearth) for the account you need):

```
pip install earthengine-api pandas numpy rasterio matplotlib
```

> **Why is some of this in Python?** Google Earth Engine has official tools
> for Python and JavaScript only. Everything that does not need Earth
> Engine is in R.

## Run it

Run each script from inside this folder. In RStudio, open the script and
choose *Session > Set Working Directory > To Source File Location* first.

| Order | Script | Language | What it does | Time |
|---|---|---|---|---|
| a | [`make_training_points.R`](make_training_points.R) | R | Presence points from step 1, plus 3,000 random background points | seconds |
| | `../02_alphaearth/python/03_sample_embeddings_at_points.py` | Python | Looks up the embeddings at all those points | 25 minutes |
| b | [`make_effort_layer.R`](make_effort_layer.R) | R | Maps where people look for birds | 1 minute |
| c | [`select_breeding_places.R`](select_breeding_places.R) | R | Picks out breeding-season places | seconds |
| d | [`fit_habitat_models.R`](fit_habitat_models.R) | R | Fits and tests the models | 10 minutes |
| e | [`map_habitat.py`](map_habitat.py) | Python | Draws the maps | 2 minutes |
| f | [`map_uncertainty.R`](map_uncertainty.R) | R | Maps how sure the model is, four ways | 3 minutes |

```
Rscript make_training_points.R
python ../02_alphaearth/python/03_sample_embeddings_at_points.py outputs/training_points.csv outputs/training_table.csv
Rscript make_effort_layer.R
Rscript select_breeding_places.R
Rscript fit_habitat_models.R
python map_habitat.py
Rscript map_uncertainty.R
```

No Earth Engine account? You can still read the scripts, and the finished
1 km maps, with their uncertainty maps, are in [`results/`](results) for
use in step 4.

## The ideas

### Presence and background

A habitat model compares places where the species was recorded (presence)
with a random sample of the whole study area (background). Background
points are **not** absences. Nobody checked them. They describe what is
available, so the model can learn what is different about the places with
records.

### Records follow people

![Survey effort](figures/survey_effort.png)

Half of all bird records since 2015 fall in the busiest 0.2% of 1 km cells.
If we ignore that, the model learns "owls like suburbs". We give the model
a survey effort layer as an extra variable, then hold effort constant when
drawing the map.

### A fair test, part 1: spatial blocks

Nearby places look alike. If we train on a point and test on its neighbour
100 m away, the model scores well without learning anything that carries to
new country. So we cut the map into blocks of about 10 km and always test
on whole blocks the model has never seen. The score is the AUC: 0.5 is a
coin toss, 1.0 is perfect.

### A fair test, part 2: score the map, not the model

The model has 129 variables: 128 that describe the land and one that
describes the birdwatchers. The map is drawn with the birdwatcher variable
held constant. So that is how we test it. If we tested the full model, it
could score well just by knowing where people go, and we would give the map
credit it has not earned.

The script also prints a yardstick: how well can you tell presence points
from background points using **survey effort alone**, with no model?

### Breeding-season places

A Boobook record can be a bird passing through. For the Powerful Owl we
trained on nest trees. Few Boobook nests are on record, so we use a
stand-in: a place where a Boobook was recorded in **three or more different
weeks of one breeding season** (August to January). That rule gives 83
places, 70 of them inside the study area.

## What we found

Scores are AUC on blocks the model had never seen (mean of five tests).
The three model columns are scores **of the map**, with survey effort held
constant.

| Records used | Presence points | Survey effort alone | Linear classifier | MaxEnt | MaxEnt, smoother |
|---|---|---|---|---|---|
| All records | 2,044 | 0.86 | **0.86** | 0.85 | 0.85 |
| Breeding-season places | 70 | 0.90 | **0.82** | 0.73 | 0.74 |

![Model comparison](figures/model_comparison.png)

- **Knowing where birdwatchers go predicts Boobook records as well as the
  habitat map does.** Effort alone scores 0.86. The best map scores 0.86.
  This is the most important result of the step, and it is a warning.
- **The full model looks better than its map.** With the effort variable
  switched on, every model scores 0.89 to 0.91. Many studies would report
  that number. It mostly measures the birdwatchers.
- **The linear classifier and MaxEnt make equally good maps from all the
  records** (0.86, 0.85, 0.85). The differences are smaller than the
  spread between test folds. The linear classifier is much simpler, a
  weighted sum of the embedding numbers, and ten times faster to fit.
- **With only 70 places the linear classifier holds up better** (0.82
  against 0.73 and 0.74), but look at the spread of the symbols: one test
  fold scored 0.63 and another 0.93. Seventy points cannot give a steady
  answer.
- **Seventy places did not match two thousand records** (0.82 against
  0.86).

![Habitat maps](figures/habitat_maps.png)

The two maps agree broadly (correlation 0.82 at 1 km) but not in detail.

## How sure is the map?

A habitat map is a prediction. A second map should say how far to trust
it. Most published habitat maps leave that second map out, and the reader
is left to assume the map is equally good everywhere.

[`map_uncertainty.R`](map_uncertainty.R) makes the second map by asking one
question four times: **if we had done one thing differently, how far would
each cell move?**

| | What we change | How |
|---|---|---|
| 1 | Re-draw the records, all 2,044 | A **bootstrap**: pick whole 10 km blocks at random, with replacement, refit the model and map it, 30 times |
| 2 | Re-draw the records, 70 breeding-season places | The same, for the model built from far fewer points |
| 3 | Change the method | Keep the records, swap the linear classifier for MaxEnt |
| 4 | Change the records | Keep the method, swap all records for the breeding-season places |

For every 1 km cell we measure how far its rank moves between the maps
being compared. We call that the **spread of rank**. A spread of 0 means
the cell sits in the same place in every map. About 0.29 is what you would
get if the cell were ranked at random.

![Four maps of uncertainty](figures/habitat_uncertainty.png)

*Dark: the cell keeps its place, so we are sure. Bright: its rank moves a
lot, so we are not. All four panels use the same scale.*

| What we changed | Typical spread of rank | One cell in ten is above |
|---|---|---|
| 1. Re-draw the records, all 2,044 | 0.03 | 0.06 |
| 2. Re-draw the records, 70 places | 0.11 | 0.18 |
| 3. Change the method | 0.02 | 0.06 |
| 4. Change the records | 0.06 | 0.18 |

- **Panel 1 is nearly black, and that is a real result.** With 2,044
  records, drawing a different sample of them hardly moves the map. It
  does not mean the map is right: see "steady is not the same as right"
  below.
- **The method hardly matters.** The linear classifier and MaxEnt give
  almost the same map (their ranks correlate 0.98). The choice people
  argue about most makes the least difference here.
- **Which records you trust matters two to three times more.** Swapping
  all records for breeding-season places moves a typical cell by 0.06, and
  one cell in ten by 0.18 or more, mostly in the west, the south and along
  the coast. No bootstrap of either model on its own shows you this.
- **Few records, much doubt.** A typical cell moves about four times as
  far in the map built from 70 places as in the map built from 2,044.
- **The test scores hid all of this.** The two maps score 0.86 and 0.82.
  Report only the score and they look almost equally trustworthy.
- **With few records, the map is least sure where nobody looks.** In the
  70-place map the typical spread is 0.05 where there are 15 or more bird
  records nearby, and 0.12 where there are none.
- **Steady is not the same as right.** The all-records map is just as
  steady where nobody has ever recorded a bird (0.03) as where many people
  have (0.03). All 30 refits learned from records gathered where people go,
  so they share the same blind spots, and they agree with each other. A
  bootstrap measures how much the map depends on which records we happened
  to get. It does not measure bias. Step 4's spatial model is better at
  saying "I do not know" far from the data.

So which uncertainty should you report? All that you can. They answer
different questions, and the doubt that comes from choosing which records
to trust is one that a single model can never show.

The maps are saved in `results/`:

| File | What it holds |
|---|---|
| `boobook_uncertainty_1km_<set>.tif` | Panels 1 and 2: the spread of rank, and the spread of the suitability score itself |
| `boobook_disagreement_1km.tif` | Panels 3 and 4 |
| `uncertainty_summary.csv` | The table above |

A useful by-product: the script checks that the weights from step 3d,
applied in R to the 1 km embeddings in `data/alphaearth_1km.tif`, give the
same 1 km map that Earth Engine drew (correlation 1.000). So once you have
a fitted model, you need Earth Engine only for the 10 m close-up.

## Read the results with care

- **The maps show rank, not probability.** A strongly penalised model keeps
  all its scores close together, so we colour each map by rank.
- **AUC here compares presences with background, not with true absences.**
  It says the model can tell recorded places from random places. It does
  not say an owl lives in every bright pixel.
- **Holding effort constant does not remove all the bias.** The embeddings
  can see suburbs too, so some of "where people look" leaks into the
  habitat part of the model. Both maps rank leafy suburbs highly. Boobooks
  do live in suburbs, but this is also what leftover observer bias would
  look like. Step 4, which uses sound recorders and repeat visits, is the
  proper check.
- **Breeding-season places are not nests.** They are places with a resident
  owl, located to about 100 m, and they need an observer who came back at
  least three times. That is why effort alone scores even higher for them
  (0.90).
- **The linear classifier had a small head start.** Its penalty was chosen
  using the same test blocks that give the score. MaxEnt's two settings
  were fixed in advance. A stricter test would choose the penalty inside
  each training set (nested cross-validation).
- **Software matters.** An earlier draft of this step fitted MaxEnt with a
  different package (elapid, in Python) and scored it 0.03 to 0.05 lower
  on the same points. Before concluding that one method beats another,
  check that both have been given a fair run.

## Things to try

- Change `min_weeks` in `select_breeding_places.R` to 2 or 4. How do the
  number of places and the score change?
- In `map_uncertainty.R`, set `block_degrees` to 0.01, so the bootstrap
  re-draws small blocks. Does the map look more certain or less? Which
  answer do you believe, and why?
- Change `block_degrees` in `fit_habitat_models.R` to 0.01 (about 1 km).
  What happens to the scores? If they go up, why is that not good news?
- Look at the `with_effort_auc_mean` column in
  `results/model_comparison.csv`. For the breeding-season places MaxEnt
  beats the linear classifier there, but makes the worse map. Why?

## Credit

Records: Atlas of Living Australia and its data providers. Satellite
embeddings: AlphaEarth Foundations Satellite Embedding dataset, produced by
Google and Google DeepMind. The linear classifier is fitted with the
[glmnet](https://glmnet.stanford.edu) R package and MaxEnt with the
[maxnet](https://cran.r-project.org/package=maxnet) R package.
