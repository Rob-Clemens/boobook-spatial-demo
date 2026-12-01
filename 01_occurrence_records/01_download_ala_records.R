#!/usr/bin/env Rscript
# Step 1a. Download Southern Boobook records from the Atlas of Living Australia.
#
# WHAT THIS SCRIPT DOES
# It asks the Atlas of Living Australia (ALA) for every Southern Boobook
# record inside our study area whose location is known to within 500 m, and
# saves them as a table (one row per record).
#
# Why 500 m? We are going to look up satellite data at each record's
# location. A record that is only known to the nearest 10 km would be
# matched to the wrong forest, so we leave those out at the start.
#
# Records whose licence does not allow changed versions to be shared are
# left out before the table is saved (see "licences" below).
#
# You do not need an account for this step, only an internet connection.
# It takes about two minutes.
#
# Packages needed:  install.packages(c("httr", "jsonlite"))
# Run it from this folder with:   Rscript 01_download_ala_records.R
# Output:   outputs/boobook_ala_raw.csv

library(httr)       # talks to web services
library(jsonlite)   # reads their replies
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

# ---- settings: change these to try another species or another area ---------
species <- "Ninox boobook"            # scientific name, as the ALA spells it
lat_range <- c(-29.2, -24.3)          # study area: south-east Queensland
lon_range <- c(150.3, 153.7)
max_uncertainty_m <- 500              # keep records located to 500 m or better

# The ALA's public search service. "biocache" is the name of its record store.
ala_search <- "https://biocache-ws.ala.org.au/ws/occurrences/search"
page_size <- 100                      # records per request
search_limit <- 5000                  # this search service stops at 5,000
dir.create("outputs", showWarnings = FALSE)

# ---- download ---------------------------------------------------------------
filters <- c(
  sprintf("latitude:[%s TO %s]", lat_range[1], lat_range[2]),
  sprintf("longitude:[%s TO %s]", lon_range[1], lon_range[2]),
  sprintf("coordinate_uncertainty:[0 TO %s]", max_uncertainty_m))

# A record does not always carry every field. This returns the field if it
# is there and a column of blanks (NA) if it is not.
field <- function(table, name) {
  if (name %in% names(table)) table[[name]] else rep(NA, nrow(table))
}

pages <- list()
start <- 0
repeat {
  # IMPORTANT: "sort" and "dir" fix the order of the records. Without a
  # fixed order the service can repeat some records and skip others between
  # pages. We found that out the hard way.
  query <- c(list(q = sprintf('taxa:"%s"', species)),
             setNames(as.list(filters), rep("fq", length(filters))),
             list(pageSize = page_size, startIndex = start, sort = "id", dir = "asc"))
  page <- NULL
  for (attempt in 1:5) {
    reply <- try(GET(ala_search, query = query, timeout(120),
                     # it is good manners to say who is calling;
                     # do not put personal details here
                     user_agent("boobook-spatial-demo (teaching example)")),
                 silent = TRUE)
    if (!inherits(reply, "try-error") && status_code(reply) == 200) {
      page <- fromJSON(content(reply, "text", encoding = "UTF-8"))
      break
    }
    cat("  request at record", start, "failed; trying again in 30 seconds\n")
    Sys.sleep(30)
  }
  if (is.null(page)) stop("The ALA did not answer after five tries. Try again later.")
  total <- page$totalRecords
  found <- page$occurrences
  if (is.null(found) || length(found) == 0 || nrow(found) == 0) break
  pages[[length(pages) + 1]] <- data.frame(
    record_id = field(found, "uuid"),
    lat = field(found, "decimalLatitude"),
    lon = field(found, "decimalLongitude"),
    # eventDate arrives as milliseconds since 1970; we tidy it below
    event_ms = field(found, "eventDate"),
    year = field(found, "year"),
    uncertainty_m = field(found, "coordinateUncertaintyInMeters"),
    data_resource = field(found, "dataResourceName"),
    basis_of_record = field(found, "basisOfRecord"),
    licence = field(found, "license"))
  start <- start + page_size
  if (start %% 1000 == 0) cat(" ", start, "of", total, "records so far\n")
  if (start >= total || start >= search_limit) break
  Sys.sleep(1.5)                      # be gentle with a shared public service
}
records <- do.call(rbind, pages)
records$date <- as.Date(as.POSIXct(as.numeric(records$event_ms) / 1000,
                                   origin = "1970-01-01", tz = "UTC"))

# ---- licences that do not allow changed versions --------------------------------
# Every record keeps the licence its supplier chose. A few use a
# "NoDerivatives" licence (its name contains ND), which lets you pass a
# record on only as it is. The tables built from these records are changed
# versions (trimmed, and joined to satellite data), so we leave those
# records out before anything is saved.
all_downloaded <- nrow(records)
no_changes_allowed <- grepl("ND", records$licence, fixed = TRUE)
records <- records[!no_changes_allowed, ]
write.csv(records, "outputs/boobook_ala_raw.csv", row.names = FALSE)

# ---- report -------------------------------------------------------------------
cat("\nDownloaded", all_downloaded, "of", total, "records.\n")
cat("Left out", sum(no_changes_allowed),
    "whose licence does not allow changed versions (ND).\n")
cat("Saved", nrow(records), "records to outputs/boobook_ala_raw.csv\n")
if (total > search_limit) {
  cat("NOTE: the search stops at", search_limit, "records, so", total - search_limit,
      "were not downloaded. For a species with more records, use the ALA's\n",
      "offline download (it emails you a file with a DOI you can cite).\n")
}
cat("\nWhere the records come from:\n")
print(head(sort(table(records$data_resource), decreasing = TRUE), 10))
cat("\nLicences on the records (each record keeps its own licence):\n")
print(sort(table(records$licence, useNA = "ifany"), decreasing = TRUE))
