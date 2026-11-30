#!/usr/bin/env Rscript
# Step 3a. Make the table of points the habitat model will learn from.
#
# A habitat model learns by comparing two kinds of place:
#
#   presence points    where the species was recorded          (pa = 1)
#   background points  a random sample of the whole study area (pa = 0)
#
# Background points are NOT places where the owl is absent. Nobody checked
# them. They simply describe what the study area as a whole looks like, so
# the model can learn what is different about the places with records.
#
# WHAT THIS SCRIPT DOES
# 1. Reads the presence points from step 1 and keeps those inside the study
#    area.
# 2. Draws 3,000 random background points inside the study area, none of
#    them within 500 m of a presence point.
# 3. Saves both sets in one table.
#
# Packages needed:  install.packages("terra")
# Run it from this folder with:   Rscript 01_make_training_points.R
# Inputs:   ../01_occurrence_records/outputs/boobook_presence_points.csv
#           ../data/study_area_1km.tif
# Output:   outputs/training_points.csv   (columns lon, lat, pa)

library(terra)      # reads maps and converts between coordinate systems
# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "03_habitat_model"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

# ---- settings -----------------------------------------------------------------
n_background <- 3000     # how many background points
keep_away_m <- 500       # background points keep this far from presences
set.seed(42)             # fixes the "random" choice so you get the same answer
dir.create("outputs", showWarnings = FALSE)

# ---- study area ---------------------------------------------------------------
# The study area is stored as a grid of 1 km cells: 1 inside, 0 outside.
# Its coordinates are in metres (map projection UTM zone 56 south), which
# makes distances easy. Records use degrees, so we convert between the two.
study <- rast("../data/study_area_1km.tif")
inside <- which(values(study)[, 1] == 1)       # the cells inside the area
cat("Study area:", length(inside), "cells of 1 km x 1 km\n")

# ---- presences ----------------------------------------------------------------
presence <- read.csv("../01_occurrence_records/outputs/boobook_presence_points.csv")
as_points <- vect(presence, geom = c("lon", "lat"), crs = "EPSG:4326")  # degrees
p_xy <- crds(project(as_points, crs(study)))                            # metres
# which records fall in a cell of the study area?
value_there <- extract(study, p_xy)[, 1]
in_area <- !is.na(value_there) & value_there == 1
cat("Presence points:", nrow(presence), ", of which inside the study area:",
    sum(in_area), "\n")
presence <- presence[in_area, ]
p_xy <- p_xy[in_area, ]

# ---- background ---------------------------------------------------------------
# Pick random cells, then a random spot inside each cell, so the points are
# spread evenly over the area and do not sit on cell centres. We draw twice
# as many as we need because some will be thrown away in the next step.
picked <- sample(inside, n_background * 2)
centre <- xyFromCell(study, picked)
cell_size <- res(study)[1]                                # 1,000 m
b_x <- centre[, 1] + (runif(length(picked)) - 0.5) * cell_size
b_y <- centre[, 2] + (runif(length(picked)) - 0.5) * cell_size
# Drop any that are too close to a presence point. For each background
# point, work out the distance to every presence point and keep the smallest.
nearest_presence_m <- vapply(seq_along(b_x), function(i) {
  min(sqrt((p_xy[, 1] - b_x[i])^2 + (p_xy[, 2] - b_y[i])^2))
}, numeric(1))
far_enough <- which(nearest_presence_m > keep_away_m)[1:n_background]
background <- project(vect(cbind(b_x[far_enough], b_y[far_enough]), crs = crs(study)),
                      "EPSG:4326")                        # back to degrees
b_lonlat <- crds(background)
cat("Background points:", nrow(b_lonlat), "(at least", keep_away_m,
    "m from any presence)\n")

# ---- save ---------------------------------------------------------------------
training <- data.frame(
  lon = c(presence$lon, round(b_lonlat[, 1], 6)),
  lat = c(presence$lat, round(b_lonlat[, 2], 6)),
  pa = c(rep(1, nrow(presence)), rep(0, nrow(b_lonlat))),
  # where each presence point came from, so that the credit and the licence
  # travel with it (blank for background points)
  record_id = c(presence$record_id, rep("", nrow(b_lonlat))),
  data_resource = c(presence$data_resource, rep("", nrow(b_lonlat))),
  licence = c(presence$licence, rep("", nrow(b_lonlat))))
write.csv(training, "outputs/training_points.csv", row.names = FALSE)
cat("Saved", nrow(training), "points to outputs/training_points.csv\n")
cat("Next: the points need their satellite embeddings.\n",
    " If you have not changed the points, the 10 m embeddings are already\n",
    " included as outputs/training_table.csv: go on to 04_fit_habitat_models.R.\n",
    " If you have changed them, run 01b_optional_sample_embeddings_1km.R\n",
    " (1 km embeddings, no account needed), or see the step 2 guide for 10 m.\n")
