#!/usr/bin/env Rscript
# Step 7c. Where should 100 recorders go to watch bird communities change?
#
# *** THE "SHIFT" INDEX BELOW IS OUR OWN ILLUSTRATION. ***
# It is not from Maron et al. (2026) and it is not a fitted forecast. It is
# a reasoned guess at where a community is most likely to change, built so
# that you can see how such a guess becomes a survey plan. Change the
# recipe and see what happens.
#
# THE IDEA
# Step 5 put recorders where the MAP is least certain. This step asks a
# different question: where is a bird COMMUNITY most likely to change, so
# that recorders there would catch the change early?
#
# A place is worth watching (a "sentinel" site) when
#     the community is there                       (community score)
#     Noisy Miners are not there yet               (1 - miner here)
#     but Noisy Miners are close by                (miner nearby)
#     and the land is under pressure               (0.5 + threat)
# Multiply the four together and call it the SHIFT index.
#
# To tell real change from an odd year you also need places that should NOT
# change ("reference" sites): the community is there, miners are far away
# and the land is safe.
#
# THE OPTIMISATION PROBLEM
#   Choose 75 sentinel cells with the largest total shift index, and 25
#   reference cells with the largest total reference index, subject to:
#     - each of the three communities gets 25 sentinel sites
#     - at least 13 of each 25 are where we are SURE the community occurs
#     - sentinel sites are at least 7.5 km apart
#     - reference sites are at least 15 km apart, 7.5 km from any sentinel
#       site, and only where we are sure the community occurs
#     - every site has at least 20% tree cover in the surrounding country
#
# As in step 5, it is solved with a greedy method, and solved twice: once
# without the sharing rule (Plan 1) and once with it (Plan 2), so you can
# see what the rule changes.
#
# Packages needed:  install.packages("terra")
# Run it from this folder with:   Rscript 03_choose_sensor_sites.R   (under a minute)
# Inputs:   results/species_probability_1km.tif, species_uncertainty_1km.tif
#           ../data/threat_layers_1km.tif, ../data/covariates_1km.tif
# Outputs:  results/sensor_plan.csv
#           results/sensors_per_community.csv
#           figures/sensor_plan.png

library(terra)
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

# ---- settings (change these and run again) ---------------------------------------
sentinel_per_community <- 25
sure_per_community <- 13          # of those 25, at least this many where "sure"
reference_sites <- 25             # shared out among the communities below
sentinel_spacing_km <- 7.5
reference_spacing_km <- 15
species_needed <- 4               # a community is "likely" when at least 4 of
probability_needed <- 0.5         #   its 5 species are more likely than not
min_tree_cover_pct <- 20
miner_reach_km <- 3               # "nearby" for Noisy Miners
threat_weights <- c(development = 1, fire = 1, unprotected = 1)
dir.create("figures", showWarnings = FALSE)

# ---- the layers ---------------------------------------------------------------------
species <- read.csv("species.csv")
probability <- rast("results/species_probability_1km.tif")
uncertainty <- rast("results/species_uncertainty_1km.tif")
n_cells <- ncell(probability)
xy <- xyFromCell(probability, 1:n_cells) / 1000        # cell centres, km
in_area <- !is.na(values(probability[["noisy_miner"]])[, 1])

# Noisy Miners: here, and on average within about 3 km
miner_map <- probability[["noisy_miner"]]
reach <- 2 * miner_reach_km + 1                        # a 7 x 7 window of cells
miner_here <- values(miner_map)[, 1]
miner_nearby <- values(focal(miner_map, w = reach, fun = "mean", na.rm = TRUE))[, 1]
miner_unsure <- values(uncertainty[["noisy_miner"]])[, 1]

# Threat: the average of three layers, each from 0 (none) to 1 (high).
#   development   land the regional plan earmarks for urban growth
#   fire          how often the cell burnt in the last ten years
#   unprotected   1 outside protected areas, 0 inside
threat_layers <- values(rast("../data/threat_layers_1km.tif"))
threat <- as.numeric(threat_layers[, names(threat_weights)] %*% threat_weights) /
  sum(threat_weights)
protected <- threat_layers[, "unprotected"] == 0

tree_cover <- values(rast("../data/covariates_1km.tif")[["tree_cover_nearby_pct"]])[, 1]
eligible <- in_area & !is.na(tree_cover) & tree_cover >= min_tree_cover_pct & !is.na(threat)

# ---- score each community -----------------------------------------------------------
communities <- setdiff(unique(species$community), "(pressure species)")
layers <- list()
for (name in communities) {
  keys <- species$key[species$community == name]
  p <- values(probability[[keys]])          # one column per species
  u <- values(uncertainty[[keys]])
  score <- rowMeans(p)                      # how strongly the community shows
  likely <- in_area & rowSums(p >= probability_needed) >= species_needed
  # "sure": still true after every probability is lowered by its uncertainty
  sure <- in_area & rowSums(p - u >= probability_needed) >= species_needed
  unsure <- (rowSums(u) + miner_unsure) / (ncol(u) + 1)
  unsure_scaled <- pmin(unsure / quantile(unsure[likely], 0.95), 1)
  layers[[name]] <- list(
    score = score, likely = likely, sure = sure, unsure = unsure,
    unsure_scaled = unsure_scaled,
    shift = score * (1 - miner_here) * miner_nearby * (0.5 + threat),
    reference = score * (1 - miner_here) * (1 - miner_nearby) * (1 - threat))
  cat(sprintf("%s: likely in %.1f%% of the study area, sure in %.1f%%\n", name,
              100 * sum(likely) / sum(in_area), 100 * sum(sure) / sum(in_area)))
}
# The community with the least country chooses first, so that it is not
# crowded out by the spacing rule.
communities <- communities[order(sapply(layers, function(l) sum(l$likely)))]

# ---- the greedy method ----------------------------------------------------------------
# Take the best-scoring allowed cells, skipping any that are too close to a
# site already taken.
pick <- function(score, allowed, how_many, taken, spacing_km) {
  chosen <- integer(0)
  if (how_many < 1) return(chosen)
  for (cell in order(ifelse(allowed, score, -Inf), decreasing = TRUE)) {
    if (!allowed[cell]) break                      # nothing allowed is left
    others <- c(taken, chosen)
    if (length(others) && min(sqrt((xy[others, 1] - xy[cell, 1])^2 +
                                   (xy[others, 2] - xy[cell, 2])^2)) < spacing_km) next
    chosen <- c(chosen, cell)
    if (length(chosen) == how_many) break
  }
  chosen
}
one_row <- function(cells, community, type, where) {
  if (!length(cells)) return(NULL)
  data.frame(cell = cells, community = community, type = type, picked_where = where)
}

# ---- Plan 1: no sharing rule ------------------------------------------------------------
# Simply the 75 cells with the highest shift index for ANY community.
shift_table <- sapply(layers[communities], function(l) ifelse(l$likely, l$shift, 0))
best_shift <- apply(shift_table, 1, max)
free_cells <- pick(best_shift, eligible & best_shift > 0,
                   sentinel_per_community * length(communities), integer(0),
                   sentinel_spacing_km)
free_plan <- data.frame(cell = free_cells,
                        community = communities[apply(shift_table[free_cells, ], 1, which.max)])

# ---- Plan 2: shared among the communities ------------------------------------------------
plan <- NULL
for (name in communities) {
  l <- layers[[name]]
  taken <- plan$cell
  # first, the sites where we are sure the community occurs
  where_sure <- pick(l$shift, eligible & l$sure, sure_per_community, taken,
                     sentinel_spacing_km)
  # then the rest where it is likely; here a less certain map counts in a
  # cell's favour, because a recorder there also improves the map
  where_likely <- pick(l$shift * (1 + l$unsure_scaled), eligible & l$likely,
                       sentinel_per_community - length(where_sure),
                       c(taken, where_sure), sentinel_spacing_km)
  plan <- rbind(plan, one_row(where_sure, name, "sentinel", "sure"),
                one_row(where_likely, name, "sentinel", "likely"))
}
# reference sites: shared out as evenly as they will go (9, 8 and 8)
share <- rep(reference_sites %/% length(communities), length(communities))
left_over <- reference_sites - sum(share)
share[seq_len(left_over)] <- share[seq_len(left_over)] + 1
# mark every cell that is too close to a sentinel site
near_a_sentinel <- rep(FALSE, n_cells)
for (cell in plan$cell) {
  near_a_sentinel <- near_a_sentinel |
    sqrt((xy[, 1] - xy[cell, 1])^2 + (xy[, 2] - xy[cell, 2])^2) < sentinel_spacing_km
}
far_from_sentinels <- !near_a_sentinel
for (i in seq_along(communities)) {
  l <- layers[[communities[i]]]
  taken <- plan$cell[plan$type == "reference"]
  cells <- pick(l$reference, eligible & l$sure & far_from_sentinels, share[i], taken,
                reference_spacing_km)
  plan <- rbind(plan, one_row(cells, communities[i], "reference", "sure"))
}

# ---- describe every site ---------------------------------------------------------------
lonlat <- crds(project(vect(xy[plan$cell, , drop = FALSE] * 1000, crs = crs(probability)),
                       "EPSG:4326"))
value_at <- function(what) mapply(function(cell, name) layers[[name]][[what]][cell],
                                  plan$cell, plan$community)
plan$cell_lon <- round(lonlat[, 1], 4)
plan$cell_lat <- round(lonlat[, 2], 4)
plan$community_score <- round(value_at("score"), 3)
plan$community_sure <- value_at("sure")        # are we sure the community is here?
plan$noisy_miner_here <- round(miner_here[plan$cell], 3)
plan$noisy_miner_nearby <- round(miner_nearby[plan$cell], 3)
plan$threat <- round(threat[plan$cell], 3)
plan$map_uncertainty <- round(value_at("unsure"), 3)
plan$shift_index <- round(value_at("shift"), 4)
plan$in_protected_area <- protected[plan$cell]
write.csv(plan[, -1], "results/sensor_plan.csv", row.names = FALSE)

# ---- what did the sharing rule change? ----------------------------------------------------
sentinel_plan <- plan[plan$type == "sentinel", ]
per_community <- data.frame(
  community = communities,
  share_of_study_area_pct = round(100 * sapply(layers[communities], function(l)
    sum(l$likely)) / sum(in_area), 1),
  plan_1_no_sharing = as.integer(table(factor(free_plan$community, communities))),
  plan_2_shared = as.integer(table(factor(sentinel_plan$community, communities))),
  of_those_where_sure = as.integer(table(factor(
    sentinel_plan$community[sentinel_plan$community_sure], communities))),
  reference = as.integer(table(factor(plan$community[plan$type == "reference"], communities))))
cat("\nSentinel sites for each community:\n")
print(per_community, row.names = FALSE)
write.csv(per_community, "results/sensors_per_community.csv", row.names = FALSE)
kept <- 100 * sum(sentinel_plan$shift_index) / sum(best_shift[free_cells])
cat(sprintf("\nThe shared plan keeps %.0f%% of the total shift index of the unshared plan.\n", kept))
cat("\nMedian values at the chosen sites:\n")
print(aggregate(cbind(community_score, noisy_miner_here, noisy_miner_nearby, threat) ~
                  community + type, data = plan, FUN = function(v) round(median(v), 2)),
      row.names = FALSE)
cat(sprintf("\n%d sites in all; %d in protected areas\n", nrow(plan),
            sum(plan$in_protected_area)))

# ---- picture --------------------------------------------------------------------------------
# One panel per community. Shading: the shift index where the community is
# likely (lighter = more likely to change). Circles are sentinel sites and
# triangles are reference sites.
shade <- colorRampPalette(c("#1b2430", "#35506b", "#6f93b3", "#c9dcea"))(50)
outline <- as.polygons(ifel(is.na(probability[["noisy_miner"]]), NA, 1))
study_box <- ext(trim(probability[["noisy_miner"]]))   # the box that just holds the study area
png("figures/sensor_plan.png", width = 2100, height = 1050, res = 150)
par(mfrow = c(1, 3), mar = c(0.5, 0.5, 3, 0.5), bg = "#0f1419", col.main = "white")
for (name in communities) {
  l <- layers[[name]]
  panel <- rast(probability[[1]])
  top <- quantile(l$shift[l$likely], 0.995)
  values(panel) <- ifelse(l$likely, pmin(l$shift / top, 1), NA)
  plot(panel, col = shade, range = c(0, 1), axes = FALSE, legend = FALSE,
       colNA = "#0f1419", mar = NA, ext = study_box, main = name, cex.main = 1.1)
  lines(outline, col = "#5b6b7c", lwd = 0.6)
  here <- plan[plan$community == name, ]
  is_sentinel <- here$type == "sentinel"
  points(xy[here$cell[is_sentinel], , drop = FALSE] * 1000, pch = 21, bg = "white",
         col = "black", cex = 1.3)
  points(xy[here$cell[!is_sentinel], , drop = FALSE] * 1000, pch = 24, bg = "black",
         col = "white", cex = 1.3, lwd = 1.5)
  if (name == communities[1]) {
    legend("bottomleft", inset = 0.02, cex = 0.95, bg = "#566b82", box.col = NA,
           text.col = "white", pch = c(21, 24), pt.bg = c("white", "black"),
           col = c("black", "white"), pt.cex = 1.3,
           xpd = NA,                    # let the legend sit outside the map itself
           legend = c("sentinel site (watch for change)",
                      "reference site (should not change)"))
  }
}
dev.off()
cat("Saved results/sensor_plan.csv and figures/sensor_plan.png\n")
