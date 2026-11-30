#!/usr/bin/env Rscript
# Step 3e. Turn the fitted models into maps.
#
# A LINEAR MODEL IS EASY TO MAP
# Our model is just a weighted sum:
#
#     score = constant + w1 x A00 + w2 x A01 + ... (128 embedding numbers)
#     suitability = 1 / (1 + exp(-score))
#
# So wherever we have the 128 embedding numbers, we can work out the
# suitability. Survey effort is held at its average value everywhere, so
# its part of the sum is the same for every cell. The map therefore shows
# habitat, not where people go birdwatching.
#
# WHAT THIS SCRIPT MAKES, for both models from step 3d
#   1. A 1 km map of the whole study area, from the 1 km embeddings in
#      data/alphaearth_1km.tif. No internet is needed.
#   2. A 10 m close-up of Mount Coot-tha Forest in Brisbane. For this the
#      script reads a small window of the original 10 m embeddings straight
#      from the open copy of the dataset on Source Cooperative. No account
#      is needed, only an internet connection.
#
# The Powerful Owl nest map in the talk is a 10 m map. The close-up shows
# the same idea here: the 1 km map is for speed, and the method works at
# the full 10 m detail whenever you want it.
#
# Packages needed:  install.packages(c("terra", "jsonlite"))
# Run it with:      Rscript 05_map_habitat.R
#   (a minute or more: the first time, the close-up downloads a few hundred
#   megabytes; after that it uses the copy it kept)
# Inputs:   results/linear_model_<set>.json    (from step 3d; included)
#           ../data/alphaearth_1km.tif         (included)
# Outputs:  results/boobook_suitability_1km_<set>.tif
#           outputs/boobook_suitability_10m_<set>.tif
#           figures/habitat_maps.png

library(terra)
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
sets <- c(all_records = "All records", breeding_season_places = "Breeding-season places")
close_up_box <- ext(152.930, 152.975, -27.495, -27.465)   # Mount Coot-tha Forest
first_year <- 2017        # the mean embedding is taken over these years,
last_year <- 2024         # and the "latest" embedding is the last of them
band_names <- sprintf("A%02d", 0:63)                      # A00, A01, ... A63
dir.create("outputs", showWarnings = FALSE)
dir.create("figures", showWarnings = FALSE)

# The model as one function. "latest" and "mean_all" are tables with one row
# per cell and 64 columns (A00 to A63).
suitability <- function(model, latest, mean_all) {
  weight <- setNames(model$weights, model$variables)
  score <- model$constant +
    # effort held at its average: one fixed number for every cell
    weight[["effort_log"]] * model$effort_log_training_mean +
    latest %*% weight[paste0("latest_", band_names)] +
    mean_all %*% weight[paste0("mean_", band_names)]
  as.numeric(plogis(score))            # plogis squeezes the score into 0 to 1
}

# ---- 1. the whole study area at 1 km --------------------------------------------
# The file holds 128 layers: latest_A00 ... latest_A63, mean_A00 ... mean_A63,
# stored as whole numbers (value x 10,000) to keep it small.
embeddings_1km <- rast("../data/alphaearth_1km.tif")
cells_1km <- values(embeddings_1km) / 10000
blank_1km <- rast(embeddings_1km[[1]])

# ---- 2. the close-up at 10 m ------------------------------------------------------
# The original 10 m embeddings are published as thousands of files, one per
# year and area. An index says which file covers which area. We ask the
# index for the files that cover our small box, then read only that box
# from each file. terra can read part of a file over the internet when the
# address starts with /vsicurl/.
# Two settings that stop the reading software asking the server for things
# it does not need (without them the index alone can take ten minutes):
Sys.setenv(GDAL_DISABLE_READDIR_ON_OPEN = "EMPTY_DIR",          # do not list the folder
           CPL_VSIL_CURL_ALLOWED_EXTENSIONS = ".gpkg,.tiff")    # only these kinds of file
source_cooperative <- "https://data.source.coop/tge-labs/aef/v1/annual/"
read_close_up <- function() {
  index <- as.data.frame(vect(paste0("/vsicurl/", source_cooperative, "aef_index.gpkg"),
                              extent = close_up_box))
  window <- ext(project(vect(close_up_box, crs = "EPSG:4326"), "EPSG:32756"))
  total <- count <- latest <- template <- NULL
  for (year in first_year:last_year) {
    address <- sub("^s3://us-west-2.opendata.source.coop/", "https://data.source.coop/",
                   index$path[index$year == year][1])
    one_year <- crop(suppressWarnings(rast(paste0("/vsicurl/", address))), window)
    stored <- values(one_year)
    # The files store each number as one signed byte, -127 to 127. Some
    # versions of the reading software hand those back as 0 to 255, so we
    # put them right. -128 means "no data".
    stored[which(stored > 127)] <- stored[which(stored > 127)] - 256
    stored[which(stored == -128)] <- NA
    # Back to the original numbers: divide by 127.5, square, keep the sign.
    embedding <- (stored / 127.5)^2 * sign(stored)
    if (is.null(total)) {
      total <- count <- matrix(0, nrow(embedding), ncol(embedding))
      template <- one_year[[1]] * 0               # the 10 m grid, to hold the map later
    }
    has_data <- !is.na(embedding)
    total[has_data] <- total[has_data] + embedding[has_data]     # running sum, for the mean
    count[has_data] <- count[has_data] + 1
    if (year == last_year) latest <- embedding
    cat("  10 m embeddings read for", year, "\n")
  }
  list(latest = latest, mean_all = total / count, template = template)
}
# Reading eight years of 10 m data downloads a few hundred megabytes, so we
# keep what we read in outputs/ and use that copy next time.
kept_copy <- "outputs/close_up_embeddings_10m.rds"
if (file.exists(kept_copy)) {
  cat("Using the 10 m close-up read earlier:", kept_copy, "\n")
  close_up <- readRDS(kept_copy)
  close_up$template <- rast(close_up$template)         # unpack the saved grid
} else {
  cat("Reading the 10 m close-up from Source Cooperative (a minute or more,",
      "depending on your connection)\n")
  close_up <- try(read_close_up(), silent = TRUE)
  if (!inherits(close_up, "try-error")) {
    saveRDS(list(latest = close_up$latest, mean_all = close_up$mean_all,
                 template = wrap(close_up$template)), kept_copy)
  }
}
if (inherits(close_up, "try-error")) {
  cat("Could not read the 10 m data (no internet?). The 1 km maps are still made.\n")
  close_up <- NULL
}

# ---- make the maps ------------------------------------------------------------------
maps <- list()
for (key in names(sets)) {
  model <- fromJSON(file.path("results", paste0("linear_model_", key, ".json")))
  region_map <- blank_1km
  values(region_map) <- suitability(model, cells_1km[, paste0("latest_", band_names)],
                                    cells_1km[, paste0("mean_", band_names)])
  names(region_map) <- "suitability"
  writeRaster(region_map, file.path("results", paste0("boobook_suitability_1km_", key, ".tif")),
              overwrite = TRUE, datatype = "FLT4S", gdal = "COMPRESS=DEFLATE")
  close_up_map <- NULL
  if (!is.null(close_up)) {
    close_up_map <- close_up$template
    values(close_up_map) <- suitability(model, close_up$latest, close_up$mean_all)
    names(close_up_map) <- "suitability"
    writeRaster(close_up_map, file.path("outputs", paste0("boobook_suitability_10m_", key, ".tif")),
                overwrite = TRUE, datatype = "FLT4S", gdal = "COMPRESS=DEFLATE")
  }
  maps[[key]] <- list(region = region_map, close_up = close_up_map, model = model)
  cat(sprintf("%s: 1 km map made, median suitability %.2f%s\n", sets[[key]],
              median(values(region_map), na.rm = TRUE),
              if (is.null(close_up_map)) "" else sprintf("; 10 m close-up %d x %d cells",
                                                         nrow(close_up_map), ncol(close_up_map))))
}

# ---- picture ---------------------------------------------------------------------------
# The two models put their scores on different ranges (a strongly penalised
# model keeps all its scores close together), so raw scores cannot be
# compared by eye. We show RANK instead: each cell's position among all the
# cells in the panel, from 0 (least suitable) to 1 (most suitable).
as_rank <- function(map) {
  ranked <- map
  has_value <- !is.na(values(map)[, 1])
  ranked[has_value] <- rank(values(map)[has_value, 1]) / sum(has_value)
  ranked
}
study_box <- ext(trim(maps[[1]]$region))        # the box that just holds the study area
png("figures/habitat_maps.png", width = 1500, height = if (is.null(close_up)) 1100 else 1750,
    res = 150)
layout(matrix(1:(if (is.null(close_up)) 2 else 4), ncol = 2, byrow = TRUE),
       heights = if (is.null(close_up)) 1 else c(1.75, 1))
par(mar = c(0.5, 0.5, 3.5, 4))
for (key in names(sets)) {
  plot(as_rank(maps[[key]]$region), col = hcl.colors(50, "viridis"), range = c(0, 1),
       ext = study_box, axes = FALSE, mar = NA, cex.main = 0.95,
       main = sprintf("%s (colour = rank)\n%d presence points, AUC of the map %.3f", sets[[key]],
                      maps[[key]]$model$presences, maps[[key]]$model$map_auc_mean))
}
if (!is.null(close_up)) {
  for (key in names(sets)) {
    plot(as_rank(maps[[key]]$close_up), col = hcl.colors(50, "viridis"), range = c(0, 1),
         axes = FALSE, mar = NA, cex.main = 0.9, main = "10 m close-up: Mount Coot-tha Forest")
  }
}
dev.off()
cat("Picture saved in figures/habitat_maps.png (colour shows rank: 0 = least suitable, 1 = most)\n")

# How alike are the two maps?
cat(sprintf("Correlation between the two 1 km maps: %.2f\n",
            cor(values(maps[[1]]$region), values(maps[[2]]$region), use = "complete.obs")))
