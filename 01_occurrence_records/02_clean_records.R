#!/usr/bin/env Rscript
# Step 1b. Clean the Boobook records and make the list of presence points.
#
# WHAT THIS SCRIPT DOES
# 1. Drops records with no coordinates.
# 2. Checks how precisely each record is located (and shows why it matters).
# 3. Removes repeat records at exactly the same spot. Fifty records of one
#    owl in one garden should not count fifty times.
# 4. Keeps at most 3,000 points, chosen at random, so that later steps stay
#    quick. (Our download gave fewer than that, so none were dropped.)
# 5. Draws two pictures so you can see what you have.
#
# Packages needed:  none beyond R itself
# Run it from this folder with:   Rscript 02_clean_records.R
#   (after 01_download_ala_records.R)
# Outputs:  outputs/boobook_presence_points.csv
#           figures/boobook_records_map.png
#           figures/boobook_records_by_year.png

# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "01_occurrence_records"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

# ---- settings -----------------------------------------------------------------
max_points <- 3000      # upper limit on presence points
min_year <- NA          # e.g. 2017 to keep only records since the satellite
                        # data began. NA keeps every year (what we used).
set.seed(42)            # fixes the "random" choice so you get the same answer
dir.create("figures", showWarnings = FALSE)

records <- read.csv("outputs/boobook_ala_raw.csv")
cat("Records downloaded:", nrow(records), "\n")

# ---- 1. coordinates -------------------------------------------------------------
records <- records[!is.na(records$lat) & !is.na(records$lon), ]
cat("With coordinates:", nrow(records), "\n")

# ---- 2. precision ---------------------------------------------------------------
# A coordinate written as -27.5, 153.0 could be anywhere in an 11 km square.
# Counting decimal places is a quick way to spot coordinates that have been
# rounded, either by the observer or on purpose to protect a sensitive
# species (the ALA "generalises" the locations of some threatened species).
# The Southern Boobook is not a sensitive species, so we only report this.
decimal_places <- function(value) {
  text <- sub("0+$", "", sprintf("%.6f", value))     # drop trailing zeros
  nchar(sub("^[^.]*\\.?", "", text))                  # count what follows the point
}
places <- pmin(decimal_places(records$lat), decimal_places(records$lon))
cat("\nDecimal places in the coordinates (fewer = rounder = less precise):\n")
print(table(places))
cat("Records rounded to two decimal places or fewer:", sum(places <= 2),
    "\nThey passed the 500 m filter on the stated uncertainty, so we keep them,",
    "\nbut for a sensitive species you would drop them.\n")

# ---- optional: year -------------------------------------------------------------
if (!is.na(min_year)) {
  records <- records[!is.na(records$year) & records$year >= min_year, ]
  cat("\nFrom", min_year, "onward:", nrow(records), "\n")
}

# ---- 3. repeats -----------------------------------------------------------------
points <- records[!duplicated(records[, c("lat", "lon")]), ]
cat("\nRepeat records at exactly the same spot removed:", nrow(records) - nrow(points),
    "\nDistinct places:", nrow(points), "\n")

# ---- 4. cap ---------------------------------------------------------------------
if (nrow(points) > max_points) {
  points <- points[sample(nrow(points), max_points), ]
  cat("Kept a random", max_points, "of them\n")
}
points <- points[order(points$lat, points$lon),
                 c("lon", "lat", "year", "uncertainty_m", "data_resource",
                   "licence", "record_id")]
write.csv(points, "outputs/boobook_presence_points.csv", row.names = FALSE)
cat("\nSaved", nrow(points), "presence points to outputs/boobook_presence_points.csv\n")

# ---- 5. pictures ----------------------------------------------------------------
# A map. Records crowd around towns and roads because that is where people
# are. Keep that in mind: step 3 deals with it.
towns <- data.frame(
  name = c("Brisbane", "Gold Coast", "Sunshine Coast", "Toowoomba", "Gympie", "Bundaberg"),
  lon = c(153.03, 153.41, 153.07, 151.95, 152.66, 152.35),
  lat = c(-27.47, -28.02, -26.65, -27.56, -26.19, -24.87))
png("figures/boobook_records_map.png", width = 900, height = 1200, res = 150)
plot(points$lon, points$lat, pch = 16, cex = 0.35, col = "#1f6f8b80",
     xlab = "Longitude", ylab = "Latitude",
     asp = 1 / cos(27 * pi / 180),            # so the map is not stretched
     main = paste0("Southern Boobook: ", nrow(points), " presence points\n",
                   "Atlas of Living Australia, located to 500 m or better"),
     cex.main = 0.9)
points(towns$lon, towns$lat, pch = 15, cex = 0.8)
text(towns$lon, towns$lat, towns$name, pos = 4, cex = 0.7)
dev.off()

by_year <- table(records$year)
png("figures/boobook_records_by_year.png", width = 1050, height = 480, res = 150)
par(mar = c(4, 4, 2, 1))
years <- as.numeric(names(by_year))
plot(years, as.numeric(by_year), type = "h", lwd = 4, col = "#1f6f8b", lend = 1,
     xlim = c(min(years), max(years) + 16),      # room on the right for the label
     xlab = "Year", ylab = "Records", main = "When the records were made",
     cex.main = 0.9)
abline(v = 2016.5, lty = 2)
text(2017.5, max(by_year), "satellite data\nstart in 2017", adj = c(0, 1), cex = 0.7)
dev.off()
cat("Pictures saved in figures/\n")
