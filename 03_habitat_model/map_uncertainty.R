#!/usr/bin/env Rscript
# Step 3f. How sure is the habitat map? A map of uncertainty.
#
# WHY THIS STEP MATTERS
# A habitat map is a prediction, and every prediction comes with doubt. Most
# published maps show only the prediction. A map of the doubt tells the
# reader where to trust the map, and tells you where to go and look next.
#
# THE IDEA: REFIT AND COMPARE (THE BOOTSTRAP)
# Our records are one sample of what could have been recorded. If a few
# birdwatchers had gone somewhere else, the records would differ a little,
# and so would the map. We imitate that:
#
#   1. Re-draw the data: pick 10 km blocks at random, with replacement, so
#      some blocks are left out and some count twice.
#   2. Refit the model on the re-drawn data and map it.
#   3. Repeat 30 times.
#   4. For every 1 km cell, see how much its result moves between the 30
#      maps. Where it barely moves we are sure. Where it jumps about we
#      are not.
#
# WHAT WE MEASURE
# Step 3e draws the habitat map as RANK (0 = least suitable cell, 1 = most
# suitable). So we measure how much each cell's rank moves between refits:
# the "spread of rank". 0 means the cell is in the same place in every map.
# About 0.29 is what you would get if the model knew nothing at all about
# the cell and ranked it at random each time.
#
# Why rank and not the suitability score itself? A heavily penalised model
# gives nearly the same score everywhere. Its scores hardly move between
# refits, so it looks very sure, when in truth it is saying very little.
# Rank is not fooled by that. (The spread of the score is saved as well.)
#
# No Earth Engine is needed here: the refits are mapped with the 1 km
# embeddings in data/alphaearth_1km.tif.
#
# Packages needed:  install.packages(c("terra", "glmnet", "jsonlite"))
# Run it from this folder with:   Rscript map_uncertainty.R   (about 2 minutes)
# Inputs:   outputs/training_table.csv, outputs/breeding_places.csv
#           results/linear_model_<set>.json      (from step 3d)
#           ../data/alphaearth_1km.tif, ../data/effort_bird_records_1km.tif
# Outputs:  results/boobook_uncertainty_1km_<set>.tif
#           figures/habitat_uncertainty.png

library(terra)
library(glmnet)
library(jsonlite)

# ---- settings -----------------------------------------------------------------
n_refits <- 30           # how many times to re-draw and refit
block_degrees <- 0.1     # size of the blocks that are re-drawn (about 10 km)
set.seed(42)

# ---- the training table, prepared exactly as in step 3d --------------------------
points <- read.csv("outputs/training_table.csv")
effort <- rast("../data/effort_bird_records_1km.tif")
on_grid <- project(vect(points, geom = c("lon", "lat"), crs = "EPSG:4326"), crs(effort))
records_nearby <- extract(effort, on_grid)[, 2]
records_nearby[is.na(records_nearby)] <- 0
points$effort_log <- log1p(records_nearby)
points$block <- paste(floor(points$lon / block_degrees),
                      floor(points$lat / block_degrees), sep = "_")
places <- read.csv("outputs/breeding_places.csv")
as_key <- function(lon, lat) sprintf("%.6f_%.6f", lon, lat)
points$breeding_place <- as_key(points$lon, points$lat) %in% as_key(places$lon, places$lat)
record_sets <- list(
  "All records" = points,
  "Breeding-season places" = points[points$pa == 0 | points$breeding_place, ])

# ---- the 1 km cells we will map ---------------------------------------------------
# The embeddings are stored as whole numbers (value x 10,000), see step 2.
embeddings <- rast("../data/alphaearth_1km.tif")
all_cells <- values(embeddings) / 10000
in_area <- which(complete.cases(all_cells))
blank <- rast(embeddings[[1]])                 # an empty map on our grid
rank_of <- function(scores) rank(scores) / length(scores)     # 0 = lowest, 1 = highest

spread_maps <- list()
for (set_name in names(record_sets)) {
  key <- gsub("[ -]", "_", tolower(set_name))
  model <- fromJSON(file.path("results", paste0("linear_model_", key, ".json")))
  data <- record_sets[[set_name]]
  X <- as.matrix(data[, model$variables])
  y <- data$pa
  weight <- ifelse(y == 1, length(y) / (2 * sum(y == 1)), length(y) / (2 * sum(y == 0)))
  rows_in_block <- split(seq_len(nrow(data)), data$block)

  # every cell, with survey effort held at its average (as the map is drawn)
  cells <- cbind(all_cells[in_area, ], effort_log = model$effort_log_training_mean)
  cells <- cells[, model$variables]

  # A check: the model from step 3d, applied here in R, should give the same
  # 1 km map that Earth Engine drew in step 3e.
  in_r <- plogis(model$constant + as.numeric(cells %*% model$weights))
  from_earth_engine <- values(rast(file.path(
    "results", paste0("boobook_suitability_1km_", key, ".tif"))))[in_area, 1]
  cat(sprintf("\n%s\n  check against the Earth Engine map: correlation %.3f\n", set_name,
              cor(in_r, from_earth_engine, use = "complete.obs")))

  # The bootstrap: re-draw whole blocks, refit, map. One column per refit.
  refits <- sapply(1:n_refits, function(i) {
    drawn <- unlist(rows_in_block[sample(names(rows_in_block), replace = TRUE)])
    refit <- glmnet(X[drawn, ], y[drawn], family = "binomial", alpha = model$penalty_mix,
                    weights = weight[drawn])
    predict(refit, cells, s = model$penalty_strength, type = "response")[, 1]
  })
  ranks <- apply(refits, 2, rank_of)           # each refit's map, as rank
  spread_of_rank <- apply(ranks, 1, sd)        # how far each cell's rank moves
  spread_of_score <- apply(refits, 1, sd)      # how far its suitability score moves

  layers <- c(blank, blank)
  names(layers) <- c("spread_of_rank", "spread_of_suitability")
  layers[[1]][in_area] <- spread_of_rank
  layers[[2]][in_area] <- spread_of_score
  writeRaster(layers, file.path("results", paste0("boobook_uncertainty_1km_", key, ".tif")),
              overwrite = TRUE, gdal = "COMPRESS=DEFLATE")
  spread_maps[[set_name]] <- layers[[1]]

  # A few numbers to go with the map.
  effort_here <- values(effort)[in_area, 1]
  cat(sprintf("  presence points %d | spread of rank: median %.3f, 1 cell in 10 above %.3f\n",
              sum(y == 1), median(spread_of_rank), quantile(spread_of_rank, 0.9)))
  cat(sprintf("  median spread where nobody has recorded birds nearby: %.3f; where there are 15 or more records: %.3f\n",
              median(spread_of_rank[effort_here == 0]),
              median(spread_of_rank[effort_here >= 15])))
  cat(sprintf("  spread of the suitability score itself: median %.3f\n", median(spread_of_score)))
}

# ---- picture --------------------------------------------------------------------------
# Dark = the cell keeps its place in every refit (sure). Bright = its rank
# moves a lot (unsure). Both panels use the same scale.
study_box <- ext(trim(spread_maps[[1]]))       # the box that just holds the study area
png("figures/habitat_uncertainty.png", width = 1900, height = 1150, res = 150)
par(mfrow = c(1, 2), mar = c(0.5, 0.5, 3.5, 8))     # wide right margin for the scale
for (set_name in names(spread_maps)) {
  plot(spread_maps[[set_name]], col = hcl.colors(50, "inferno"), range = c(0, 0.29),
       ext = study_box, axes = FALSE, mar = NA,
       main = sprintf("%s\nmedian spread of rank %.2f", set_name,
                      median(values(spread_maps[[set_name]]), na.rm = TRUE)),
       cex.main = 0.95,
       plg = list(at = c(0, 0.1, 0.2, 0.29),
                  labels = c("0  sure", "0.1", "0.2", "0.29  no idea")))
}
dev.off()
cat("\nSaved the uncertainty maps in results/ and a picture in figures/habitat_uncertainty.png\n")
