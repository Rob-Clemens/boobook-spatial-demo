#!/usr/bin/env Rscript
# Step 4a. Turn public records into "night surveys" with zeros.
#
# THE PROBLEM
# An occupancy model needs to know where people looked and found NOTHING,
# not only where they found the species. Public records rarely say that:
# nobody submits "I did not see a Boobook".
#
# THE WORKAROUND: PSEUDO ZEROS
# If someone recorded a night bird (a Boobook, a Barking Owl, an
# Owlet-nightjar) in a 1 km cell in a given week, somebody was out there at
# night, looking and listening. That cell and week is a "night survey". If
# none of its records is a Boobook, we treat it as a survey that missed, or
# had no, Boobook: a zero.
#
#     night survey  = a 1 km cell and week with at least one night-bird record
#     detected  = 1   if any of those records is a Southern Boobook
#     detected  = 0   otherwise (the pseudo zero)
#
# A KNOWN FLAW
# The Boobook is itself one of the night birds. So a week in which the only
# night bird recorded was a Boobook is a night survey only BECAUSE the
# Boobook was found: it could never have been a zero. Most night surveys
# with a Boobook are like that, which makes detection look much better than
# it is. The guide says how many, and what a stricter rule would keep. The
# column n_species lets you apply the stricter rule yourself.
#
# Packages needed:  install.packages(c("httr", "jsonlite", "terra"))
# Run it from this folder with:   Rscript 01_make_night_survey_table.R
#   (about five minutes)
# Output:   outputs/night_survey_cell_weeks.csv

library(httr)
library(jsonlite)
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

# ---- settings -----------------------------------------------------------------
target <- "Ninox boobook"
# Birds that are active at night. A record of any of them tells us somebody
# was observing at night.
night_birds <- c(
  "Southern Boobook" = "Ninox boobook",
  "Barking Owl" = "Ninox connivens",
  "Sooty Owl" = "Tyto tenebricosa",
  "Masked Owl" = "Tyto novaehollandiae",
  "Tawny Frogmouth" = "Podargus strigoides",
  "Marbled Frogmouth" = "Podargus ocellatus",
  "Australian Owlet-nightjar" = "Aegotheles cristatus",
  "White-throated Nightjar" = "Eurostopodus mystacalis")
# Tawny Frogmouths are often seen by day at a roost, and once a roost is
# known they are recorded on every daytime visit. So their records only
# count as evidence of a NIGHT visit when the record carries a time of day
# that is clearly after dark.
need_a_night_time <- "Podargus strigoides"
night_starts <- 19            # 7 pm
night_ends <- 5               # 5 am

first_year <- 2019            # use recent years only: the model assumes a cell
                              # is either occupied or not for the whole period
last_year <- as.integer(format(Sys.Date(), "%Y"))
lat_range <- c(-29.2, -24.3)
lon_range <- c(150.3, 153.7)
max_uncertainty_m <- 500
dir.create("outputs", showWarnings = FALSE)

ala_search <- "https://biocache-ws.ala.org.au/ws/occurrences/search"

# All records of one species in one year (step 1 explains the details).
download <- function(scientific_name, year) {
  filters <- c(
    sprintf("latitude:[%s TO %s]", lat_range[1], lat_range[2]),
    sprintf("longitude:[%s TO %s]", lon_range[1], lon_range[2]),
    sprintf("coordinate_uncertainty:[0 TO %s]", max_uncertainty_m),
    sprintf("year:[%s TO %s]", year, year))
  pages <- list()
  start <- 0
  repeat {
    query <- c(list(q = sprintf('taxa:"%s"', scientific_name)),
               setNames(as.list(filters), rep("fq", length(filters))),
               list(pageSize = 100, startIndex = start, sort = "id", dir = "asc"))
    page <- NULL
    for (attempt in 1:5) {
      reply <- try(GET(ala_search, query = query, timeout(120),
                       user_agent("boobook-spatial-demo (teaching example)")),
                   silent = TRUE)
      if (!inherits(reply, "try-error") && status_code(reply) == 200) {
        page <- fromJSON(content(reply, "text", encoding = "UTF-8"))
        break
      }
      Sys.sleep(20)
    }
    if (is.null(page)) stop("The ALA did not answer after five tries.")
    found <- page$occurrences
    if (is.data.frame(found) && nrow(found) > 0 &&
        all(c("decimalLatitude", "decimalLongitude", "eventDate") %in% names(found))) {
      pages[[length(pages) + 1]] <- data.frame(
        lat = found$decimalLatitude, lon = found$decimalLongitude,
        event_ms = found$eventDate)
    }
    start <- start + 100
    if (start >= page$totalRecords || start >= 5000) {
      # The search stops at 5,000 records. Asking one year at a time keeps
      # every request under that limit.
      if (page$totalRecords > 5000) {
        cat("    WARNING:", scientific_name, year,
            "has more than 5,000 records; some are missing\n")
      }
      break
    }
    Sys.sleep(0.5)                      # be gentle with a shared public service
  }
  do.call(rbind, pages)
}

# ---- download -----------------------------------------------------------------
all_species <- list()
for (common in names(night_birds)) {
  scientific <- night_birds[[common]]
  one_species <- do.call(rbind, lapply(first_year:last_year,
                                       function(year) download(scientific, year)))
  one_species <- one_species[complete.cases(one_species), ]
  one_species$species <- scientific
  all_species[[common]] <- one_species
  cat(" ", common, ":", nrow(one_species), "records since", first_year, "\n")
}
records <- do.call(rbind, all_species)

# ---- time of day ----------------------------------------------------------------
# The Atlas gives each record's date as a count of milliseconds. Most
# records have a date only, which shows up as exactly midnight. Some (mainly
# iNaturalist photos) also carry the time of day.
# CHECK YOUR ASSUMPTIONS: is that time local, or shifted to another time
# zone? We looked at the pattern: read as local clock time, almost no
# records fall between 11 pm and 6 am, which is what you expect from people.
# Shifted by ten hours, almost none would fall in the middle of the day,
# which makes no sense. So we read it as local time.
ms_in_a_day <- 24 * 60 * 60 * 1000
ms_into_day <- records$event_ms %% ms_in_a_day
has_time <- ms_into_day != 0
hour <- ms_into_day / (60 * 60 * 1000)
at_night <- has_time & (hour >= night_starts | hour < night_ends)
needs_time <- records$species %in% need_a_night_time
cat("\nRecords of day-roosting night birds:", sum(needs_time),
    "; with a time of day:", sum(needs_time & has_time),
    "; kept because the time is after dark:", sum(needs_time & at_night), "\n")
records <- records[!needs_time | at_night, ]

# ---- cell and week ----------------------------------------------------------------
study <- rast("../data/study_area_1km.tif")
xy <- crds(project(vect(records, geom = c("lon", "lat"), crs = "EPSG:4326"), crs(study)))
# One number for each 1 km cell. terra counts cells from the top-left corner,
# along each row in turn, starting at 1.
records$cell <- cellFromXY(study, xy)
in_area <- !is.na(records$cell) & extract(study, xy)[, 1] %in% 1
records <- records[in_area, ]
records$date <- as.Date(as.POSIXct(records$event_ms / 1000, origin = "1970-01-01", tz = "UTC"))
# ISO weeks run Monday to Sunday. "%G" is the year the week belongs to, which
# can differ from the calendar year in the first days of January.
records$iso_year <- as.integer(format(records$date, "%G"))
records$iso_week <- as.integer(format(records$date, "%V"))
records$is_target <- records$species == target

# ---- the table ----------------------------------------------------------------------
# One row for every cell and week that has at least one night-bird record.
groups <- split(records, list(records$cell, records$iso_year, records$iso_week), drop = TRUE)
surveys <- do.call(rbind, lapply(groups, function(group) {
  data.frame(
    cell = group$cell[1], iso_year = group$iso_year[1], iso_week = group$iso_week[1],
    n_records = nrow(group),                       # night-bird records that week
    n_days = length(unique(group$date)),           # on how many different days
    n_species = length(unique(group$species)),
    boobook_detected = as.integer(any(group$is_target)))
}))
surveys <- surveys[order(surveys$cell, surveys$iso_year, surveys$iso_week), ]
# where the cell is (its centre), in degrees, for mapping later
centre <- vect(xyFromCell(study, surveys$cell), crs = crs(study))
centre_lonlat <- crds(project(centre, "EPSG:4326"))
surveys$cell_lon <- round(centre_lonlat[, 1], 5)
surveys$cell_lat <- round(centre_lonlat[, 2], 5)
write.csv(surveys, "outputs/night_survey_cell_weeks.csv", row.names = FALSE)

weeks_per_cell <- table(surveys$cell)
found_in_cell <- tapply(surveys$boobook_detected, surveys$cell, max)
cat("\nNight surveys (cell-weeks):", nrow(surveys), "in", length(weeks_per_cell), "cells\n")
cat("  with a Boobook:", sum(surveys$boobook_detected), "; pseudo zeros:",
    sum(surveys$boobook_detected == 0), "\n")
cat("  cells with a Boobook in at least one week:", sum(found_in_cell), "\n")
cat("  cells surveyed in 2 or more weeks:", sum(weeks_per_cell >= 2),
    "(repeat visits are what let the model estimate missed detections)\n")
cat("Saved to outputs/night_survey_cell_weeks.csv\n")
