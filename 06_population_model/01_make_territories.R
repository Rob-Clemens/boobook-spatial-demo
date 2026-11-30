#!/usr/bin/env Rscript
# Step 6a. Lay out owl territories on the map.
#
# *** THE NUMBERS IN THIS STEP ARE MADE UP. ***
# Nobody has measured how much land a pair of Boobooks needs in this region,
# so the territory size below is a placeholder chosen to make a workable
# example. The method is real; the answers are not findings.
#
# THE IDEA
# A population model needs to know where pairs of owls could live. We build
# that from the two maps we already have:
#
#   habitat index = chance the cell is occupied (step 4)
#                   x how suitable the habitat looks (step 3)
#
# Good habitat packs territories closely; poor habitat spreads them out;
# very poor habitat holds none. We then place territories one at a time,
# each one claiming a circle of land big enough to hold one pair.
#
# To keep the example quick, we work in a window around Brisbane, not the
# whole study area.
#
# Packages needed:  install.packages("terra")
# Run it from this folder with:   Rscript 01_make_territories.R Bs
#   (Bs or B = which occupancy model from step 4 to use. In RStudio, Source
#   uses Bs; to use B, change "Bs" in the "model <-" line under "settings")
# Outputs:  results/territories.csv
#           figures/territories.png

library(terra)
# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "06_population_model"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

# ---- settings -----------------------------------------------------------------
arguments <- commandArgs(trailingOnly = TRUE)
model <- if (length(arguments)) arguments[1] else "Bs"
window_centre <- c(153.02, -27.47)    # Brisbane (longitude, latitude)
window_km <- c(70, 90)                # width and height of the window
# MADE UP: land needed by one pair in typical habitat, and its limits.
area_per_pair_km2 <- 6
smallest_km2 <- 3
largest_km2 <- 25
people_for_fully_suburban <- 1000     # people per km2 that counts as "suburb"
dir.create("results", showWarnings = FALSE)
dir.create("figures", showWarnings = FALSE)

# ---- the maps, cut down to the window -------------------------------------------
occupancy <- rast(sprintf("../04_occupancy_model/results/boobook_occupancy_1km_%s.tif", model))
suitability <- rast("../03_habitat_model/results/boobook_suitability_1km_all_records.tif")
people <- 10^rast("../data/covariates_1km.tif")[["people_per_km2_log10"]] - 1

centre <- crds(project(vect(matrix(window_centre, 1), crs = "EPSG:4326"), crs(occupancy)))
window <- ext(centre[1] - window_km[1] * 500, centre[1] + window_km[1] * 500,
              centre[2] - window_km[2] * 500, centre[2] + window_km[2] * 500)
occupancy <- crop(occupancy, window)
suitability <- crop(suitability, window)
people <- crop(people, window)
land <- !is.na(occupancy) & !is.na(suitability)        # TRUE where we have both maps

# ---- habitat index ----------------------------------------------------------------
# Suitability is rescaled so that the best 1% of land scores 1.
top_suitability <- quantile(values(suitability)[values(land)], 0.99)
relative_suitability <- clamp(suitability / top_suitability, 0, 1)
index <- ifel(land, occupancy * relative_suitability, 0)

# Average of the land cells within a radius (cells are 1 km). An owl uses
# the land around it, so we smooth over about one territory.
mean_within <- function(layer, radius_km) {
  reach <- ceiling(radius_km)
  offsets <- -reach:reach
  disc <- outer(offsets, offsets, function(a, b) sqrt(a^2 + b^2) <= radius_km) * 1
  total <- focal(ifel(land, layer, 0), w = disc, fun = "sum", fillvalue = 0)
  count <- focal(land * 1, w = disc, fun = "sum", fillvalue = 0)
  ifel(land, total / count, 0)
}
index <- mean_within(index, 1.5)
people <- mean_within(ifel(is.na(people), 0, people), 1.5)

# From here on it is easier to work with plain tables of numbers (matrices):
# one row and column for each row and column of 1 km cells.
index_m <- as.matrix(index, wide = TRUE)
people_m <- as.matrix(people, wide = TRUE)
land_m <- as.matrix(land, wide = TRUE) == 1
n_rows <- nrow(index_m)
n_cols <- ncol(index_m)

# ---- how many pairs fit? -------------------------------------------------------------
# Typical habitat (the median) holds one pair per area_per_pair_km2.
# Habitat twice as good holds twice as many, and no better than that.
typical <- median(index_m[land_m])
pairs_per_km2 <- pmin(pmax(index_m / typical, 0), 2) / area_per_pair_km2
# where a pair would need more than largest_km2, there is no territory
pairs_per_km2[pairs_per_km2 < 1 / largest_km2] <- 0
cat(sprintf("Window: %d km2 of land; room for about %.0f pairs\n",
            sum(land_m), sum(pairs_per_km2)))

# ---- place them ---------------------------------------------------------------------
# Take the best unclaimed cell. Grow a circle around it until it holds one
# pair's worth of unclaimed habitat. That circle is a territory. Repeat.
unclaimed <- pairs_per_km2           # habitat nobody has claimed yet
candidates <- pairs_per_km2          # cells that may still become a centre
r_min <- sqrt(smallest_km2 / pi)     # radius of the smallest territory, km
r_max <- sqrt(largest_km2 / pi)
reach <- ceiling(r_max) + 1
territories <- list()
repeat {
  best <- which.max(candidates)
  if (candidates[best] <= 0) break
  r0 <- row(candidates)[best]
  c0 <- col(candidates)[best]
  # a small box of cells around the centre, and their distance from it
  rr <- max(r0 - reach, 1):min(r0 + reach, n_rows)
  cc <- max(c0 - reach, 1):min(c0 + reach, n_cols)
  distance <- outer(rr - r0, cc - c0, function(a, b) sqrt(a^2 + b^2))
  nearest_first <- order(distance)
  d_sorted <- distance[nearest_first]
  running <- cumsum(ifelse(d_sorted <= r_max, unclaimed[rr, cc][nearest_first], 0))
  # the radius at which the circle first holds one pair's worth
  radius <- if (max(running) < 1) r_max else d_sorted[which(running >= 1)[1]]
  radius <- min(max(radius, r_min), r_max)
  inside <- distance <= radius
  holds <- sum(unclaimed[rr, cc][inside])
  if (holds >= 0.5) {                # at least half a pair's worth: keep it
    box <- unclaimed[rr, cc]; box[inside] <- 0; unclaimed[rr, cc] <- box
    box <- candidates[rr, cc]; box[inside] <- 0; candidates[rr, cc] <- box
    territories[[length(territories) + 1]] <- data.frame(
      # centre of the territory, in whole metres (UTM zone 56 south, EPSG:32756)
      x = round(xFromCol(index, c0)), y = round(yFromRow(index, r0)),
      area_km2 = round(pi * radius^2, 1),
      habitat = round(index_m[r0, c0], 3),
      people_per_km2 = round(people_m[r0, c0]))
  } else {
    candidates[r0, c0] <- 0          # too little here: never a centre
  }
}
territories <- do.call(rbind, territories)
# How suburban is each territory? 0 = bush, 1 = fully suburban.
territories$suburban <- round(pmin(territories$people_per_km2 / people_for_fully_suburban, 1), 3)
# the same centres in degrees, handy for Google Earth or a GIS
in_degrees <- crds(project(vect(territories, geom = c("x", "y"), crs = crs(index)), "EPSG:4326"))
territories$lon <- round(in_degrees[, 1], 5)
territories$lat <- round(in_degrees[, 2], 5)
write.csv(territories, "results/territories.csv", row.names = FALSE)
cat(sprintf("Placed %d territories; median area %.1f km2\n", nrow(territories),
            median(territories$area_km2)))
cat(sprintf("Suburban index: %d territories at 0.5 or more, %d below 0.05 (bush)\n",
            sum(territories$suburban >= 0.5), sum(territories$suburban < 0.05)))

# ---- picture ----------------------------------------------------------------------------
png("figures/territories.png", width = 900, height = 1050, res = 150)
plot(ifel(land, log10(1 + people), NA), col = grey(seq(1, 0.15, length.out = 50)),
     range = c(0, 3.5), axes = FALSE, legend = FALSE, mar = c(1, 1, 3, 1),
     main = paste0(nrow(territories), " made-up Boobook territories around Brisbane\n",
                   "darker background = more people"), cex.main = 0.85)
points(territories$x, territories$y, pch = 21, bg = "black", col = "white", cex = 0.6, lwd = 0.5)
dev.off()
cat("Saved results/territories.csv and figures/territories.png\n")
