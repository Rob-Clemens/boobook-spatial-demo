#!/usr/bin/env Rscript
# Step 3c. Pick out the places that matter in the breeding season.
#
# THE QUESTION
# A Boobook record can be a bird passing through. For a habitat model we
# would rather learn from places an owl depends on. For the Powerful Owl we
# used nest trees. Few Boobook nests are on record, so we use a stand-in:
#
#     a place where a Boobook was recorded in THREE OR MORE DIFFERENT WEEKS
#     of one breeding season (August to January).
#
# An owl found at the same spot week after week while breeding is very
# likely a resident, not a visitor.
#
# WHAT THIS SCRIPT DOES
# 1. Groups records that are within 100 m of each other into one "place".
# 2. For every place and every breeding season, counts the weeks with a record.
# 3. Keeps places that reach three weeks in at least one season.
#
# Packages needed:  install.packages("terra")
# Run it from this folder with:   Rscript 03_select_breeding_places.R
# Input:    ../01_occurrence_records/outputs/boobook_ala_raw.csv
# Output:   outputs/breeding_places.csv
#
# Be honest about the limits (they are also in the README):
# - these are places with a resident owl, not nests;
# - a place needs an observer who came back at least three times, so regular
#   survey sites are over-represented.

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

# ---- settings -----------------------------------------------------------------
breeding_months <- c(8, 9, 10, 11, 12, 1)    # August to January
min_weeks <- 3                               # weeks with a record, one season
join_within_m <- 100                         # records this close are one place
dir.create("outputs", showWarnings = FALSE)

records <- read.csv("../01_occurrence_records/outputs/boobook_ala_raw.csv")
records$date <- as.Date(records$date)
records <- records[!is.na(records$date) & !is.na(records$lat) & !is.na(records$lon), ]
cat("Records with a date and coordinates:", nrow(records), "\n")

# ---- 1. places ------------------------------------------------------------------
# Work in metres so "within 100 m" is easy. Then join records into groups:
# any two records closer than 100 m go in the same group, and so does a
# record close to either of them, and so on along the chain. (This is
# called single-linkage clustering.)
xy <- crds(project(vect(records, geom = c("lon", "lat"), crs = "EPSG:4326"),
                   "EPSG:32756"))                       # UTM zone 56 south
tree <- hclust(dist(xy), method = "single")
records$place <- cutree(tree, h = join_within_m)
cat("Distinct places (records within", join_within_m, "m joined):",
    length(unique(records$place)), "\n")

# ---- 2. weeks -------------------------------------------------------------------
month <- as.integer(format(records$date, "%m"))
year <- as.integer(format(records$date, "%Y"))
season <- records[month %in% breeding_months, ]
# A breeding season runs across New Year. Label each season by the year it
# starts in, so January 2021 belongs to the 2020 season.
season$season <- ifelse(month == 1, year - 1, year)[month %in% breeding_months]
season$week <- as.integer(format(season$date, "%V"))    # week of the year, 1 to 53
# weeks with a record, for each place in each season
weeks <- aggregate(week ~ place + season, data = season,
                   FUN = function(w) length(unique(w)))
best <- tapply(weeks$week, weeks$place, max)            # best season for each place
cat("Places with any breeding-season record:", length(best), "\n")
for (n in c(2, 3, 4, 6)) {
  cat("  with records in", n, "or more weeks of one season:", sum(best >= n), "\n")
}

# ---- 3. keep --------------------------------------------------------------------
keep <- as.integer(names(best)[best >= min_weeks])
rows <- lapply(keep, function(place) {
  group <- season[season$place == place, ]
  # One point per place: the coordinate recorded most often there.
  spots <- as.data.frame(table(lon = group$lon, lat = group$lat),
                         stringsAsFactors = FALSE)
  most_used <- spots[which.max(spots$Freq), ]
  data.frame(
    lon = as.numeric(most_used$lon), lat = as.numeric(most_used$lat),
    weeks_in_best_season = best[[as.character(place)]],
    seasons_with_3_weeks = sum(weeks$week[weeks$place == place] >= min_weeks),
    records = nrow(group),
    main_source = names(which.max(table(group$data_resource))))
})
places <- do.call(rbind, rows)
places <- places[order(places$lat, places$lon), ]
write.csv(places, "outputs/breeding_places.csv", row.names = FALSE)
cat("\nSaved", nrow(places), "breeding-season places to outputs/breeding_places.csv\n")
cat("Where they come from:\n")
print(sort(table(places$main_source), decreasing = TRUE))
