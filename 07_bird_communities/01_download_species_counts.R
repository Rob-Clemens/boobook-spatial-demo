#!/usr/bin/env Rscript
# Step 7a. Count the records of each species in every 1 km cell.
#
# THE SPECIES
# Maron et al. (2026) sorted Australia's land birds into communities, and
# for each community listed the five species that most set it apart. Three
# of those communities occur in south-east Queensland. This step uses their
# 15 species, plus the Noisy Miner, an aggressive honeyeater that drives
# small birds out of woodland. The list is in species.csv: edit it to try
# other species.
#
# WHAT THIS SCRIPT DOES
# For every species, and for all birds together, it asks the Atlas of Living
# Australia how many records there are at each latitude and longitude
# rounded to 0.01 degree (about 1 km). The Atlas calls this its "facets"
# service (step 3b uses it too). We then add the counts up in our own 1 km
# cells.
#
# We never download the records themselves, only counts, so this is quick
# even for a species with tens of thousands of records.
#
# Packages needed:  install.packages(c("httr", "jsonlite", "terra"))
# Run it from this folder with:   Rscript 01_download_species_counts.R
#   (about 3 minutes)
# Output:   outputs/records_per_cell.csv
#           one row per 1 km cell with any bird record; one column per species

library(httr)
library(jsonlite)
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

# ---- settings -----------------------------------------------------------------
lat_range <- c(-29.2, -24.3)          # study area: south-east Queensland
lon_range <- c(150.3, 153.7)
first_year <- 2015                    # recent records only
max_uncertainty_m <- 500              # located to 500 m or better
dir.create("outputs", showWarnings = FALSE)

species <- read.csv("species.csv")
ala_facets <- "https://biocache-ws.ala.org.au/ws/occurrences/facets"
page_size <- 20000

# ---- one download ---------------------------------------------------------------
# Returns a table of points (lat, lon) and the number of records at each.
counts_at_points <- function(scientific_name) {
  filters <- c(
    sprintf("latitude:[%s TO %s]", lat_range[1], lat_range[2]),
    sprintf("longitude:[%s TO %s]", lon_range[1], lon_range[2]),
    sprintf("coordinate_uncertainty:[0 TO %s]", max_uncertainty_m),
    sprintf("year:[%s TO *]", first_year))
  pages <- list()
  offset <- 0
  repeat {
    query <- c(list(q = sprintf('taxa:"%s"', scientific_name)),
               setNames(as.list(filters), rep("fq", length(filters))),
               list(facets = "point-0.01", flimit = page_size, foffset = offset))
    results <- NULL
    for (attempt in 1:5) {
      reply <- try(GET(ala_facets, query = query, timeout(300), accept_json(),
                       user_agent("boobook-spatial-demo (teaching example)")),
                   silent = TRUE)
      if (!inherits(reply, "try-error") && status_code(reply) == 200) {
        answer <- fromJSON(content(reply, "text", encoding = "UTF-8"))
        results <- if (length(answer)) answer$fieldResult[[1]] else data.frame()
        break
      }
      Sys.sleep(10 * attempt)
    }
    if (is.null(results)) stop("The ALA did not answer after five tries.")
    if (nrow(results)) pages[[length(pages) + 1]] <- results[, c("label", "count")]
    if (nrow(results) < page_size) break
    offset <- offset + page_size
  }
  found <- do.call(rbind, pages)
  # the label is "lat,lon"; split it into two numbers
  parts <- strsplit(found$label, ",")
  is_point <- lengths(parts) == 2
  out <- data.frame(
    lat = suppressWarnings(as.numeric(vapply(parts[is_point], `[`, "", 1))),
    lon = suppressWarnings(as.numeric(vapply(parts[is_point], `[`, "", 2))),
    n = found$count[is_point])
  out[complete.cases(out), ]
}

# ---- add the counts up in our 1 km cells ---------------------------------------
study <- rast("../data/study_area_1km.tif")
inside <- values(study)[, 1] == 1
per_cell <- function(points) {
  xy <- crds(project(vect(points, geom = c("lon", "lat"), crs = "EPSG:4326"), crs(study)))
  cell <- cellFromXY(study, xy)
  keep <- !is.na(cell) & inside[cell]
  totals <- tapply(points$n[keep], cell[keep], sum)
  counts <- numeric(ncell(study))                # one number per cell, all 0
  counts[as.integer(names(totals))] <- totals
  counts
}

cat("All birds (this is our measure of survey effort)\n")
table_of_counts <- data.frame(all_birds = per_cell(counts_at_points("Aves")))
for (i in seq_len(nrow(species))) {
  points <- counts_at_points(species$scientific_name[i])
  table_of_counts[[species$key[i]]] <- per_cell(points)
  cat(sprintf("  %-26s %6d records at %5d points\n", species$common_name[i],
              sum(points$n), nrow(points)))
}
table_of_counts <- cbind(cell = seq_len(ncell(study)), table_of_counts)
table_of_counts <- table_of_counts[table_of_counts$all_birds > 0, ]   # cells with records
write.csv(table_of_counts, "outputs/records_per_cell.csv", row.names = FALSE)
cat("\nSaved outputs/records_per_cell.csv:", nrow(table_of_counts),
    "cells with at least one bird record,", sum(table_of_counts$all_birds),
    "bird records in all\n")
