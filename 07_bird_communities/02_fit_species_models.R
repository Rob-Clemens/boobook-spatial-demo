#!/usr/bin/env Rscript
# Step 7b. One habitat model for each species, with a map of how sure it is.
#
# HOW THIS DIFFERS FROM STEP 3
# The Boobook is hard to find, so step 3 compared records with random
# "background" points. These 16 birds are common and easy to see. So here
# we can do something better:
#
#   Take only the 1 km cells that birdwatchers have surveyed well (at least
#   15 bird records of any species). In those cells, a species that was
#   recorded is PRESENT, and a species that was not recorded is taken as
#   ABSENT.
#
# The more records a cell has, the longer its species list, so survey effort
# is a variable in the model. Every map is then drawn at the same high
# effort, and reads as: "the chance this species is on the list of a
# well-surveyed 1 km cell".
#
# THE MODEL
# The same linear classifier as step 3 (logistic regression with an
# elastic-net penalty), on the AlphaEarth embeddings averaged to 1 km.
#
# HOW SURE ARE WE? THE BOOTSTRAP
# We refit each model 30 times, each time on a different random re-draw of
# the data, and see how much the map changes. Where the 30 maps agree we are
# sure; where they differ we are not. The re-draw picks whole 10 km blocks,
# because cells in the same block are not independent pieces of evidence.
#
# Packages needed:  install.packages(c("terra", "glmnet"))
# Run it from this folder with:   Rscript 02_fit_species_models.R   (about 20 minutes)
# Inputs:   outputs/records_per_cell.csv     (from step 7a)
#           ../data/alphaearth_1km.tif       (included)
# Outputs:  results/species_probability_1km.tif   (one layer per species)
#           results/species_uncertainty_1km.tif   (one layer per species)
#           results/species_models.csv
#           figures/species_maps.png

library(terra)
library(glmnet)
# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "07_bird_communities"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

# ---- settings -----------------------------------------------------------------
min_records <- 15        # a cell is "well surveyed" with this many bird records
n_refits <- 30           # bootstrap refits per species
block_degrees <- 0.1     # size of the spatial blocks (about 10 km)
n_folds <- 5
mix <- 0.5               # elastic-net mix ("alpha" in glmnet), see step 3d
set.seed(2026)
dir.create("results", showWarnings = FALSE)
dir.create("figures", showWarnings = FALSE)

species <- read.csv("species.csv")
records <- read.csv("outputs/records_per_cell.csv")

# ---- the embeddings for every 1 km cell -------------------------------------------
# 128 layers. They are stored as whole numbers (value x 10,000) to keep the
# file small, so we divide by 10,000.
embeddings <- rast("../data/alphaearth_1km.tif")
all_cells <- values(embeddings) / 10000                 # one row per cell
has_embeddings <- which(complete.cases(all_cells))      # cells on land, in the area
cat("Cells with embeddings:", length(has_embeddings), "\n")

# ---- the training table -------------------------------------------------------------
well_surveyed <- records[records$all_birds >= min_records &
                           records$cell %in% has_embeddings, ]
X <- cbind(all_cells[well_surveyed$cell, ],
           effort_log = log(well_surveyed$all_birds))
# the 10 km block each cell belongs to
centre <- crds(project(vect(xyFromCell(embeddings, well_surveyed$cell),
                            crs = crs(embeddings)), "EPSG:4326"))
block <- paste(floor(centre[, 1] / block_degrees), floor(centre[, 2] / block_degrees),
               sep = "_")
blocks <- unique(block)
rows_in_block <- split(seq_along(block), block)
# Maps are drawn at a high, fixed effort: the 90th percentile of the
# well-surveyed cells.
high_effort <- quantile(X[, "effort_log"], 0.9)
cat(sprintf("Well-surveyed cells: %d in %d blocks; maps drawn at an effort of %.0f records\n",
            nrow(X), length(blocks), exp(high_effort)))
# every cell we will predict for, with effort set to that value
to_map <- cbind(all_cells[has_embeddings, ], effort_log = high_effort)

# ---- helpers (the same ideas as step 3d) ---------------------------------------------
auc <- function(truth, score) {
  position <- rank(score)
  n_present <- sum(truth == 1)
  n_absent <- sum(truth == 0)
  (sum(position[truth == 1]) - n_present * (n_present + 1) / 2) / (n_present * n_absent)
}
# deal whole blocks into folds, like a pack of cards
fold_of_block <- setNames(rep_len(1:n_folds, length(blocks)), sample(blocks))
fold <- unname(fold_of_block[block])

# ---- one species ---------------------------------------------------------------------
fit_one_species <- function(present) {
  # 1. Choose how strong the penalty should be, and test the model, on
  #    blocks it has not seen. As in step 3 we score the model the way the
  #    map is drawn, with effort held constant.
  on_all_data <- glmnet(X, present, family = "binomial", alpha = mix)
  strengths <- on_all_data$lambda
  map_auc <- full_auc <- matrix(NA, n_folds, length(strengths))
  for (k in 1:n_folds) {
    held_out <- fold == k
    trained <- glmnet(X[!held_out, ], present[!held_out], family = "binomial",
                      alpha = mix, lambda = strengths)
    as_mapped <- X[held_out, ]
    as_mapped[, "effort_log"] <- high_effort
    map_auc[k, ] <- apply(predict(trained, as_mapped, s = strengths), 2,
                          function(score) auc(present[held_out], score))
    full_auc[k, ] <- apply(predict(trained, X[held_out, ], s = strengths), 2,
                           function(score) auc(present[held_out], score))
  }
  best <- which.max(colMeans(map_auc))
  strength <- strengths[best]

  # 2. The bootstrap: refit on re-drawn blocks and map each refit.
  maps <- sapply(1:n_refits, function(i) {
    drawn <- unlist(rows_in_block[sample(blocks, length(blocks), replace = TRUE)])
    refit <- glmnet(X[drawn, ], present[drawn], family = "binomial", alpha = mix)
    predict(refit, to_map, s = strength, type = "response")[, 1]
  })
  list(probability = rowMeans(maps),              # best estimate for each cell
       uncertainty = apply(maps, 1, sd),          # how much the refits disagree
       map_auc = mean(map_auc[, best]), full_auc = mean(full_auc[, best]),
       effort_auc = mean(vapply(1:n_folds, function(k)
         auc(present[fold == k], X[fold == k, "effort_log"]), numeric(1))))
}

# ---- all species -----------------------------------------------------------------------
blank <- rast(embeddings[[1]])                    # an empty map on our grid
probability_maps <- uncertainty_maps <- list()
summary_table <- data.frame()
for (i in seq_len(nrow(species))) {
  key <- species$key[i]
  present <- as.integer(well_surveyed[[key]] >= 1)
  fitted <- fit_one_species(present)
  for (what in c("probability", "uncertainty")) {
    layer <- blank
    layer[has_embeddings] <- fitted[[what]]
    names(layer) <- key
    if (what == "probability") probability_maps[[key]] <- layer else
      uncertainty_maps[[key]] <- layer
  }
  summary_table <- rbind(summary_table, data.frame(
    key = key, common_name = species$common_name[i], community = species$community[i],
    cells_present = sum(present), share_of_surveyed_cells = round(mean(present), 3),
    map_auc = round(fitted$map_auc, 3), with_effort_auc = round(fitted$full_auc, 3),
    effort_alone_auc = round(fitted$effort_auc, 3),
    mean_probability = round(mean(fitted$probability), 3),
    median_uncertainty = round(median(fitted$uncertainty), 3)))
  cat(sprintf("  %-26s in %4d cells | map AUC %.2f | with effort %.2f | effort alone %.2f\n",
              species$common_name[i], sum(present), fitted$map_auc, fitted$full_auc,
              fitted$effort_auc))
}
write.csv(summary_table, "results/species_models.csv", row.names = FALSE)
writeRaster(rast(probability_maps), "results/species_probability_1km.tif",
            overwrite = TRUE, gdal = "COMPRESS=DEFLATE")
writeRaster(rast(uncertainty_maps), "results/species_uncertainty_1km.tif",
            overwrite = TRUE, gdal = "COMPRESS=DEFLATE")

# ---- picture -------------------------------------------------------------------------------
# One small map per species. Lighter = more likely to be on the list.
png("figures/species_maps.png", width = 1800, height = 2250, res = 150)
par(mfrow = c(4, 4), mar = c(0.3, 0.3, 2.2, 0.3), oma = c(0, 0, 1, 0))
for (i in seq_len(nrow(species))) {
  plot(probability_maps[[species$key[i]]], col = hcl.colors(50, "viridis"),
       range = c(0, 1), axes = FALSE, legend = FALSE, mar = NA,
       main = sprintf("%s\nmap AUC %.2f", species$common_name[i], summary_table$map_auc[i]),
       cex.main = 0.95)
}
dev.off()
cat("Saved the maps in results/ and a picture in figures/species_maps.png\n")
