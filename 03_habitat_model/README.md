# Step 3. A habitat model from AlphaEarth embeddings

**Goal:** a map of where the habitat looks like the places Boobooks are
recorded, with an honest test of how well it works.

The model learns from **embeddings**. An embedding is a list of 64 numbers
that Google's AlphaEarth model gives every 10 m square of land, summing up
what satellites see there through a year. Places that look alike get
similar numbers. [Step 2](../02_alphaearth) explains more.

Two questions are answered along the way:

1. **Which records should the model learn from?** Every place a Boobook was
   recorded, or only places that matter in the breeding season?
2. **Which method?** A simple linear classifier, or MaxEnt, the method most
   ecologists know?

The **linear classifier** is a logistic regression: a weighted sum of the
embedding numbers, with a penalty that shrinks unhelpful weights towards
zero. **MaxEnt** (short for maximum entropy) is a widely used method for
records without absences, which can also fit curved and stepped responses.

## What to install

**R** (version 4.2 or newer), with these packages. Nothing else: no Python
and no accounts.

```r
install.packages(c("terra", "glmnet", "maxnet", "jsonlite", "httr"))
```

| Package | Used for |
|---|---|
| `terra` | Reading maps and converting coordinates |
| `glmnet` | The linear classifier (penalised regression) |
| `maxnet` | MaxEnt |
| `httr`, `jsonlite` | Downloading from the Atlas of Living Australia; saving and reading the fitted model |

## Run it

The scripts are numbered in the order they run. Every table they need is
included, so you can also start at any one of them.

| Script | What it does | Time |
|---|---|---|
| [`01_make_training_points.R`](01_make_training_points.R) | Presence points from step 1 that fall inside the study area (2,041 of the 2,574), plus 3,000 random background points | seconds |
| [`01b_optional_sample_embeddings_1km.R`](01b_optional_sample_embeddings_1km.R) | Optional: looks up 1 km embeddings at your own points, with no account (see "10 m or 1 km?" below) | seconds |
| [`02_make_effort_layer.R`](02_make_effort_layer.R) | Maps where people look for birds | 1 minute |
| [`03_select_breeding_places.R`](03_select_breeding_places.R) | Picks out breeding-season places | seconds |
| [`04_fit_habitat_models.R`](04_fit_habitat_models.R) | Fits and tests the models | 10 minutes |
| [`05_map_habitat.R`](05_map_habitat.R) | Draws the 1 km maps and a 10 m close-up | 1 to 10 minutes the first time, seconds after that |
| [`06_map_uncertainty.R`](06_map_uncertainty.R) | Maps how sure the model is, four ways | 3 minutes |

```
Rscript 01_make_training_points.R
Rscript 02_make_effort_layer.R
Rscript 03_select_breeding_places.R
Rscript 04_fit_habitat_models.R
Rscript 05_map_habitat.R
Rscript 06_map_uncertainty.R
```

Between scripts 01 and 04 the points need their satellite embeddings. We
looked those up at 10 m with Google Earth Engine
(`../02_alphaearth/python/03_sample_embeddings_at_points.py`, 25 minutes)
and the result is included as `outputs/training_table.csv`, so you do not
have to.

Two scripts replace files that later scripts and steps build on:
`02_make_effort_layer.R` replaces `../data/effort_bird_records_1km.tif`
with today's counts, and `04_fit_habitat_models.R` replaces the fitted
models in `results/`. Run them freely, but expect later numbers to shift a
little. To get our versions back, download the repository again.

## The tables this step uses

All are in [`outputs/`](outputs), frozen as we used them.

**`training_table.csv`**: one row per point, 5,041 rows (2,041 presence
points and 3,000 background points). This is what the models are fitted
to. It is three presence points shorter than the table behind the results
below: see the first note under "Read the results with care".

| lon | lat | pa | record_id | data_resource | licence | latest_A00 | ... | mean_A63 |
|---|---|---|---|---|---|---|---|---|
| 151.57305 | -28.93778 | 1 | 927acb0e-... | BirdLife Australia, Birdata | CC-BY-NC 3.0 (Int) | 0.0416 | ... | ... |
| 151.57222 | -28.93056 | 1 | 927bc9bf-... | BirdLife Australia, Birdata | CC-BY-NC 3.0 (Int) | 0.0670 | ... | ... |
| 153.02456 | -25.35191 | 0 | | | | -0.0630 | ... | ... |

| Column | Meaning |
|---|---|
| `lon`, `lat` | Where the point is, in degrees |
| `pa` | 1 = a Boobook was recorded here (presence), 0 = a random background point |
| `record_id`, `data_resource`, `licence` | For presence points: the Atlas record, who supplied it, and its licence. Blank for background points |
| `latest_A00` to `latest_A63` | The 64 AlphaEarth numbers for the 10 m pixel under the point, for 2024 |
| `mean_A00` to `mean_A63` | The same, averaged over 2017 to 2024 |

**`training_points.csv`** is the same table before the embeddings are
added. **`breeding_places.csv`** lists the 83 breeding-season places: `lon`,
`lat`, the most weeks with a record in one season, the number of seasons
that reached three weeks, the number of records, and the main supplier.

### 10 m or 1 km?

Each training point above carries the embedding of the **10 m** pixel it
falls in. Getting those needs Google Earth Engine. If you change the
points, for another species say, you can skip that:
`01b_optional_sample_embeddings_1km.R` gives each point the embedding of
the **1 km** cell it falls in, from `data/alphaearth_1km.tif`, in two
seconds.

It costs some accuracy. Fitted to 1 km values, the linear classifier's map
scores 0.83 for all records, against 0.86 with 10 m values. Two points
300 m apart get the same numbers at 1 km, so the model cannot see what
makes one of them different. For a species tied to fine detail, such as
the Powerful Owl and its nest trees, use 10 m.

## The ideas

### Presence and background

A habitat model compares places where the species was recorded (presence)
with a random sample of the study area (background), here kept at least
500 m from any presence point. Background points are **not** absences.
Nobody checked them. They describe what is available, so the model can
learn what is different about the places with records.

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
on whole blocks the model has never seen. The blocks are dealt into five
groups, called **folds**, and each fold takes a turn as the test set. The
score is the AUC: 0.5 is a coin toss, 1.0 is perfect.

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

- **Knowing where birdwatchers go predicts Boobook records at least as
  well as the habitat map does.** Effort alone scores 0.863. The best map
  scores 0.855. This is the most important result of the step, and it is a
  warning.
- **The full model looks better than its map.** With the effort variable
  switched on, every model scores 0.89 to 0.91. Many studies would report
  that number. It mostly measures the birdwatchers.
- **The linear classifier and MaxEnt make equally good maps from all the
  records** (0.86, 0.85, 0.85). The differences are smaller than the
  spread between test folds. The linear classifier is much simpler, a
  weighted sum of the embedding numbers, and ten times faster to fit.
- **With only 70 places the linear classifier scores higher** (0.82
  against 0.73 and 0.74). But its penalty was chosen on the same test
  folds that give the score, so part of that lead is the choosing. And
  look at the spread of the symbols: one test fold scored 0.63 and another
  0.93. Seventy points cannot give a steady answer.
- **Seventy places did not match two thousand records** (0.82 against
  0.86). The two scores are measured on different test points, so treat
  this as a hint, not a ranking.

![Habitat maps](figures/habitat_maps.png)

*Colour shows rank, not probability: 1 is the most suitable cell in the
panel and 0 the least.*

The two maps agree broadly (correlation 0.82 at 1 km) but not in detail.

**How the maps are drawn.** A linear model is a weighted sum, so wherever
we have the 128 embedding numbers we can work out the suitability.

- The **1 km maps** use the embeddings bundled in
  `data/alphaearth_1km.tif`. No internet is needed.
- The **10 m close-up** of Mount Coot-tha Forest reads a small window of
  the original 10 m embeddings straight from the open copy of the dataset
  on [Source Cooperative](https://source.coop/tge-labs/aef). No account is
  needed. The first run downloads a few hundred megabytes and keeps a
  copy.

We checked both against the same maps made in Google Earth Engine. The
1 km maps agree to within 0.0002 and the 10 m close-ups agree exactly.

The close-up is the link to the talk. The Powerful Owl nest map there is a
10 m map of the whole region, made the same way.

## How sure is the map?

A habitat map is a prediction. A second map should say how far to trust
it. Many published habitat maps leave that second map out, and the reader
is left to assume the map is equally good everywhere.

[`06_map_uncertainty.R`](06_map_uncertainty.R) makes the second map by asking one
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
the cell sits in the same place in every map. In panels 1 and 2, which
compare 30 maps, about 0.29 is what you would get if the cell were ranked
at random each time. Panels 3 and 4 compare just two maps, and there
random ranking would give about 0.21 for a typical cell.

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
- **The method hardly matters.** The linear classifier and MaxEnt (here
  with straight-line and curved responses only) give almost the same map:
  their ranks correlate 0.98. The choice people argue about most makes the
  least difference here.
- **Few records, much doubt.** A typical cell moves about four times as
  far in the map built from 70 places as in the map built from 2,044.
- **Swapping all records for breeding-season places moves a typical cell
  by 0.06**, three times as far as swapping the method, and one cell in
  ten by 0.18 or more, mostly in the west, the south and along the coast.
  But be careful what you conclude. The map built from 70 places is noisy
  by itself (panel 2: a typical spread of 0.11), and that noise is enough
  to explain most of this difference. So the comparison cannot separate
  "which records" from "how few records".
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
different questions. A bootstrap shows how much one model depends on the
records it happened to get. Comparing models shows what the choices you
made, of method and of records, did to the map.

The maps are saved in `results/`:

| File | What it holds |
|---|---|
| `boobook_uncertainty_1km_<set>.tif` | Panels 1 and 2: the spread of rank, and the spread of the suitability score itself |
| `boobook_disagreement_1km.tif` | Panels 3 and 4 |
| `uncertainty_summary.csv` | The table above |

## Read the results with care

- **The tables are three records shorter than the ones the models saw.**
  The results in this guide were fitted with 2,044 presence points. Three
  of those records carried a licence that does not allow changed versions
  to be shared, so we have taken them out of the tables, which now hold
  2,041. We refitted without them to check. Effort alone stays at 0.863,
  the linear classifier's map moves from 0.855 to 0.856, and no average
  score moves by more than 0.002. If you run script 04 you will see those
  slightly different numbers, and the scores of the single test folds will
  differ by more.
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
- **The effort layer counts every bird record, the Boobook's own
  included.** That could give "effort alone" a head start. We checked.
  Boobook records are 0.3% of the records in the layer, and with them
  taken out effort alone still scores 0.863.
- **Background points are kept 500 m away from presence points.** That
  makes the two groups a little easier to tell apart. We tested it with
  1 km embeddings. Without the gap, every score for all records falls by
  about 0.005 (effort alone to 0.859, the linear classifier's map from
  0.830 to 0.825). The noisier scores for the 70 breeding-season places
  fall by more. No conclusion changes.
- **Records come from every year, the satellite data from 2017 to 2024.**
  A place where a Boobook was recorded in 1995 is described as it looks
  now.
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

- Change `min_weeks` in `03_select_breeding_places.R` to 2 or 4. How do the
  number of places and the score change?
- In `06_map_uncertainty.R`, set `block_degrees` to 0.01, so the bootstrap
  re-draws small blocks. Does the map look more certain or less? Which
  answer do you believe, and why?
- Change `block_degrees` in `04_fit_habitat_models.R` to 0.01 (about 1 km).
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
