# Step 5. Where to put the next recorders: an optimisation problem

**Goal:** choose 120 new sites for sound recorders that would improve the
Boobook occupancy map the most, while making sure every region gets at
least a minimum number of recorders.

## What to install

**R** (version 4.2 or newer) and one package:

```r
install.packages("terra")
```

`terra` reads the maps, adds up the uncertainty around each cell and draws
the picture.

## Run it

You need the two occupancy maps from step 4 and the habitat map from
step 3. All three are included in the repository. Run the script in
RStudio (open the project file, open the script, click *Source*) or with
`Rscript` from a terminal:

```
Rscript 01_choose_recorder_sites.R Bs
```

It takes about a minute. `Bs` says which occupancy model from step 4 to
use: the spatial version, whose map of uncertainty is the most honest. In
RStudio, *Source* uses Bs without being told.

## The idea

Step 4 produced two maps: our best estimate of where Boobooks are, and how
unsure we are. A new recorder teaches us most where we are least sure. So
we place recorders to soak up as much uncertainty as we can.

## The optimisation problem

An optimisation problem has three parts. Here they are in plain words.

| Part | In this problem |
|---|---|
| **What you can choose** | Which 120 of the 72,564 cells get a recorder |
| **What you want most of** (the objective) | Uncertainty that lies within 5 km of a recorder |
| **The rules you must keep** (the constraints) | See below |

The rules:

1. Recorders are at least 4 km apart.
2. No new recorder in the same 1 km cell as one we already have, or in
   the eight cells around it.
3. Half go in likely habitat (the best quarter of the habitat map) and
   half in unlikely habitat (the worst quarter). A model is only tested
   where it says "no" if somebody goes and listens there.
4. **Every region gets at least 15 recorders.**

Rule 4 is the interesting one. Recorders placed only where the map is
weakest can leave whole districts with none. Managers, volunteers and
funders are spread across the regions, and a region with no recorder can
never surprise you. But every rule you add can only make the best answer
worse, or leave it the same. So the question is: **what does rule 4 cost?**

To find out, the script solves the problem twice:

- **Plan 1, best for the map:** rules 1 to 3 only.
- **Plan 2, at least 15 a region:** rules 1 to 4.

## How it is solved

Nobody can check every possible set of 120 cells. There are far more of
them than atoms in the universe. The script uses a **greedy** method:

1. Pick the single best cell.
2. Count the uncertainty within 5 km of it as covered, and rule out every
   cell within 4 km.
3. Pick the best of what is left. Repeat until 120 are chosen.

In each half of the habitat, the first 30 picks are the *most uncertain
cells*: the single cells where the map is least sure. The next 30 are *gap
fillers*: cells whose surroundings hold the most uncertainty not yet near
a recorder.

The regional rule is added with one idea. While there are plenty of picks
left, choose freely. Once the picks left only just cover what the regions
still need, choose only from the regions that are short. In the code this
is the block marked `THE REGIONAL RULE`.

The six regions are made by grouping the cells into compact clumps by
position (k-means), numbered from north to south. They are a stand-in. In
real work you would use the regions that matter to the people involved,
such as council areas or catchments.

## What it gives

![Two recorder plans](figures/recorder_plans.png)

Lighter shading means a less certain map. Triangles are the most uncertain
cells and circles are gap fillers. White markers are in likely habitat and
black markers in unlikely habitat. White lines are the region boundaries.

Recorders in each region (1 is the northernmost):

| Region | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| Plan 1, best for the map | 31 | 32 | 23 | 22 | 8 | 4 |
| Plan 2, at least 15 a region | 28 | 32 | 15 | 15 | 15 | 15 |

Plan 1 leaves the two southern regions, 5 and 6, with 8 and 4 recorders.
Region 5, in the south-east, is where the map is already surest (the
darkest shading). Region 6 is the smallest, with about half the cells of
the others. Plan 2 moves 18 of the 120 sites to bring both regions up to
15, taking them from regions 1, 3 and 4. It keeps 99.4% of the uncertainty
that plan 1 covers. Here the regional rule is almost free.

### The price of the regional rule

The script then solves the problem for stricter and stricter minimums:

| Minimum per region | Value kept, percent of plan 1 | Sites that moved | Fewest in any region |
|---|---|---|---|
| None (plan 1) | 100.0 | 0 | 4 |
| 10 | 99.9 | 8 | 10 |
| 15 (plan 2) | 99.4 | 18 | 15 |
| 20 (an even split) | 100.5 | 37 | 20 |

- **Check whether a rule binds.** Plan 1 already gives every region at
  least 4, so a minimum of 4 or fewer asks for nothing new. A rule like
  that is called *not binding*, and it costs nothing. Always check before
  you argue about a rule.
- **A minimum of 10 moves 8 sites, and a minimum of 15 moves 18.** Both
  cost under one percent, which is less than this method can measure (see
  the next point).
- **A minimum of 20 scores higher than plan 1.** That should be impossible:
  adding a rule can never improve the true best answer. It happens because
  the greedy method does not find the true best answer. The rule pushed it,
  by luck, into a slightly better plan. Treat differences of a percent or
  so as noise.
- **The price depends on the problem.** In the Powerful Owl work, where the
  existing recorders sat in two of six regions, requiring 10 new recorders
  in every region cost about 4% of the plan's value. (That figure is from
  the talk. It cannot be checked from this repository.)

The files:

| File | What it holds |
|---|---|
| `results/recorder_plan_best.csv` | Plan 1, one row per site, with the centre of its 1 km cell |
| `results/recorder_plan_min_per_region.csv` | Plan 2, the same layout |
| `results/recorders_per_region.csv` | The table above |
| `results/price_of_the_regional_rule.csv` | The price table |

## Read the results with care

- **Greedy is a rule of thumb, not a proof.** It gives a good plan, not
  certainly the best one. An exact method (integer programming) could do a
  little better and would be much slower. If a stricter rule ever seems to
  *improve* the result, that is the greedy method showing its limits, not
  a free lunch.
- **"Uncertainty within 5 km" is a stand-in for what we really want**,
  which is a better map after the recorders come back. The honest test is
  to collect the data and refit the model.
- **The plan is only as good as the uncertainty map.** That is why step 4
  spends so long on the spatial model.
- **Even the map's own random noise moves sites.** The spatial map in
  step 4 is built from random draws, so drawing it again from the same
  fitted model gives a very slightly different map. We did that and solved
  the problem again. Of the 120 sites in plan 1, 70 stayed exactly where
  they were and another 30 moved less than 5 km. The number of recorders
  in each region changed by up to three. The price of the regional rule
  stayed under one percent. So trust the pattern and the price, and treat
  the exact sites as one good answer among many.
  [Step 4](../04_occupancy_model#run-it-twice-answers-that-change-a-little-each-time)
  says why this happens and what to do about it.
- **120 recorders cannot cover a region this size.** Even plan 1 puts only
  12% of the map's total uncertainty within 5 km of a recorder.
- **Change the question and the answer moves.** In the talk, the plan
  shifted when the aim changed from one owl to eleven species.

## What is left out

The real plan also required each site to be within 2 km of a minor road and
set back from busier roads, so that people can reach it and traffic does
not drown the recording. Those rules need a road layer and are not in this
teaching version.

Within the chosen 1 km cell, the Powerful Owl plan put the recorder on the
10 m pixel with the best habitat. You can do the same with the 10 m habitat
map from step 3.

## Things to try

All the settings are at the top of the script.

- Change `min_per_region` to 18. How many sites move, and what does it
  cost?
- Change `n_regions` to 3, then 12. Does the rule cost more with many
  small regions?
- Change `reach_km` from 5 to 2. Do the gap fillers bunch together or
  spread out?
- Run it with `B` in place of `Bs`. The uncertainty map is different, and
  so is the plan.
