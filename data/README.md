# Data in this repository

This folder holds the inputs that several steps share. Each one is listed
below with its source and licence. The code in this repository is under
the Apache licence; the data are not: they keep their providers' licences.

| File | What it is | Made by |
|---|---|---|
| `study_area_1km.tif` | The study area in south-east Queensland as a grid of 1 km cells: 1 inside, 0 outside. 72,564 cells, the same area as the Powerful Owl analysis. Map projection UTM zone 56 south (EPSG:32756). | This project |
| `effort_bird_records_1km.tif` | Survey effort: bird records per 1 km cell since 2015. | `03_habitat_model/02_make_effort_layer.R`, from Atlas of Living Australia counts |
| `covariates_1km.tif` | Five 1 km map layers used by the occupancy model (see below). Used in steps 4, 6 and 7. | This project, through Google Earth Engine, from the open sources below. `04_occupancy_model/00_optional_make_map_layers.R` rebuilds it in R with no account |
| `alphaearth_1km.tif` | AlphaEarth satellite embeddings on the 1 km grid: 128 layers (`latest_A00` to `latest_A63` for 2024, `mean_A00` to `mean_A63` for the mean of 2017 to 2024). Stored as whole numbers: divide by 10,000. Used in steps 3 and 7. | `02_alphaearth/python/04_download_1km_grid.py`, from Google Earth Engine |
| `threat_layers_1km.tif` | Three 1 km layers used in step 7, each from 0 to 1: `development`, `fire`, `unprotected` (see below). | `07_bird_communities/00_optional_make_threat_layers.R`, from the public map services below |
| `recorder_weeks_1km.csv` | Weekly Southern Boobook results from 114 sound recorders, 2020 to 2023 (see below). Used in steps 4 and 5. | This project |
| `birdata_survey_weeks_1km.csv` | Bird surveys from BirdLife Australia's Birdata, summed to 1 km cells and weeks (see below). Used in step 4. | This project, from a Birdata extract |

## The five map layers, their sources and licences

| Layer in `covariates_1km.tif` | Source | Licence |
|---|---|---|
| `tree_cover_nearby_pct` | Copernicus Global Land Service Land Cover 100 m, collection 3, epoch 2019, tree cover fraction | CC-BY 4.0 |
| `canopy_height_m` | ETH Global Canopy Height 2020 (10 m) | CC-BY 4.0 |
| `ndvi` | MODIS MOD13Q1 version 6.1 vegetation indices, mean of 2019 to 2023 (250 m) | No restrictions on use under NASA's open data policy; NASA asks to be cited |
| `remnant_cover_pct` | Queensland regional ecosystem mapping, version 13.1 (remnant 2021), read from the Queensland Government's public map service | CC-BY 4.0 |
| `people_per_km2_log10` | GHSL population grid GHS-POP R2023A, year 2020 (100 m) | CC-BY 4.0 |

The file in the repository was made through Google Earth Engine. The R
script that rebuilds it reads the same products from their public homes:
Zenodo (tree cover), ETH Zurich (canopy height), Microsoft's Planetary
Computer (MODIS), the Queensland Government's map service (remnant
vegetation) and the European Commission (population). The rebuild agrees
closely with the file here but not exactly: the comparison is in the
[step 4 guide](../04_occupancy_model).

Please cite the sources if you reuse these layers:

- Buchhorn, M., Smets, B., Bertels, L., De Roo, B., Lesiv, M.,
  Tsendbazar, N.-E., Herold, M., & Fritz, S. (2020). Copernicus Global
  Land Service: Land Cover 100m: collection 3: epoch 2019: Globe (version
  V3.0.1). Zenodo. <https://doi.org/10.5281/zenodo.3939050>
- Buchhorn, M., Lesiv, M., Tsendbazar, N.-E., Herold, M., Bertels, L., &
  Smets, B. (2020). Copernicus Global Land Cover Layers: Collection 2.
  *Remote Sensing*, 12(6), 1044. <https://doi.org/10.3390/rs12061044>
- Lang, N., Jetz, W., Schindler, K., & Wegner, J. D. (2023). A
  high-resolution canopy height model of the Earth. *Nature Ecology &
  Evolution*, 7, 1778-1789. <https://doi.org/10.1038/s41559-023-02206-6>
- MODIS MOD13Q1 version 6.1, NASA LP DAAC.
  <https://doi.org/10.5067/MODIS/MOD13Q1.061>
- Remnant vegetation cover, 2021, Queensland (version 13.1). © State of
  Queensland (Department of Environment, Science and Innovation) 2024.
  <https://www.data.qld.gov.au/dataset/remnant-vegetation-cover-2021-queensland>
- Schiavina, M., Freire, S., Carioli, A., & MacManus, K. (2023). GHS-POP
  R2023A: GHS population grid multitemporal (1975-2030). European
  Commission, Joint Research Centre.
  <https://doi.org/10.2905/2FF68A52-5B5B-4A22-8F40-C41DA8332CFE>

## The AlphaEarth 1 km layers

`alphaearth_1km.tif` is our own summary of the AlphaEarth Foundations
Satellite Embedding dataset, which is produced by Google and Google
DeepMind and licensed under CC-BY 4.0. What we changed: the 10 m data were
read at 1 km through Google Earth Engine, which returns an average over a
block of 10 m pixels near the centre of each cell; the eight yearly values
were averaged to make the `mean_` layers; and the numbers were multiplied
by 10,000 and rounded. Please cite Brown et al. (2025), given in the
[step 2 guide](../02_alphaearth), if you reuse the file.

## The three threat layers, their sources and licences

Each layer runs from 0 (no pressure) to 1 (high). The first two were made
by drawing the source maps at about 330 m and averaging to 1 km. The third
was made by converting the protected-area outlines to 1 km cells.

| Layer in `threat_layers_1km.tif` | What it measures | Source | Licence |
|---|---|---|---|
| `development` | Land the regional plan earmarks for growth: Urban Footprint and development areas count 1, Rural Living Area 0.5 | South East Queensland Regional Plan 2023 (ShapingSEQ), regional land use categories and development areas, Queensland Government | CC BY 3.0 Australia |
| `fire` | Number of years from 2016 to 2025 in which more than a quarter of the cell burnt, divided by 3 and capped at 1 | Fire scar mapping Queensland (Landsat and Sentinel-2 fire scars), Queensland Government | CC BY 4.0 |
| `unprotected` | 1 outside protected areas, 0 inside | Collaborative Australian Protected Areas Database (CAPAD) 2024, terrestrial, Australian Government | CC BY |

Credit lines, as the providers ask:

- Regional land use categories and development areas, South East Queensland
  Regional Plan 2023 (ShapingSEQ). © The State of Queensland 2025.
  <https://www.data.qld.gov.au/dataset/south-east-queensland-regional-plan-2017-shapingseq-series>
- Landsat fire scars Queensland series and Sentinel-2 Queensland Fire Scars
  Series. © The State of Queensland 2025.
  <https://www.data.qld.gov.au/dataset/landsat-fire-scars-queensland-series>
  and
  <https://www.data.qld.gov.au/dataset/sentinel-2-queensland-fire-scars-series>
- Collaborative Australian Protected Areas Database (CAPAD) 2024,
  Commonwealth of Australia 2025. Source: Australian Government Department
  of Climate Change, Energy, the Environment and Water.
  <https://www.dcceew.gov.au/environment/land/nrs/science/capad/2024>

Two things we could not confirm, so you know: the fire scar map service
does not state a licence itself (the licence above is from the two series
records that list the service), and the CAPAD pages say "CC BY" without a
version number.

## Data that are not here, and why

| Data | Where the scripts get it | Why it is not copied here |
|---|---|---|
| The individual records of night birds other than the Boobook | Atlas of Living Australia (step 4) | Only the counts for each cell and week are needed, and those are kept |
| AlphaEarth embeddings at 10 m | Source Cooperative (step 3) or Google Earth Engine (step 2) | Very large, and free to read at the source |

## The sound-recorder table

`recorder_weeks_1km.csv` has one row for every recorder and every week it
ran: 854 rows from 114 recorders.

| Column | Meaning |
|---|---|
| `site_key` | A neutral label for the recorder: `rec_001` to `rec_114` |
| `cell` | The 1 km cell of `study_area_1km.tif` the recorder sat in, numbered the way the R package terra numbers cells |
| `cell_lon`, `cell_lat` | The centre of that cell, in degrees |
| `iso_year`, `iso_week` | The week (weeks run Monday to Sunday) |
| `effort_hours` | Hours of recording that week |
| `boobook_detected` | 1 if a person listened and confirmed a Southern Boobook call that week, otherwise 0 |

Recorders are placed by their 1 km cell, not their exact position. That is
all the models need, and several recorders can share a cell. The table is
shared with the agreement of BirdLife Australia, which does not consider
the Southern Boobook a sensitive species.

## The Birdata survey table

`birdata_survey_weeks_1km.csv` has one row for every 1 km cell and week
with at least one survey in BirdLife Australia's Birdata that recorded a
night bird: 1,433 rows in 423 cells, from 1,646 surveys since 2019, in the
country around the recorders.

| Column | Meaning |
|---|---|
| `cell` | The 1 km cell of `study_area_1km.tif`, numbered the way the R package terra numbers cells |
| `cell_lon`, `cell_lat` | The centre of that cell, in degrees |
| `iso_year`, `iso_week` | The week (weeks run Monday to Sunday) |
| `n_surveys` | How many surveys that week recorded a night bird in the cell |
| `day_share` | The share of those surveys known to have started in daylight (7 am to 5 pm). A survey with no start time counts as not in daylight |
| `boobook_detected` | 1 if any of them recorded a Southern Boobook, otherwise 0 |

Surveys were kept if they recorded at least one of seven night birds (the
Southern Boobook is one of the seven), were located to 500 m or better,
and were not 5 km area searches. Because the Boobook counts, a survey that
recorded only a Boobook is in the table, and could never have been a zero:
the step 4 guide explains why that matters. Individual
surveys, observers and exact survey points are not included. The table is
shared with the agreement of BirdLife Australia. Please credit BirdLife
Australia and Birdata if you reuse it.

## The frozen tables in each step's `outputs` folder

So that every step can be opened and run without the steps before it, the
tables the models are fitted to are kept in the repository, as we used
them:

| Table | What it holds | Made from |
|---|---|---|
| `01_occurrence_records/outputs/boobook_ala_raw.csv`, `boobook_presence_points.csv` | Southern Boobook records, one row per record or place | Atlas of Living Australia, downloaded 29 November 2026 |
| `03_habitat_model/outputs/training_points.csv`, `training_table.csv`, `breeding_places.csv` | The same places with background points and satellite embeddings added | The table above, and AlphaEarth |
| `04_occupancy_model/outputs/night_survey_cell_weeks.csv`, `occupancy_sites.csv`, `visits_*.csv` | Counts for each 1 km cell and week, and the site and visit tables | Atlas records of night birds, the recorder table and the Birdata table |
| `07_bird_communities/outputs/records_per_cell.csv` | The number of records of 16 species in each 1 km cell | Counts from the Atlas |

**These tables are not covered by the Apache licence on the code.** The
Atlas of Living Australia shares each record under a licence chosen by
whoever supplied it. In the tables that have one row per record or place,
the columns `data_resource` and `licence` say who that was and which
licence applies, and `record_id` identifies the record in the Atlas. To
see a full record, including the name of the observer where there is one,
put its id on the end of `https://biocache.ala.org.au/occurrences/`.

The download returned 4,737 records. Three carried a licence that does
not allow changed versions to be shared (NoDerivatives, ND), so they are
left out and the tables hold 4,734. Of those, 3,521 are licensed for
non-commercial use only (NC) and 7 are free of conditions (CC0). All but
those 7 ask for credit. If you reuse the tables, keep those columns with them,
credit the Atlas of Living Australia and the suppliers, and follow each
row's licence.

The download used the Atlas's search service, which does not issue a DOI.
The exact request is in `01_occurrence_records/01_download_ala_records.R`.
For a citable download with a DOI, use the Atlas's own download page.

## The `private` folder

A folder called `data/private/` is listed in `.gitignore`, so anything in
it is never published. Nothing in this repository needs it. We use it for
the exact recorder positions, which we keep to ourselves.
