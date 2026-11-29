#!/usr/bin/env Rscript
# Step 4b. Gather everything the occupancy model needs into two tables.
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
# We have two kinds of visit:
#
#   recorders      sound recorders left out for weeks. One "visit" = one week.
#                  Detected = a person listened and confirmed a Boobook call.
#   night surveys  public records turned into visits in step 4a.
#
# This script puts both on the same 1 km grid and looks up the map layers
# (covariates) for every site.
#
# Packages needed:  install.packages("terra")
# Run it from this folder with:   Rscript make_occupancy_inputs.R
# Outputs:  outputs/recorder_cell_weeks.csv
#           outputs/occupancy_sites.csv

library(terra)

study <- rast("../data/study_area_1km.tif")
# The recorder table is not public yet: see data/README.md.
recorder_file <- "../data/private/recorder_weeks_exact.csv"
if (!file.exists(recorder_file)) {
  stop("Missing ", recorder_file, "\nThe recorder data are not public yet. ",
       "See data/README.md. You can still read the results in this step's README.")
}

# ---- recorders ----------------------------------------------------------------
rec <- read.csv(recorder_file)
rec_xy <- crds(project(vect(rec, geom = c("lon", "lat"), crs = "EPSG:4326"), crs(study)))
rec$cell <- cellFromXY(study, rec_xy)          # the 1 km cell holding each recorder
# Give each recorder a neutral label and keep only its 1 km cell, so the
# table we pass on does not carry exact positions.
site_names <- sort(unique(rec$site_id))
rec$site_key <- sprintf("rec_%03d", match(rec$site_id, site_names))
rec_weeks <- rec[, c("site_key", "cell", "iso_year", "iso_week", "effort_hours",
                     "boobook_detected")]
write.csv(rec_weeks, "outputs/recorder_cell_weeks.csv", row.names = FALSE)
cat("Recorders:", length(site_names), "sites,", nrow(rec), "site-weeks, Boobook confirmed in",
    sum(rec$boobook_detected), "of them at",
    length(unique(rec$site_key[rec$boobook_detected == 1])), "sites\n")

# ---- sites ----------------------------------------------------------------------
night <- read.csv("outputs/night_survey_cell_weeks.csv")
rec_sites <- unique(rec[, c("site_key", "cell")])
rec_sites$source <- "recorder"
night_cells <- unique(night$cell)
night_sites <- data.frame(site_key = paste0("cell_", night_cells), cell = night_cells,
                          source = "night_survey")
sites <- rbind(rec_sites, night_sites)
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

before <- table(sites$source)
sites <- sites[complete.cases(sites), ]
after <- table(sites$source)
for (source in names(before)) {
  cat(source, ":", after[[source]], "of", before[[source]], "sites have all map layers\n")
}
write.csv(sites, "outputs/occupancy_sites.csv", row.names = FALSE)
cat("Saved", nrow(sites), "sites to outputs/occupancy_sites.csv\n")
cat("Next:  Rscript fit_occupancy.R B\n")
