#!/usr/bin/env Rscript
# Step 3f. How sure is the habitat map? Four maps of uncertainty.
#
# WHY THIS STEP MATTERS
# A habitat map is a prediction, and every prediction comes with doubt. Most
# published maps show only the prediction. A map of the doubt tells the
# reader where to trust the map, and tells you where to go and look next.
#
# THE QUESTION WE ASK, FOUR TIMES
# "If we had done one thing differently, how far would each cell move?"
#
#   1. RE-DRAW THE RECORDS (all 2,044 records).
#      Our records are one sample of what could have been recorded. We
#      imitate drawing another sample: pick 10 km blocks at random, with
#      replacement, refit the model, map it, and repeat 30 times. This is
#      called a bootstrap.
#   2. RE-DRAW THE RECORDS (the 70 breeding-season places). The same thing,
#      for the model built from far fewer points.
#   3. CHANGE THE METHOD. Keep the records, swap the linear classifier for
#      MaxEnt. Step 3d found the two make equally good maps. Do they make
#      the SAME map?
#   4. CHANGE THE RECORDS. Keep the method, swap all records for the
#      breeding-season places.
#
# WHAT WE MEASURE
# Step 3e draws the habitat map as RANK (0 = least suitable cell, 1 = most
# suitable). So we measure how far each cell's rank moves: the "spread of
# rank" (the standard deviation of its rank across the maps compared).
# 0 means the cell is in the same place in every map. About 0.29 is what
# you would get from the 30 bootstrap maps if the cell were ranked at
# random each time. Where only two maps are compared (questions 3 and 4),
# random ranking would give about 0.21 for a typical cell.
#
# Why rank and not the suitability score itself? A heavily penalised model
# gives nearly the same score everywhere. Its scores hardly move, so it can
# look very sure when in truth it is saying very little. Rank is not fooled
# by that. (For the two bootstraps the spread of the score is saved as well.)
#
# No Earth Engine is needed here: every map is drawn with the 1 km
# embeddings in data/alphaearth_1km.tif.
#
# Packages needed:  install.packages(c("terra", "glmnet", "maxnet", "jsonlite"))
# Run it from this folder with:   Rscript 06_map_uncertainty.R   (about 3 minutes)
# Inputs:   outputs/training_table.csv, outputs/breeding_places.csv
#           results/linear_model_<set>.json      (from step 3d)
#           ../data/alphaearth_1km.tif, ../data/effort_bird_records_1km.tif
# Outputs:  results/boobook_uncertainty_1km_<set>.tif     (the two bootstraps)
#           results/boobook_disagreement_1km.tif           (method, records)
#           results/uncertainty_summary.csv
#           figures/habitat_uncertainty.png

library(terra)
library(glmnet)
library(maxnet)
library(jsonlite)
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
effort_here <- values(effort)[in_area, 1]
blank <- rast(embeddings[[1]])                 # an empty map on our grid
on_the_map <- function(numbers, name) {        # put one number per cell on the grid
  layer <- blank
  layer[in_area] <- numbers
  names(layer) <- name
  layer
}
rank_of <- function(scores) rank(scores) / length(scores)     # 0 = lowest, 1 = highest

# ===== questions 1 and 2: re-draw the records ========================================
panels <- list()            # the four maps for the picture
summary_table <- data.frame()
describe <- function(question, spread) {
  data.frame(question = question,
             median_spread_of_rank = round(median(spread), 3),
             one_cell_in_ten_above = round(unname(quantile(spread, 0.9)), 3),
             where_no_bird_records_nearby = round(median(spread[effort_here == 0]), 3),
             where_15_or_more_records = round(median(spread[effort_here >= 15]), 3))
}
rank_of_full_model <- list()        # the published map of each model, as rank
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
  # 1 km map that step 05 saved.
  in_r <- plogis(model$constant + as.numeric(cells %*% model$weights))
  saved_map <- values(rast(file.path(
    "results", paste0("boobook_suitability_1km_", key, ".tif"))))[in_area, 1]
  cat(sprintf("\n%s\n  check against the map saved by step 05: correlation %.3f\n", set_name,
              cor(in_r, saved_map, use = "complete.obs")))
  rank_of_full_model[[set_name]] <- rank_of(in_r)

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

  writeRaster(c(on_the_map(spread_of_rank, "spread_of_rank"),
                on_the_map(spread_of_score, "spread_of_suitability")),
              file.path("results", paste0("boobook_uncertainty_1km_", key, ".tif")),
              overwrite = TRUE, gdal = "COMPRESS=DEFLATE")
  question <- sprintf("Re-draw the records (%s, %d points)", tolower(set_name), sum(y == 1))
  panels[[question]] <- on_the_map(spread_of_rank, "spread_of_rank")
  summary_table <- rbind(summary_table, describe(question, spread_of_rank))
}

# ===== question 3: change the method ===================================================
# MaxEnt with the "smoother" setting from step 3d, fitted to all records
# and mapped the same way, with effort held at its average.
data <- record_sets[["All records"]]
variables <- grep("^(latest_|mean_|effort_)", names(data), value = TRUE)
shapes <- maxnet.formula(data$pa, data[, variables], classes = "lq")
maxent <- maxnet(data$pa, data[, variables], f = shapes, regmult = 3)
cells <- as.data.frame(cbind(all_cells[in_area, ], effort_log = mean(data$effort_log)))
rank_maxent <- rank_of(predict(maxent, cells[, variables], type = "cloglog")[, 1])
cat(sprintf("\nLinear classifier against MaxEnt, all records: the two maps correlate %.3f (by rank)\n",
            cor(rank_of_full_model[["All records"]], rank_maxent)))
# The spread of two numbers is their difference divided by the square root
# of 2, so this is on the same footing as the bootstrap spread above.
method_spread <- abs(rank_of_full_model[["All records"]] - rank_maxent) / sqrt(2)
panels[["Change the method (linear classifier or MaxEnt)"]] <- on_the_map(method_spread, "x")
summary_table <- rbind(summary_table, describe("Change the method (linear classifier or MaxEnt)",
                                               method_spread))

# ===== question 4: change the records ==================================================
records_spread <- abs(rank_of_full_model[["All records"]] -
                        rank_of_full_model[["Breeding-season places"]]) / sqrt(2)
panels[["Change the records (all, or breeding-season places)"]] <- on_the_map(records_spread, "x")
summary_table <- rbind(summary_table, describe("Change the records (all, or breeding-season places)",
                                               records_spread))
writeRaster(c(on_the_map(method_spread, "method_spread_of_rank"),
              on_the_map(records_spread, "records_spread_of_rank")),
            "results/boobook_disagreement_1km.tif", overwrite = TRUE, gdal = "COMPRESS=DEFLATE")

write.csv(summary_table, "results/uncertainty_summary.csv", row.names = FALSE)
cat("\nHow far a cell's rank moves (0 = not at all; ranked at random would give\n",
    "about 0.29 across 30 bootstrap maps, about 0.21 between two maps):\n", sep = "")
print(summary_table, row.names = FALSE)

# ---- picture --------------------------------------------------------------------------
# Dark = the cell keeps its place (sure). Bright = its rank moves a lot
# (unsure). All four panels use the same scale.
study_box <- ext(trim(panels[[1]]))            # the box that just holds the study area
png("figures/habitat_uncertainty.png", width = 2000, height = 2300, res = 150)
par(mfrow = c(2, 2), mar = c(0.5, 0.5, 4, 8))  # wide right margin for the scale
for (i in seq_along(panels)) {
  plot(panels[[i]], col = hcl.colors(50, "inferno"), range = c(0, 0.29),
       ext = study_box, axes = FALSE, mar = NA,
       main = sprintf("%d. %s\ntypical spread of rank %.2f", i, names(panels)[i],
                      summary_table$median_spread_of_rank[i]),
       cex.main = 0.95,
       plg = list(at = c(0, 0.1, 0.2, 0.29),
                  labels = c("0  sure", "0.1", "0.2", "0.29  no idea")))
}
dev.off()
cat("\nSaved the uncertainty maps in results/ and a picture in figures/habitat_uncertainty.png\n")
