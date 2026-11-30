#!/usr/bin/env Rscript
# Step 5. Where should the next 120 sound recorders go?
#
# THE IDEA
# Step 4 gave two maps: our best estimate of occupancy, and how UNSURE we
# are. A new recorder teaches us most where we are least sure. So we place
# recorders to soak up as much of that uncertainty as we can.
#
# THE OPTIMISATION PROBLEM
#   Choose 120 cells so that as much uncertainty as possible lies within
#   5 km of a recorder, subject to these rules:
#     - recorders are at least 4 km apart
#     - none in the same 1 km cell as a recorder we already have, or in the
#       eight cells around it
#     - half go in likely habitat (the best quarter of the habitat map) and
#       half in unlikely habitat (the worst quarter). A model is only tested
#       where it says "no" if somebody listens there
#     - (second plan only) EVERY REGION GETS AT LEAST 15 RECORDERS
#
# We solve it twice:
#   Plan 1  "best for the map"       no regional rule
#   Plan 2  "at least 15 a region"   with the regional rule
# and then ask: what did the regional rule cost?
#
# Why would you want the regional rule? Recorders only where the map is
# weakest can leave whole districts with none. Managers, volunteers and
# funders are spread across the regions, and a region with no recorder can
# never surprise you.
#
# HOW IT IS SOLVED
# Checking every possible set of 120 cells is impossible (there are more
# combinations than atoms in the universe). We use a "greedy" method: pick
# the single best cell, mark the uncertainty around it as covered, pick the
# best of what is left, and so on. Greedy methods are simple and work well
# for coverage problems like this one.
#
# Packages needed:  install.packages("terra")
# Run it from this folder with:   Rscript 01_choose_recorder_sites.R Bs
#   (Bs or B = which occupancy model from step 4 to use. In RStudio, Source
#   uses Bs; to use B, change "Bs" in the "model <-" line under "settings")
# Outputs: results/recorder_plan_best.csv
#          results/recorder_plan_min_per_region.csv
#          results/recorders_per_region.csv
#          results/price_of_the_regional_rule.csv
#          figures/recorder_plans.png

library(terra)
# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "05_where_to_put_recorders"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

# ---- settings (change these and run again) --------------------------------
args <- commandArgs(trailingOnly = TRUE)
model <- if (length(args) >= 1) args[1] else "Bs"
per_half <- 60              # recorders in likely habitat, and in unlikely
most_uncertain <- 30        # of those, how many are "most uncertain cells"
min_spacing_km <- 4         # no two recorders closer than this
reach_km <- 5               # a recorder "covers" uncertainty this far around
away_from_existing_km <- 1  # stay this far from a recorder we already have
likely_share <- 0.25        # likely habitat = best quarter of the habitat map
unlikely_share <- 0.25      # unlikely habitat = worst quarter
n_regions <- 6              # how many regions to split the study area into
min_per_region <- 15        # the regional rule for plan 2
set.seed(2026)              # so the regions come out the same every time

dir.create("results", showWarnings = FALSE)
dir.create("figures", showWarnings = FALSE)

# ---- the maps ----------------------------------------------------------------
step4 <- "../04_occupancy_model"
unsure_map <- rast(file.path(step4, "results",
                             paste0("boobook_occupancy_sd_1km_", model, ".tif")))
occupancy_map <- rast(file.path(step4, "results",
                                paste0("boobook_occupancy_1km_", model, ".tif")))
habitat_map <- rast("../03_habitat_model/results/boobook_suitability_1km_all_records.tif")

# From here on every map is a plain list of numbers, one per 1 km cell, in
# the same order (left to right, top to bottom). That keeps the code simple.
unsure <- values(unsure_map)[, 1]
occupancy <- values(occupancy_map)[, 1]
habitat <- values(habitat_map)[, 1]
n_cells <- ncell(unsure_map)
xy <- xyFromCell(unsure_map, 1:n_cells)        # centre of every cell, metres
x <- xy[, 1]; y <- xy[, 2]
usable <- is.finite(unsure) & is.finite(habitat)

# ---- likely and unlikely habitat --------------------------------------------
likely_cut <- quantile(habitat[usable], 1 - likely_share)
unlikely_cut <- quantile(habitat[usable], unlikely_share)
half <- rep("", n_cells)
half[usable & habitat >= likely_cut] <- "likely"
half[usable & habitat <= unlikely_cut] <- "unlikely"

# ---- regions -----------------------------------------------------------------
# k-means groups the cells into compact clumps by position. We number the
# regions from north (1) to south (6).
groups <- kmeans(xy[usable, ], centers = n_regions, nstart = 5, iter.max = 50)
north_to_south <- rank(-groups$centers[, 2])
region <- rep(NA_integer_, n_cells)
region[usable] <- north_to_south[groups$cluster]
region_map <- rast(unsure_map); values(region_map) <- region

# ---- cells that already have a recorder ---------------------------------------
# New recorders should not sit on top of old ones. The table lists the 1 km
# cell of every recorder we already have (cell numbers as terra counts them).
allowed <- usable
existing <- unique(read.csv("../data/recorder_weeks_1km.csv")$cell)
for (cell in existing) {
  # distances are between cell centres, and the recorder can be anywhere in
  # its cell, so we add half a cell (500 m) to be safe. With the setting of
  # 1 km this rules out the recorder's own cell and the eight around it.
  allowed <- allowed & sqrt((x - x[cell])^2 + (y - y[cell])^2) >
    away_from_existing_km * 1000 + 500
}
cat("Existing recorders:", length(existing), "cells kept clear\n")

# ---- a helper: uncertainty within reach of every cell -----------------------
# A round window, reach_km cells in radius. focal() slides it over the map
# and adds up what falls inside, for every cell at once.
k <- reach_km
window <- outer(-k:k, -k:k, function(a, b) as.numeric(a^2 + b^2 <= k^2))
within_reach <- function(remaining) {
  r <- rast(unsure_map); values(r) <- remaining
  values(focal(r, w = window, fun = "sum", na.rm = TRUE, fillvalue = 0))[, 1]
}

# ---- the greedy method ----------------------------------------------------------
make_plan <- function(region_minimum) {
  remaining <- ifelse(usable, unsure, 0)   # uncertainty not yet near a recorder
  too_close <- rep(FALSE, n_cells)         # cells within 4 km of a chosen one
  chosen <- data.frame()
  total <- 2 * per_half
  kinds <- c("most uncertain cell", "gap filler")
  how_many <- c(most_uncertain, per_half - most_uncertain)
  for (i in 1:2) {
    count <- c(likely = 0, unlikely = 0)
    while (sum(count) < 2 * how_many[i]) {
      # What makes a cell good? For "most uncertain cells" its own
      # uncertainty; for "gap fillers" the uncertainty left within reach.
      score <- if (i == 1) unsure else within_reach(remaining)
      open_halves <- names(count)[count < how_many[i]]
      candidate <- allowed & !too_close
      ok <- candidate & half %in% open_halves

      # THE REGIONAL RULE. Count how many recorders each region still needs.
      # While there are plenty of picks left we choose freely. Once the
      # picks left only just cover what the regions still need, we choose
      # only from the regions that are short.
      have <- if (nrow(chosen)) tabulate(chosen$region, n_regions) else rep(0, n_regions)
      short <- pmax(region_minimum - have, 0)
      if (sum(short) >= total - nrow(chosen)) {
        in_short_region <- region %in% which(short > 0)
        if (any(ok & in_short_region)) {
          ok <- ok & in_short_region
        } else {
          # no cell of the wanted half in those regions: the regional rule
          # wins over the half-and-half rule
          ok <- candidate & half != "" & in_short_region
        }
      }
      if (!any(ok)) break
      best <- which.max(ifelse(ok, score, -Inf))

      distance <- sqrt((x - x[best])^2 + (y - y[best])^2)
      too_close <- too_close | distance < min_spacing_km * 1000
      remaining[distance <= reach_km * 1000] <- 0     # now covered
      chosen <- rbind(chosen, data.frame(
        cell = best, habitat = half[best], why = kinds[i],
        region = region[best], occupancy = round(occupancy[best], 2),
        how_unsure = round(unsure[best], 3)))
      count[half[best]] <- count[half[best]] + 1
    }
  }
  # how good is the plan? the uncertainty within reach of any recorder
  covered <- sum(unsure[usable]) - sum(remaining)
  list(sites = chosen, covered = covered)
}

best_plan <- make_plan(region_minimum = 0)
region_plan <- make_plan(region_minimum = min_per_region)

# ---- what did the regional rule cost? ----------------------------------------
all_uncertainty <- sum(unsure[usable])
kept <- 100 * region_plan$covered / best_plan$covered
per_region <- data.frame(
  region = 1:n_regions,
  cells_in_region = tabulate(region[usable], n_regions),
  best_for_the_map = tabulate(best_plan$sites$region, n_regions),
  min_per_region = tabulate(region_plan$sites$region, n_regions))
cat("\nRecorders in each region (1 = north, ", n_regions, " = south):\n", sep = "")
print(per_region, row.names = FALSE)
cat(sprintf("\nUncertainty within %d km of a recorder: plan 1 covers %.1f%% of the map total, plan 2 covers %.1f%%\n",
            reach_km, 100 * best_plan$covered / all_uncertainty,
            100 * region_plan$covered / all_uncertainty))
cat(sprintf("So requiring %d recorders in every region keeps %.1f%% of the best plan's value.\n",
            min_per_region, kept))
moved <- sum(!(region_plan$sites$cell %in% best_plan$sites$cell))
cat(moved, "of the", nrow(region_plan$sites), "sites differ between the two plans\n")
write.csv(per_region, "results/recorders_per_region.csv", row.names = FALSE)

# ---- how strict can the regional rule be before it hurts? ---------------------
# Solve the problem again for stricter and stricter minimums. With six
# regions and 120 recorders, a minimum of 20 forces an exactly even split.
cat("\nThe price of the regional rule:\n")
price <- data.frame()
for (minimum in c(0, 10, 15, 20)) {
  plan <- if (minimum == 0) best_plan else if (minimum == min_per_region) region_plan else
    make_plan(region_minimum = minimum)
  price <- rbind(price, data.frame(
    minimum_per_region = minimum,
    value_kept_percent = round(100 * plan$covered / best_plan$covered, 1),
    sites_moved = sum(!(plan$sites$cell %in% best_plan$sites$cell)),
    fewest_in_a_region = min(tabulate(plan$sites$region, n_regions))))
}
print(price, row.names = FALSE)
write.csv(price, "results/price_of_the_regional_rule.csv", row.names = FALSE)

# ---- save the plans ---------------------------------------------------------------
save_plan <- function(plan, file) {
  s <- plan$sites
  lonlat <- crds(project(vect(xy[s$cell, , drop = FALSE], crs = crs(unsure_map)),
                         "EPSG:4326"))
  out <- data.frame(order_chosen = seq_len(nrow(s)), s[, -1],
                    cell_lon = round(lonlat[, 1], 4),
                    cell_lat = round(lonlat[, 2], 4))
  write.csv(out, file, row.names = FALSE)
}
save_plan(best_plan, "results/recorder_plan_best.csv")
save_plan(region_plan, "results/recorder_plan_min_per_region.csv")

# ---- picture -----------------------------------------------------------------
# Shading: lighter = less certain. Markers differ by shape (why the site was
# chosen) and fill (which half), so the map works without colour.
borders <- as.polygons(region_map)
centres <- crds(centroids(borders))
region_id <- values(borders)[, 1]          # which region each outline is
shade <- colorRampPalette(c("#161d27", "#2c3a4b", "#566b82", "#8ea2b7"))(50)
png("figures/recorder_plans.png", width = 1900, height = 1250, res = 150)
par(mfrow = c(1, 2), mar = c(0.5, 0.5, 3, 0.5), bg = "#0f1419", col.main = "white")
draw <- function(plan, title) {
  plot(unsure_map, col = shade, legend = FALSE, axes = FALSE, main = title,
       cex.main = 1, colNA = "#0f1419")
  lines(borders, col = "white", lwd = 0.8)
  s <- plan$sites
  points(x[s$cell], y[s$cell], cex = 0.95,
         pch = ifelse(s$why == "most uncertain cell", 24, 21),
         bg = ifelse(s$habitat == "likely", "white", "black"),
         col = ifelse(s$habitat == "likely", "black", "white"))
  # in each region: its number, and how many recorders it gets
  n <- tabulate(s$region, n_regions)
  text(centres[, 1], centres[, 2],
       paste0("region ", region_id, "\n", n[region_id], " recorders"),
       col = "#ffd166", font = 2, cex = 0.8)
}
draw(best_plan, "Plan 1: best for the map")
legend("bottomright", inset = 0.01, cex = 0.7, bg = "#566b82", text.col = "white",
       xpd = NA,                    # let the legend sit outside the map itself
       pt.cex = 1.3, box.col = NA, pch = c(24, 21, 24, 21),
       pt.bg = c("white", "white", "black", "black"),
       col = c("black", "black", "white", "white"),
       legend = c("most uncertain cell, likely habitat", "gap filler, likely habitat",
                  "most uncertain cell, unlikely habitat", "gap filler, unlikely habitat"))
draw(region_plan, paste0("Plan 2: at least ", min_per_region, " in every region"))
dev.off()
cat("Plans saved in results/, picture in figures/recorder_plans.png\n")
