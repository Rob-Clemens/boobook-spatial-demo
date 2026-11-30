#!/usr/bin/env Rscript
# Step 3a, optional. Look up the embeddings at the training points from the
# 1 km grid in this repository: no Earth Engine and no accounts.
#
# TWO WAYS TO GET EMBEDDINGS AT YOUR POINTS
#
#   10 m (what we used)   Each point gets the embedding of the 10 m pixel
#       it falls in. That needs Google Earth Engine and takes 25 minutes:
#       ../02_alphaearth/python/03_sample_embeddings_at_points.py
#       Use it when fine detail matters. The Powerful Owl nest model in the
#       talk was trained this way, on stands of nest trees.
#       The table it made for us is included: outputs/training_table.csv,
#       so you do not need to run it to follow this step.
#
#   1 km (this script)    Each point gets the embedding of the 1 km cell it
#       falls in, from data/alphaearth_1km.tif. It takes two seconds.
#       It is coarser: two points 300 m apart get the same numbers.
#
# Use this script when you change the points (another species, another
# cleaning rule) and want a model straight away. It does not touch the
# 10 m table. It writes outputs/training_table_1km.csv, and you fit the
# models to that with
#     Rscript 04_fit_habitat_models.R outputs/training_table_1km.csv
# (which replaces the files in results/ with the 1 km versions).
#
# Packages needed:  install.packages("terra")
# Run it with:      Rscript 01b_optional_sample_embeddings_1km.R
# Inputs:   outputs/training_points.csv      (from step 3a; included)
#           ../data/alphaearth_1km.tif       (included)
# Output:   outputs/training_table_1km.csv

library(terra)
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

training <- read.csv("outputs/training_points.csv")

# The 1 km embeddings: 128 layers, latest_A00 ... latest_A63 for 2024 and
# mean_A00 ... mean_A63 for the mean of 2017 to 2024. They are stored as
# whole numbers (value x 10,000) to keep the file small.
embeddings <- rast("../data/alphaearth_1km.tif")

# Put the points in the map's coordinates, then read the 128 numbers of the
# cell under each point.
on_grid <- project(vect(training, geom = c("lon", "lat"), crs = "EPSG:4326"), crs(embeddings))
here <- extract(embeddings, on_grid)[, -1] / 10000     # drop the row number; undo the x 10,000

has_embeddings <- complete.cases(here)                 # FALSE for points off the grid
with_embeddings <- cbind(training, here)[has_embeddings, ]
write.csv(with_embeddings, "outputs/training_table_1km.csv", row.names = FALSE)
cat(sum(has_embeddings), "of", nrow(training), "points had embeddings.\n")
cat("Saved outputs/training_table_1km.csv\n")
cat("Next:  Rscript 04_fit_habitat_models.R outputs/training_table_1km.csv\n")
