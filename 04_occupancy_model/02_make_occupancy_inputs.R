#!/usr/bin/env Rscript
# Step 4b. Gather everything the occupancy model needs.
#
# An occupancy model asks two questions at once:
#
#   Is the species present at this site?            (occupancy)
#   If it is, how likely were we to detect it?      (detection)
#
# It separates the two by using REPEAT VISITS. If a site is visited ten
# times and the owl is found on three, the owl was there on the other seven
# visits too, and was simply missed. From many sites like that, the model
# learns how often owls are missed, and corrects the map for it.
#
# We have three kinds of visit. Each is a different way of looking, so each
# gets its own detection model in step 4c.
#
#   1. recorders        sound recorders left out for weeks. One visit = one
#                       week. Detected = a person listened and confirmed a
#                       Boobook call.
#   2. Birdata surveys  bird surveys from BirdLife Australia's Birdata.
#                       One visit = one 1 km cell in one week with at least
#                       one survey that recorded a night bird.
#   3. public records   other records of night birds from the Atlas of
#                       Living Australia, turned into visits in step 4a.
#
# This script puts all three on the same 1 km grid, makes sure no sighting
# is counted twice, and looks up the map layers (covariates) for every site.
#
# Packages needed:  install.packages("terra")
# Run it with:      Rscript 02_make_occupancy_inputs.R
# Inputs:   ../data/recorder_weeks_1km.csv           (included)
#           ../data/birdata_survey_weeks_1km.csv     (included)
#           outputs/night_survey_cell_weeks.csv      (from step 4a; included)
# Outputs:  outputs/occupancy_sites.csv          one row per site
#           outputs/visits_recorders.csv         one row per visit, source 1
#           outputs/visits_birdata_surveys.csv   one row per visit, source 2
#           outputs/visits_public_records.csv    one row per visit, source 3

library(terra)
# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "04_occupancy_model"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

study <- rast("../data/study_area_1km.tif")
dir.create("outputs", showWarnings = FALSE)

# ---- 1. recorders -------------------------------------------------------------
# One row for every recorder and every week it ran. Each recorder has a
# neutral label (rec_001, rec_002, ...) and is placed by the 1 km cell it
# sat in, not by its exact position. Several recorders can share a cell.
recorders <- read.csv("../data/recorder_weeks_1km.csv")
cat("Recorders:", length(unique(recorders$site_key)), "sites,", nrow(recorders),
    "site-weeks, Boobook confirmed in", sum(recorders$boobook_detected), "of them at",
    length(unique(recorders$site_key[recorders$boobook_detected == 1])), "sites\n")

# ---- 2. Birdata surveys -------------------------------------------------------
# One row for every 1 km cell and week with at least one Birdata survey
# that recorded a night bird.
#   n_surveys   how many such surveys that week
#   day_share   the share of them that started in daylight (0 = all at night)
#   boobook_detected   1 if any of them recorded a Boobook, otherwise 0
birdata <- read.csv("../data/birdata_survey_weeks_1km.csv")
birdata$site_key <- paste0("cell_", birdata$cell)
cat("Birdata surveys:", nrow(birdata), "cell-weeks in", length(unique(birdata$cell)),
    "cells, Boobook in", sum(birdata$boobook_detected), "\n")

# ---- 3. other public records --------------------------------------------------
public <- read.csv("outputs/night_survey_cell_weeks.csv")
public$site_key <- paste0("cell_", public$cell)
# NO DOUBLE COUNTING. Many Birdata sightings also reach the Atlas of Living
# Australia. Where a cell and week is already in the Birdata table, we drop
# it from the public records, so the same night out is never used twice.
week_key <- function(visits) paste(visits$cell, visits$iso_year, visits$iso_week)
already_in_birdata <- week_key(public) %in% week_key(birdata)
public <- public[!already_in_birdata, ]
cat("Public records:", nrow(public), "cell-weeks in", length(unique(public$cell)),
    "cells, Boobook in", sum(public$boobook_detected), "(after dropping",
    sum(already_in_birdata), "cell-weeks that Birdata already covers)\n")

# ---- the sites -----------------------------------------------------------------
# A "site" is one recorder, or one 1 km cell with surveys or records. A cell
# that has both Birdata surveys and public records is ONE site: both kinds
# of visit tell us about the same owls.
recorder_sites <- unique(recorders[, c("site_key", "cell")])
recorder_sites$kind <- "recorder"
cells <- sort(unique(c(birdata$cell, public$cell)))
cell_sites <- data.frame(site_key = paste0("cell_", cells), cell = cells, kind = "cell")
sites <- rbind(recorder_sites, cell_sites)
# the centre of each site's cell, in degrees
centre <- project(vect(xyFromCell(study, sites$cell), crs = crs(study)), "EPSG:4326")
sites$lon <- round(crds(centre)[, 1], 5)
sites$lat <- round(crds(centre)[, 2], 5)

# ---- covariates -------------------------------------------------------------------
# Read each map layer at each site's cell.
layers <- rast("../data/covariates_1km.tif")
sites <- cbind(sites, layers[sites$cell])
# The habitat map from step 3 becomes one more covariate. We use its logit,
# log(p / (1 - p)), which stretches out values near 0 and 1.
habitat <- rast("../03_habitat_model/results/boobook_suitability_1km_all_records.tif")
p <- habitat[sites$cell][, 1]
p <- pmin(pmax(p, 1e-5), 1 - 1e-5)             # keep away from exactly 0 and 1
sites$ae_suitability_logit <- log(p / (1 - p))

before <- table(sites$kind)
sites <- sites[complete.cases(sites), ]
after <- table(sites$kind)
for (kind in names(before)) {
  cat(kind, "sites:", after[[kind]], "of", before[[kind]], "have all map layers\n")
}
write.csv(sites, "outputs/occupancy_sites.csv", row.names = FALSE)

# ---- the visits, one table per source --------------------------------------------
keep <- function(visits, columns) visits[visits$site_key %in% sites$site_key, columns]
write.csv(keep(recorders, c("site_key", "iso_year", "iso_week", "effort_hours",
                            "boobook_detected")),
          "outputs/visits_recorders.csv", row.names = FALSE)
write.csv(keep(birdata, c("site_key", "iso_year", "iso_week", "n_surveys", "day_share",
                          "boobook_detected")),
          "outputs/visits_birdata_surveys.csv", row.names = FALSE)
write.csv(keep(public, c("site_key", "iso_year", "iso_week", "n_records",
                         "boobook_detected")),
          "outputs/visits_public_records.csv", row.names = FALSE)
cat("Saved", nrow(sites), "sites and three tables of visits in outputs/\n")
cat("Next:  Rscript 03_fit_occupancy.R B\n")
