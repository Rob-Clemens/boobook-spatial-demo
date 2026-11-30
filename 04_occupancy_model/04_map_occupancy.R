#!/usr/bin/env Rscript
# Step 4d. Draw the occupancy map, and the map of how sure we are.
#
# The fitted model is applied to every 1 km cell of the study area. Because
# the model is Bayesian we do not get one answer per cell: we get a thousand
# or more plausible answers. Their MEAN is our best estimate, and their
# SPREAD (standard deviation) says how unsure we are. The spread map is what
# step 5 uses to decide where new recorders would help most.
#
# A SECOND RUN GIVES A SLIGHTLY DIFFERENT SPATIAL MAP
# For the spatial version (Bs), each plausible answer includes a random draw
# of the spatial effect at every cell. To save time the work is shared
# among four processor threads, and then two runs from the same fitted
# model differ a little, even with the random seed fixed. With one thread
# the map repeats exactly, and takes about twice as long: see "threads"
# below. The guide says how much two runs differ.
#
# Packages needed:  install.packages(c("spOccupancy", "terra"))
# Run it with:      Rscript 04_map_occupancy.R B
#   (A, B or Bs: the version you fitted with 03_fit_occupancy.R. In RStudio,
#   Source uses B; for another version change "B" in the "model <-" line
#   below. About a minute for A or B, about 11 minutes for Bs)
# Input:   outputs/fit_<model>.rds, saved by 03_fit_occupancy.R. The fitted
#          models are too large to include, so run that script first.
# Outputs: results/boobook_occupancy_1km_<model>.tif       (best estimate)
#          results/boobook_occupancy_sd_1km_<model>.tif    (how unsure)
#          figures/occupancy_maps_<model>.png

library(spOccupancy)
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

args <- commandArgs(trailingOnly = TRUE)
model <- if (length(args) >= 1) args[1] else "B"
threads <- 4     # processor threads for the spatial version. 4 is quick, but
                 # the map then differs a little from run to run. Use 1 for
                 # a map that repeats exactly (about twice as slow).
set.seed(2026)   # fixes the random draws: enough to repeat when threads is 1
fit_file <- file.path("outputs", paste0("fit_", model, ".rds"))
if (!file.exists(fit_file)) {
  stop("There is no fitted model for version ", model, " yet. Run 03_fit_occupancy.R ",
       "for that version first: it saves ", fit_file, ".")
}
saved <- readRDS(fit_file)
fit <- saved$fit; vars <- saved$occ_vars; sites <- saved$sites

# ---- the map layers for every cell ---------------------------------------
layers <- rast("../data/covariates_1km.tif")
if ("ae_suitability_logit" %in% vars) {
  habitat <- rast("../03_habitat_model/results/boobook_suitability_1km_all_records.tif")
  p <- clamp(habitat, 1e-5, 1 - 1e-5)
  logit <- log(p / (1 - p))
  names(logit) <- "ae_suitability_logit"
  layers <- c(layers, resample(logit, layers, method = "near"))
}
cells <- as.data.frame(layers[[vars]], xy = TRUE, na.rm = TRUE)
cat("Cells to predict:", nrow(cells), "\n")

# Scale the layers exactly as they were scaled when the model was fitted.
X <- as.matrix(cells[, vars])
X <- sweep(sweep(X, 2, saved$centre[vars], "-"), 2, saved$spread[vars], "/")

# Extrapolation check: is any cell unlike every site we surveyed? There the
# model is guessing, and the map should be read with care.
site_range <- apply(scale(sites[, vars], center = saved$centre[vars],
                          scale = saved$spread[vars]), 2, range)
outside <- rowSums(sweep(X, 2, site_range[1, ], "<") |
                     sweep(X, 2, site_range[2, ], ">")) > 0
cat(sprintf("Cells with conditions outside those surveyed: %.1f%%\n",
            100 * mean(outside)))
X <- cbind(1, X)                               # the intercept column

# ---- predict, a few thousand cells at a time -----------------------------
lonlat <- as.data.frame(project(vect(cells[, c("x", "y")], geom = c("x", "y"),
                                     crs = crs(layers)), "EPSG:4326"),
                        geom = "XY")
lat0 <- mean(sites$lat) * pi / 180
coords <- cbind(lonlat$x * 111320 * cos(lat0), lonlat$y * 110540)
n <- nrow(X); estimate <- numeric(n); unsure <- numeric(n)
for (first in seq(1, n, by = 4000)) {
  last <- min(first + 3999, n)
  if (model == "Bs") {
    pred <- predict(fit, X.0 = X[first:last, , drop = FALSE],
                    coords.0 = coords[first:last, , drop = FALSE],
                    n.omp.threads = threads, verbose = FALSE)
  } else {
    pred <- predict(fit, X.0 = X[first:last, , drop = FALSE])
  }
  samples <- pred$psi.0.samples                # one row per plausible answer
  estimate[first:last] <- colMeans(samples)
  unsure[first:last] <- apply(samples, 2, sd)
}

# ---- save as maps ----------------------------------------------------------
template <- rast(layers[[1]])
where <- cellFromXY(template, cells[, c("x", "y")])
to_map <- function(values) { r <- template; r[] <- NA; r[where] <- values; r }
mean_map <- to_map(estimate); sd_map <- to_map(unsure)
dir.create("results", showWarnings = FALSE)
dir.create("figures", showWarnings = FALSE)
writeRaster(mean_map, file.path("results", paste0("boobook_occupancy_1km_", model, ".tif")),
            overwrite = TRUE)
writeRaster(sd_map, file.path("results", paste0("boobook_occupancy_sd_1km_", model, ".tif")),
            overwrite = TRUE)
cat(sprintf("Mean occupancy %.2f | cells above 0.5: %.0f%% | mean spread %.2f\n",
            mean(estimate), 100 * mean(estimate > 0.5), mean(unsure)))

png(file.path("figures", paste0("occupancy_maps_", model, ".png")),
    width = 1500, height = 1000, res = 150)
par(mfrow = c(1, 2), mar = c(1, 1, 3, 4))
plot(mean_map, col = hcl.colors(50, "viridis"), range = c(0, 1), axes = FALSE,
     main = "Chance a 1 km cell is occupied")
# The same colour scale for every version, so that their maps can be compared
# side by side. 0.5 is the largest spread a chance between 0 and 1 can have.
plot(sd_map, col = hcl.colors(50, "inferno"), range = c(0, 0.5), axes = FALSE,
     main = "How unsure we are (spread)")
dev.off()
cat("Maps saved in results/ and figures/\n")
