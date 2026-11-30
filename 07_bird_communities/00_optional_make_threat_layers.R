#!/usr/bin/env Rscript
# Step 7 (optional). Rebuild the three "threat" layers from public map services.
#
# You do not need to run this: the finished layers are in the repository as
# data/threat_layers_1km.tif. It is here so that you can see exactly where
# each layer comes from, and remake them for another place or another year.
#
# THE THREE LAYERS (each from 0 = no pressure to 1 = high)
#   development   land the South East Queensland Regional Plan 2023
#                 (ShapingSEQ) earmarks for growth: Urban Footprint and
#                 development areas count 1, Rural Living Area counts 0.5
#   fire          the number of years, 2016 to 2025, in which more than a
#                 quarter of the cell burnt, divided by 3 and capped at 1
#   unprotected   1 outside a protected area, 0 inside
#
# HOW A MAP SERVICE BECOMES NUMBERS
# Government map services will draw any of their layers as a picture, for
# any area you ask. We ask for a picture of our study grid with three small
# pixels for every 1 km cell, with nothing drawn but the layer we want.
# Then the share of a cell's small pixels that are coloured in is the share
# of the cell the layer covers.
#
# Packages needed:  install.packages(c("httr", "jsonlite", "terra"))
# Run it from this folder with:   Rscript 00_optional_make_threat_layers.R   (about 5 minutes)
# Output:   ../data/threat_layers_1km.tif
#
# Sources and licences are listed in ../data/README.md.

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

study <- rast("../data/study_area_1km.tif")
detail <- 3                 # small pixels per cell, each way (about 333 m)
dir.create("outputs", showWarnings = FALSE)

queensland <- "https://spatial-gis.information.qld.gov.au/arcgis/rest/services"
planning <- paste0(queensland, "/PlanningCadastre/StatePlanning/MapServer")
fire_scars <- paste0(queensland, "/Environment/FireScarMapping/MapServer")
protected_areas <- paste0("https://gis.environment.gov.au/gispubmap/rest/services/",
                          "ogc_services/CAPAD/FeatureServer/0/query")
who <- user_agent("boobook-spatial-demo (teaching example)")

# Ask a map service to draw one layer over our grid, and return the share of
# each 1 km cell that the layer covers. "only" is an optional filter, such
# as "category = 'Urban Footprint'".
share_covered <- function(service, layer, only = NULL) {
  box <- as.vector(ext(study))                    # xmin, xmax, ymin, ymax
  query <- list(
    bbox = paste(box[1], box[3], box[2], box[4], sep = ","),
    bboxSR = 32756, imageSR = 32756,              # our map projection
    size = paste(ncol(study) * detail, nrow(study) * detail, sep = ","),
    layers = paste0("show:", layer), format = "png32", transparent = "true", f = "image")
  if (!is.null(only)) {
    query$layerDefs <- toJSON(setNames(list(only), layer), auto_unbox = TRUE)
  }
  file <- tempfile(fileext = ".png")
  for (attempt in 1:4) {
    reply <- try(GET(paste0(service, "/export"), query = query, who, timeout(300),
                     write_disk(file, overwrite = TRUE)), silent = TRUE)
    if (!inherits(reply, "try-error") && status_code(reply) == 200) break
    Sys.sleep(10)
  }
  picture <- suppressWarnings(rast(file))         # 4 layers: red, green, blue, see-through
  if (ncol(picture) != ncol(study) * detail || nrow(picture) != nrow(study) * detail) {
    stop("The map service returned a picture of the wrong size for layer ", layer)
  }
  drawn <- picture[[4]] > 0                       # coloured in = not see-through
  ext(drawn) <- ext(study)                        # put the picture on our grid
  crs(drawn) <- crs(study)
  aggregate(drawn, fact = detail, fun = "mean")   # share of each 1 km cell
}

# ---- development ----------------------------------------------------------------
# Layer 140 is "regional land use category". Look up what its categories
# are called, so that we do not have to guess the spelling.
layer_info <- fromJSON(content(GET(paste0(planning, "/140"), query = list(f = "json"), who),
                               "text", encoding = "UTF-8"))
category_field <- grep("rluc", layer_info$fields$name, ignore.case = TRUE, value = TRUE)[1]
listed <- fromJSON(content(GET(paste0(planning, "/140/query"), who, query = list(
  where = "1=1", outFields = category_field, returnDistinctValues = "true",
  returnGeometry = "false", f = "json")), "text", encoding = "UTF-8"))
categories <- unique(listed$features$attributes[[category_field]])
cat("Land use categories:", paste(categories, collapse = "; "), "\n")
urban_name <- grep("urban", categories, ignore.case = TRUE, value = TRUE)[1]
rural_living_name <- grep("rural living", categories, ignore.case = TRUE, value = TRUE)[1]

urban <- share_covered(planning, 140, sprintf("%s = '%s'", category_field, urban_name))
rural_living <- share_covered(planning, 140,
                              sprintf("%s = '%s'", category_field, rural_living_name))
development_areas <- share_covered(planning, 105)      # layer 105: SEQ development areas
development <- clamp(max(urban, development_areas) + 0.5 * rural_living, 0, 1)
cat("Development layer done\n")

# ---- fire -----------------------------------------------------------------------
# One layer per year; the service numbers them so that layer = year - 1986.
years_burnt <- study * 0                       # a map of zeros to count into
for (year in 2016:2025) {
  burnt <- share_covered(fire_scars, year - 1986) > 0.25
  years_burnt <- years_burnt + burnt
  cat("  fire", year, ": cells burnt", sum(values(burnt), na.rm = TRUE), "\n")
}
fire <- clamp(years_burnt / 3, 0, 1)

# ---- protected areas ----------------------------------------------------------------
# Here we download the outlines themselves, then mark the 1 km cells whose
# centre falls inside one.
outlines_file <- "outputs/protected_areas.geojson"
invisible(GET(protected_areas, who, timeout(600),
              write_disk(outlines_file, overwrite = TRUE),
              query = list(where = "1=1", geometry = "150.3,-29.2,153.7,-24.3",
                           geometryType = "esriGeometryEnvelope", inSR = 4326,
                           spatialRel = "esriSpatialRelIntersects",
                           outFields = "NAME,TYPE,IUCN", geometryPrecision = 5,
                           outSR = 4326, f = "geojson")))
outlines <- project(makeValid(vect(outlines_file)), crs(study))
cat("Protected areas downloaded:", nrow(outlines), "\n")
inside_one <- rasterize(outlines, study, field = 1, background = 0)
unprotected <- 1 - inside_one

# ---- save -------------------------------------------------------------------------
layers <- c(development, fire, unprotected)
names(layers) <- c("development", "fire", "unprotected")
layers <- mask(layers, study, maskvalues = 0)          # blank outside the study area
writeRaster(layers, "../data/threat_layers_1km.tif", overwrite = TRUE,
            datatype = "FLT4S", gdal = "COMPRESS=DEFLATE")
cat("Saved ../data/threat_layers_1km.tif. Average of each layer over the study area:\n")
print(round(global(layers, "mean", na.rm = TRUE), 3))
