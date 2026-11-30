#!/usr/bin/env Rscript
# Step 3b. Map where people look for birds (survey effort).
#
# WHY WE NEED THIS
# Records follow people. Step 1 showed Boobook records crowding around
# towns. If we ignore that, a habitat model learns "owls like suburbs", when
# the truth is "birdwatchers live in suburbs".
#
# One simple fix: measure how much birdwatching happens in each place, and
# give that to the model as an extra variable. The model can then separate
# "lots of records here because lots of people look here" from "lots of
# records here because the habitat is good". When we draw the final map we
# hold effort constant everywhere, so the map shows habitat, not observers.
#
# HOW WE MEASURE EFFORT
# We count ALL bird records (any species) in each 1 km cell since 2015, from
# the Atlas of Living Australia. Many bird records = many visits by observers.
#
# The Atlas has a handy service called "facets" that returns counts of
# records at each latitude and longitude rounded to 0.01 degree (about
# 1 km), so hundreds of thousands of records come back as one small table.
#
# Packages needed:  install.packages(c("httr", "jsonlite", "terra"))
# Run it from this folder with:   Rscript 02_make_effort_layer.R   (about a minute)
# Outputs:  ../data/effort_bird_records_1km.tif
#           figures/survey_effort.png

library(httr)
library(jsonlite)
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
lat_range <- c(-29.2, -24.3)
lon_range <- c(150.3, 153.7)
first_year <- 2015
max_uncertainty_m <- 500
dir.create("figures", showWarnings = FALSE)

ala_facets <- "https://biocache-ws.ala.org.au/ws/occurrences/facets"
page_size <- 20000

# ---- download -----------------------------------------------------------------
filters <- c(
  sprintf("latitude:[%s TO %s]", lat_range[1], lat_range[2]),
  sprintf("longitude:[%s TO %s]", lon_range[1], lon_range[2]),
  sprintf("coordinate_uncertainty:[0 TO %s]", max_uncertainty_m),
  sprintf("year:[%s TO *]", first_year))

pages <- list()
offset <- 0
repeat {
  query <- c(list(q = 'taxa:"Aves"'),                    # Aves = all birds
             setNames(as.list(filters), rep("fq", length(filters))),
             list(facets = "point-0.01",                 # count per 0.01 degree point
                  flimit = page_size, foffset = offset))
  results <- NULL
  for (attempt in 1:5) {
    reply <- try(GET(ala_facets, query = query, timeout(300), accept_json(),
                     user_agent("boobook-spatial-demo (teaching example)")),
                 silent = TRUE)
    if (!inherits(reply, "try-error") && status_code(reply) == 200) {
      answer <- fromJSON(content(reply, "text", encoding = "UTF-8"))
      # the reply holds one table of results: a label ("lat,lon") and a count
      results <- if (length(answer)) answer$fieldResult[[1]] else data.frame()
      break
    }
    cat("  request failed; trying again\n")
    Sys.sleep(10 * attempt)
  }
  if (is.null(results)) stop("The ALA did not answer after five tries.")
  if (nrow(results)) pages[[length(pages) + 1]] <- results[, c("label", "count")]
  cat(" ", sum(vapply(pages, nrow, 1L)), "points so far\n")
  if (nrow(results) < page_size) break
  offset <- offset + page_size
}
counts <- do.call(rbind, pages)
# split the label "lat,lon" into two numbers; drop labels that are not points
parts <- strsplit(counts$label, ",")
is_point <- lengths(parts) == 2
lat <- suppressWarnings(as.numeric(vapply(parts[is_point], `[`, "", 1)))
lon <- suppressWarnings(as.numeric(vapply(parts[is_point], `[`, "", 2)))
n <- counts$count[is_point]
ok <- !is.na(lat) & !is.na(lon)
lat <- lat[ok]; lon <- lon[ok]; n <- n[ok]
cat("Bird records since", first_year, ":", format(sum(n), big.mark = ","), "at",
    format(length(n), big.mark = ","), "points\n")

# ---- put the counts on our 1 km grid -----------------------------------------------
study <- rast("../data/study_area_1km.tif")
xy <- crds(project(vect(cbind(lon, lat), crs = "EPSG:4326"), crs(study)))
cell <- cellFromXY(study, xy)             # which grid cell holds each point
on_grid <- !is.na(cell)
per_cell <- tapply(n[on_grid], cell[on_grid], sum)     # add up records per cell
records <- rast(study)                    # an empty copy of the grid
values(records) <- 0
records[as.numeric(names(per_cell))] <- as.numeric(per_cell)

# The 0.01 degree points do not line up exactly with our 1 km cells, so some
# cells get two points and their neighbours none. Averaging each cell with
# its eight neighbours smooths that out. Think of the result as "records
# within about 1.5 km".
smoothed <- focal(records, w = 3, fun = "mean", fillvalue = 0)
smoothed <- mask(smoothed, study, maskvalues = 0)      # blank outside the area
names(smoothed) <- "bird_records_nearby"
writeRaster(smoothed, "../data/effort_bird_records_1km.tif", overwrite = TRUE,
            gdal = "COMPRESS=DEFLATE")
cat("Saved ../data/effort_bird_records_1km.tif\n")

inside <- values(study)[, 1] == 1
in_cells <- sort(values(records)[inside, 1], decreasing = TRUE)
cat(sprintf(paste0("Cells with no bird records nearby: %.0f%% of the study area. ",
                   "Half of all records fall in the busiest %.1f%% of cells.\n"),
            100 * mean(values(smoothed)[inside, 1] == 0),
            100 * mean(cumsum(in_cells) <= 0.5 * sum(in_cells))))

# ---- picture --------------------------------------------------------------------
# Shown on a log scale: each step of shading is ten times more records.
png("figures/survey_effort.png", width = 800, height = 1000, res = 150)
plot(log10(1 + smoothed), col = hcl.colors(50, "inferno"), axes = FALSE,
     main = paste("Survey effort: bird records per 1 km cell since", first_year),
     cex.main = 0.8,
     plg = list(at = 0:4, labels = c("0", "10", "100", "1,000", "10,000")))
dev.off()
cat("Picture saved in figures/\n")
