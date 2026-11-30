# Step 7. Bird communities: where to watch for change

> **The "shift index" in this step is our own illustration.** It is a
> reasoned guess at where a bird community is most likely to change. It is
> not from the paper the communities come from, and it is not a fitted
> forecast. The point is to show how such a guess becomes a survey plan,
> and to give you something to take apart and rebuild.

**Goal:** place 100 sound recorders to watch three bird communities: 75
"sentinel" sites where change is most likely, and 25 "reference" sites
where it is least likely.

This step leaves the Boobook behind. It uses only public data, and it runs
in R with no accounts.

## What to install

**R** (version 4.2 or newer), with four packages:

```r
install.packages(c("httr", "jsonlite", "terra", "glmnet"))
```

| Package | Used for |
|---|---|
| `httr`, `jsonlite` | Downloading record counts from the Atlas of Living Australia |
| `terra` | Reading and drawing maps |
| `glmnet` | The species models (penalised regression) |

## Run it

Run the scripts in RStudio (open the project file, open a script, click
*Source*) or with `Rscript` from a terminal.

| Script | What it does | Time |
|---|---|---|
| [`00_optional_make_threat_layers.R`](00_optional_make_threat_layers.R) | Optional: rebuilds the three threat layers from public map services | 5 minutes |
| [`01_download_species_counts.R`](01_download_species_counts.R) | Counts the records of 16 species in every 1 km cell | 3 minutes |
| [`02_fit_species_models.R`](02_fit_species_models.R) | A habitat model for each species, with a map of how sure it is | 20 minutes |
| [`03_choose_sensor_sites.R`](03_choose_sensor_sites.R) | The optimisation problem: where the 100 recorders go | under a minute |

```
Rscript 01_download_species_counts.R
Rscript 02_fit_species_models.R
Rscript 03_choose_sensor_sites.R
```

In a hurry? The counts and the finished species maps are included, so you
can run script 03 straight away and start changing the recipe.

## The table this step uses

**`outputs/records_per_cell.csv`**: one row for every 1 km cell with at
least one bird record since 2015, 9,890 rows, frozen as we downloaded it on
29 November 2026.

| cell | all_birds | brush_turkey | ey_robin | e_whipbird | ... |
|---|---|---|---|---|---|
| 24745 | 16 | 0 | 0 | 0 | ... |
| 25235 | 3 | 0 | 0 | 0 | ... |

| Column | Meaning |
|---|---|
| `cell` | The 1 km cell of the study grid, numbered the way the R package terra numbers cells |
| `all_birds` | Records of any bird in the cell: our measure of survey effort |
| one column per species | Records of that species in the cell. The short names are in [`species.csv`](species.csv) |

These are counts only. No individual records are downloaded or kept.

## The communities

Maron et al. (2026) sorted Australia's land birds into communities, using
standard 2-hectare surveys from BirdLife Australia's citizen-science
database. For each community they list the five species that most set it
apart. Three of the communities occur in
south-east Queensland:

| Community | The five species that set it apart |
|---|---|
| Eastern Wet Forest | Australian Brush-turkey, Eastern Yellow Robin, Eastern Whipbird, Wonga Pigeon, Golden Whistler |
| Eastern Coastal Woodland | White-cheeked Honeyeater, Little Wattlebird, Brown Honeyeater, Bar-shouldered Dove, Welcome Swallow |
| Eastern Tropical and Subtropical Woodland | Rainbow Lorikeet, Australian Magpie, Noisy Friarbird, Pale-headed Rosella, Blue-faced Honeyeater |

We add one more species, the **Noisy Miner**: an aggressive native
honeyeater that drives smaller birds out of the woodland it occupies. The
list is in [`species.csv`](species.csv). Edit it to try other species.

## The species models

Step 3 compared Boobook records with random background points, because
Boobooks are hard to find. These 16 birds are common and easy to see, so
we can do better. We take only the 1 km cells that birdwatchers have
surveyed well (at least 15 bird records of any kind since 2015: 3,080
cells). In those cells a species that was recorded is present, and one
that was not is taken as absent.

The more records a cell has, the longer its species list, so survey effort
goes into the model. Every map is then drawn at the same high effort (228
records). Read each map as: *the chance this species is on the list of a
well-surveyed 1 km cell.*

![Sixteen species maps](figures/species_maps.png)

*Bright yellow: very likely to be on the list. Dark purple: very unlikely.*

Each model is refitted 30 times on re-drawn data (a **bootstrap**). Where
the 30 maps agree we are sure; where they differ we are not.

Scores on 10 km blocks the model had never seen (AUC: 0.5 is a coin toss):

| Species | Map, effort held constant | Full model, with effort | Effort alone |
|---|---|---|---|
| Australian Brush-turkey | 0.76 | 0.82 | 0.70 |
| Eastern Yellow Robin | 0.82 | 0.86 | 0.65 |
| Eastern Whipbird | 0.81 | 0.85 | 0.66 |
| Wonga Pigeon | 0.85 | 0.88 | 0.68 |
| Golden Whistler | 0.74 | 0.83 | 0.71 |
| White-cheeked Honeyeater | 0.87 | 0.89 | 0.64 |
| Little Wattlebird | 0.78 | 0.82 | 0.69 |
| Brown Honeyeater | 0.68 | 0.79 | 0.72 |
| Bar-shouldered Dove | 0.71 | 0.82 | 0.73 |
| Welcome Swallow | 0.65 | 0.80 | 0.77 |
| Rainbow Lorikeet | 0.68 | 0.79 | 0.73 |
| Australian Magpie | 0.69 | 0.81 | 0.73 |
| Noisy Friarbird | 0.68 | 0.79 | 0.72 |
| Pale-headed Rosella | 0.68 | 0.78 | 0.69 |
| Blue-faced Honeyeater | 0.68 | 0.78 | 0.71 |
| Noisy Miner | 0.71 | 0.79 | 0.71 |

**What to notice.** The maps work well for birds tied to one kind of
country (Wonga Pigeon, White-cheeked Honeyeater, Eastern Whipbird). For
9 of the 16 species the map is no better than knowing how many
birdwatchers visited. Those nine include every species of the tropical
and subtropical woodland community, and the Noisy Miner. That is the
lesson of step 3 again, and it matters below: a community made of common
birds is hard to pin down, and so is the miner.

## From species to communities

For each community and each 1 km cell:

| Word | Meaning |
|---|---|
| **score** | The average probability of its five species |
| **likely** | At least four of the five species are more likely than not |
| **sure** | Still true after every probability is lowered by its uncertainty (one standard deviation of the 30 bootstrap maps) |

| Community | Likely in | Sure in |
|---|---|---|
| Eastern Coastal Woodland | 6% of the study area | 3% |
| Eastern Wet Forest | 19% | 13% |
| Eastern Tropical and Subtropical Woodland | 86% | 76% |

## The shift index

A place is worth watching when four things are true at once:

```
shift = community score        the community is there
      x (1 - miner here)       Noisy Miners are not there yet
      x miner nearby           but they are within about 3 km
      x (0.5 + threat)         and the land is under pressure
```

**Threat** is the average of three layers, each from 0 to 1: land the
regional plan earmarks for urban growth, how often the cell has burnt in
ten years, and whether it is outside a protected area. Their sources are
in [`../data/README.md`](../data/README.md).

A reference site is the opposite: the community is there, miners are far
away and threat is low.

## The optimisation problem

| Part | In this problem |
|---|---|
| **What you can choose** | Which 100 cells get a recorder |
| **What you want most of** | Total shift index at the 75 sentinel sites, and total reference index at the 25 reference sites |
| **The rules you must keep** | See below |

The rules:

1. **Each community gets 25 sentinel sites.**
2. At least 13 of each 25 are where we are *sure* the community occurs.
   The rest go where it is *likely*, and there a less certain map counts in
   a cell's favour, because a recorder there also improves the map.
3. Sentinel sites are at least 7.5 km apart.
4. Reference sites are at least 15 km apart, at least 7.5 km from any
   sentinel site, and only where we are sure the community occurs.
5. Every site has at least 20% tree cover in the surrounding country.

It is solved with the same greedy method as [step 5](../05_where_to_put_recorders):
take the best cell, rule out its neighbours, take the best of what is
left. The community with the least country chooses first, so that it is
not crowded out.

As in step 5, the script solves the problem twice, to show what rule 1
does.

## What it gives

![The sensor plan](figures/sensor_plan.png)

One panel for each community. Shading shows the shift index where the
community is likely: lighter means more likely to change. Circles are
sentinel sites and triangles are reference sites.

Sentinel sites for each community:

| Community | Plan 1, no sharing rule | Plan 2, shared | Of those, where sure | Reference sites |
|---|---|---|---|---|
| Eastern Coastal Woodland | 5 | 25 | 16 | 9 |
| Eastern Wet Forest | 54 | 25 | 22 | 8 |
| Eastern Tropical and Subtropical Woodland | 16 | 25 | 21 | 8 |

- **Without the sharing rule, one community takes most of the recorders.**
  Wet forest gets 54 of 75 and coastal woodland 5. You would learn a lot
  about one community and almost nothing about another.
- **Sharing costs little.** The shared plan keeps 94% of the total shift
  index of the unshared plan.
- **59 of the 75 sentinel sites are where we are sure the community
  occurs.** A recorder that goes where the community turns out to be
  absent tells you nothing about how it changes.
- **Sentinel and reference sites differ most in threat.** The middle
  sentinel site has a threat of 0.56 to 0.67, depending on the community.
  The middle reference site has a threat of 0, which means protected, not
  earmarked for development and unburnt in ten years. All 25 reference
  sites are in protected areas, against 2 of the 75 sentinel sites.
- **Reference sites are not free of Noisy Miners.** The chance of a miner
  at the middle reference site is 0.34 in wet forest and about 0.5 in the
  two woodlands. Miners are common in that country, so these are the least
  affected places available, not untouched ones.
- **Sentinel sites are not free of them either, whatever the recipe
  says.** The shift index looks for places where miners are "not there
  yet". But at the middle sentinel site a miner is already about as likely
  to be on the list as not (0.50 to 0.61). The miner map is no better than
  survey effort alone, so the two miner terms cannot do much here, and
  threat probably does most of the choosing.

The plan is saved as [`results/sensor_plan.csv`](results/sensor_plan.csv),
one row per site.

## Read the results with care

- **The shift index is made up.** Multiplying four numbers is a simple way
  to say "all four matter". Nobody has shown that it predicts change. The
  honest test is to put the recorders out and see.
- **"Absent" means "not recorded in a well-surveyed cell".** A shy bird can
  be missed. Step 4 shows the proper way to allow for that.
- **The woodland community is "likely" almost everywhere** because its
  five species are common almost everywhere, and their maps are the
  weakest. Its sites are spread widely for that reason.
- **Road rules are left out.** The plan in the talk also kept every site
  within 2 km of a minor road and back from busy roads. Those rules need a
  road layer. So the sites here differ from the ones in the talk. The
  models were also refitted in R for this repository.
- **Greedy is a rule of thumb**, as in step 5.

## Things to try

All the settings are at the top of `03_choose_sensor_sites.R`.

- Change `threat_weights` so that only fire counts:
  `c(development = 0, fire = 1, unprotected = 0)`. Where do the sentinel
  sites move?
- Set `sure_per_community` to 25. Can every community still fill its 25
  sites?
- Rewrite the shift index. Is "miner nearby" better as a multiplier or as
  a threshold?
- Add a community of your own to `species.csv`, run all three scripts and
  see where it sits.

## Credit

The communities and their species are from:

Maron, M., Indraswari, K., Mills-Anderson, J., Melton, C. B., Possingham,
H., Radford, J., Reside, A. E., ... Fraser, H. (2026). A typology of
Australian terrestrial bird communities. *Diversity and Distributions*,
32, e70143. <https://doi.org/10.1111/ddi.70143>

Records: Atlas of Living Australia and its data providers. Satellite
embeddings: AlphaEarth Foundations Satellite Embedding dataset, produced
by Google and Google DeepMind. Threat layers: Queensland Government and
Australian Government, see [`../data/README.md`](../data/README.md).
