#!/usr/bin/env Rscript
# Step 4 (optional). Rebuild the five ordinary map layers from open sources.
#
# You do not need to run this: the finished layers are in the repository as
# data/covariates_1km.tif. It is here so that you can see exactly where
# every layer comes from, and remake them for another region.
#
# CLOSE, NOT IDENTICAL
# The file in the repository was made earlier, from the same five sources,
# through Google Earth Engine. This script rebuilds it with no account. The
# two agree closely but not cell for cell (correlations of 0.997 to 1.000:
# the table is in this step's guide), because the two routes average fine
# pixels into 1 km cells in slightly different ways. If you run this script
# it REPLACES data/covariates_1km.tif, and the results of steps 4 to 7 will
# then shift a little from the ones in the guides.
#
# THE FIVE LAYERS (each a 1 km grid over the study area; none needs an account)
#   layer                  what it measures               open source (and who hosts it)
#   tree_cover_nearby_pct  tree cover within about 5 km   Copernicus Land Cover 2019 (Zenodo)
#   canopy_height_m        mean height of the vegetation  ETH Canopy Height 2020 (ETH Zurich)
#   ndvi                   greenness, 2019 to 2023 mean   MODIS MOD13Q1 (Planetary Computer)
#   remnant_cover_pct      percent remnant vegetation     Queensland Government map service
#   people_per_km2_log10   city to bush gradient          GHSL population 2020 (European Commission)
#
# HOW A FINE MAP BECOMES 1 KM CELLS
# Every source has smaller pixels than our grid (10 m to 250 m) and its own
# map projection. We copy each one onto small squares of 100 m that nest
# inside our cells, 10 x 10 to a cell, then average each block of 100.
#
# Packages needed:  install.packages(c("httr", "jsonlite", "terra"))
# Run it with:      Rscript 00_optional_make_map_layers.R
#   About 20 minutes on a fast connection, and 1.6 GB of downloads, nearly
#   all for the greenness layer. Downloads are kept in outputs/ and reused,
#   so if your connection drops, run it again and it carries on. A second
#   run takes about two minutes.
#   For another region, change the tile names in the canopy height,
#   greenness and people sections: each says how its tiles are named.
# Outputs:  ../data/covariates_1km.tif
#           figures/map_layers.png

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

study <- rast("../data/study_area_1km.tif")      # 1 inside the study area, 0 outside
for (folder in c("outputs", "figures")) dir.create(folder, showWarnings = FALSE)

# Tell each website who is asking. "who" is for requests made with httr.
# terra can also read part of a big file straight off the internet, when the
# address starts with /vsicurl/. The two settings give terra the same name,
# and stop it looking for extra files beside each one.
who <- user_agent("boobook-spatial-demo (teaching example)")
setGDALconfig("GDAL_HTTP_USERAGENT", "boobook-spatial-demo (teaching example)")
setGDALconfig("GDAL_DISABLE_READDIR_ON_OPEN", "EMPTY_DIR")

# The rectangle around the study area, with 5 km to spare on every side,
# and a helper that gives its corners in another map's projection.
study_box <- ext(trim(subst(study, 0, NA))) + 5000
box_in <- function(other_map) project(study_box, from = crs(study), to = crs(other_map))

# Average a finer map onto our 1 km grid. Each 100 m square takes the value
# of the fine pixel under its centre, then each block of 10 x 10 squares is
# averaged. Blank pixels (sea, for example) are left out of the average.
small_squares <- rast(study)                     # an empty copy of our grid ...
res(small_squares) <- 100                        # ... cut into 100 m squares
average_onto_grid <- function(fine_map) {
  on_small_squares <- project(fine_map, small_squares, method = "near")
  aggregate(on_small_squares, fact = 10, fun = "mean", na.rm = TRUE)
}

# ---- tree cover -------------------------------------------------------------------
# Copernicus Global Land Cover 2019 gives the percent of each 100 m pixel
# covered by trees. The world is one file of 5.6 GB; we read only our corner.
tree_file <- "outputs/tree_cover_100m.tif"
if (!file.exists(tree_file)) {
  world <- rast(paste0("/vsicurl/https://zenodo.org/records/3939050/files/PROBAV_LC100_",
                       "global_v3.0.1_2019-nrt_Tree-CoverFraction-layer_EPSG-4326.tif"))
  writeRaster(crop(world, box_in(world), snap = "out"), tree_file, datatype = "INT1U")
}
tree_cover <- average_onto_grid(rast(tree_file))
cat("Tree cover done\n")

# ---- canopy height ----------------------------------------------------------------
# ETH Global Canopy Height 2020, in metres, at 10 m. Its tiles are 3 degrees
# wide and named by their south-west corner (S27E150 starts at 27 S, 150 E).
# Each tile also holds coarser copies of itself, numbered from 0. Copy 2 has
# pixels of about 75 m: plenty for 1 km cells, and 10 MB instead of 350 MB.
eth <- paste0("/vsicurl/https://libdrive.ethz.ch/index.php/s/cO8or7iOe5dT2Rt/download",
              "?path=%2F3deg_cogs&files=ETH_GlobalCanopyHeight_10m_2020_")
height_tiles <- c("S27E150", "S27E153", "S30E150", "S30E153")
height_files <- paste0("outputs/canopy_height_75m_", height_tiles, ".tif")
for (i in which(!file.exists(height_files))) {
  coarser_copy <- rast(paste0(eth, height_tiles[i], "_Map.tif"), opts = "OVERVIEW_LEVEL=2")
  writeRaster(coarser_copy, height_files[i], datatype = "INT1U")
}
canopy_height <- average_onto_grid(vrt(height_files))    # vrt() joins the tiles
cat("Canopy height done\n")

# ---- greenness (NDVI) -------------------------------------------------------------
# MODIS MOD13Q1: one image every 16 days at 250 m, from NASA's Terra
# satellite. We average five years so that one wet or dry year does not
# dominate. NASA's own archive needs a login. Microsoft's Planetary Computer
# holds a copy that does not, with a catalogue we can search.
planetary <- "https://planetarycomputer.microsoft.com/api"
get_json <- function(address, ...)
  fromJSON(content(GET(address, who, timeout(300), ...), "text", encoding = "UTF-8"))
corners <- as.vector(project(study_box, from = crs(study), to = "EPSG:4326"))  # in degrees
found <- get_json(paste0(planetary, "/stac/v1/search"), query = list(
  collections = "modis-13Q1-061", limit = 1000,
  bbox = paste(corners[1], corners[3], corners[2], corners[4], sep = ","),
  datetime = "2019-01-01T00:00:00Z/2023-12-31T23:59:59Z"))$features
images <- data.frame(name = found$id, start = substr(found$properties$start_datetime, 1, 10),
                     address = found$assets[["250m_16_days_NDVI"]]$href)
# Keep the Terra satellite (names starting MOD; MYD is its twin, Aqua), the
# tile that holds our study area (MODIS tiles are about 1,100 km across; ours
# is h31v11) and images starting in 2019 or later. A few dates were processed
# twice. Names end with the processing time, so we sort them newest first
# and keep the first for each date.
images <- images[grepl("^MOD.*h31v11", images$name) & images$start >= "2019-01-01", ]
images <- images[order(images$name, decreasing = TRUE), ]
images <- images[!duplicated(images$start), ]
# Expect 23 images a year, 115 in all. When this was written the catalogue
# lacked one of them (18 February 2023), so it found 114.
cat("NDVI images to average:", nrow(images), "\n")
ndvi_files <- paste0("outputs/ndvi_", images$start, ".tif")
for (i in which(!file.exists(ndvi_files))) {
  # The files sit in cloud storage that wants a short-lived pass added to
  # each address. Anyone can ask for one: no account is needed.
  with_pass <- get_json(paste0(planetary, "/sas/v1/sign"),
                        query = list(href = images$address[i]))$href
  # raw = TRUE gives the whole numbers as stored, which are NDVI x 10,000.
  one_image <- rast(paste0("/vsicurl/", with_pass), raw = TRUE)
  writeRaster(crop(one_image, box_in(one_image), snap = "out"), ndvi_files[i],
              datatype = "INT2S")
  cat("  NDVI image starting", images$start[i], "saved\n")
}
# Average the images pixel by pixel, then turn the result back into NDVI.
ndvi <- average_onto_grid(mean(rast(ndvi_files), na.rm = TRUE) * 0.0001)
cat("Greenness done\n")

# ---- people -----------------------------------------------------------------------
# GHSL population 2020: the number of people in each 100 m pixel. It comes
# in zipped tiles 1,000 km across, named by row and column.
ghsl <- paste0("https://jeodpp.jrc.ec.europa.eu/ftp/jrc-opendata/GHSL/GHS_POP_GLOBE_R2023A/",
               "GHS_POP_E2020_GLOBE_R2023A_54009_100/V1-0/tiles/")
people_tiles <- paste0("GHS_POP_E2020_GLOBE_R2023A_54009_100_V1_0_",
                       c("R12_C32", "R12_C33", "R13_C32", "R13_C33"))
people_files <- paste0("outputs/", people_tiles, ".tif")
for (i in which(!file.exists(people_files))) {
  zip_file <- tempfile(fileext = ".zip")
  GET(paste0(ghsl, people_tiles[i], ".zip"), who, timeout(600), write_disk(zip_file))
  unzip(zip_file, files = paste0(people_tiles[i], ".tif"), exdir = "outputs")
}
# Here we add up instead of averaging. A 100 m square holds the people in
# one hectare, so the 100 squares in a cell add up to people per square
# kilometre. A cell that is blank all over is sea: nobody lives there.
on_small_squares <- project(vrt(people_files), small_squares, method = "near")
people <- subst(aggregate(on_small_squares, fact = 10, fun = "sum", na.rm = TRUE), NA, 0)
cat("People done\n")

# ---- remnant vegetation -----------------------------------------------------------
# Remnant vegetation is native vegetation that has never been cleared, or
# has grown back to near its original structure. The Queensland Herbarium
# maps it as polygons, which are 310 MB to download. A lighter way: ask the
# government's public map service to DRAW the layer as a picture with 100 m
# pixels. A drawn pixel is remnant, and a 1 km cell holds 10 x 10 pixels.
regional_ecosystems <- paste0("https://spatial-gis.information.qld.gov.au/arcgis/rest/",
                              "services/Biota/RegionalEcosystemMapping/MapServer")
# The service draws at most 4096 x 2048 pixels at a time, so we ask for the
# grid in pieces of 200 x 300 cells. Each row of "pieces" is one rectangle.
pieces <- getTileExtents(study, c(200, 300))
percent_drawn <- function(layer) {
  drawn_pieces <- list()
  for (i in seq_len(nrow(pieces))) {
    piece <- crop(study, ext(pieces[i, ]))       # the cells in this piece
    box <- as.vector(ext(piece))                 # xmin, xmax, ymin, ymax
    file <- sprintf("outputs/remnant_layer_%d_piece_%d.png", layer, i)
    for (attempt in 1:4) {
      if (file.exists(file)) break
      if (attempt > 1) Sys.sleep(20)             # wait a little before trying again
      reply <- try(GET(paste0(regional_ecosystems, "/export"), who, timeout(600),
                       write_disk(file), query = list(
        bbox = paste(box[1], box[3], box[2], box[4], sep = ","),
        bboxSR = 32756, imageSR = 32756,         # our map projection
        size = paste(ncol(piece) * 10, nrow(piece) * 10, sep = ","),
        layers = paste0("show:", layer), format = "png32", transparent = "true",
        dpi = 96, f = "image")), silent = TRUE)
      # Keep the file only if the service really sent a picture.
      if (inherits(reply, "try-error") || http_type(reply) != "image/png") unlink(file)
    }
    if (!file.exists(file)) stop("The Queensland map service did not answer. Try again later.")
    picture <- suppressWarnings(rast(file))      # 4 layers: red, green, blue, see-through
    stopifnot(dim(picture)[1:2] == dim(piece)[1:2] * 10)   # 10 x 10 pixels for every cell
    drawn <- picture[[4]] > 127                  # more than half solid = drawn
    ext(drawn) <- ext(piece)                     # put the picture on our grid
    crs(drawn) <- crs(study)
    drawn_pieces[[i]] <- 100 * aggregate(drawn, fact = 10, fun = "mean")
  }
  merge(sprc(drawn_pieces))                      # join the pieces back together
}
remnant <- percent_drawn(4)      # layer 4, "Landzone - remnant": drawn only where remnant
# Layer 3, "Landzone - preclear", is drawn wherever Queensland has mapping at
# all. A cell less than half mapped (New South Wales, the sea) is left blank.
mapped <- percent_drawn(3)
remnant[mapped < 50] <- NA
cat("Remnant vegetation done\n")

# ---- finish -----------------------------------------------------------------------
# Tree cover "nearby" is the average tree cover of the 11 x 11 block of cells
# centred on each cell (about 5 km in every direction). An owl's home range
# is larger than one cell, so the surroundings matter.
tree_cover_nearby <- focal(tree_cover, w = 11, fun = "mean", na.rm = TRUE)
# People per square km runs from 0 to thousands; its logarithm spreads it out.
layers <- c(tree_cover_nearby, canopy_height, ndvi, remnant, log10(1 + people))
names(layers) <- c("tree_cover_nearby_pct", "canopy_height_m", "ndvi",
                   "remnant_cover_pct", "people_per_km2_log10")
layers <- mask(layers, study, maskvalues = 0)    # blank outside the study area
writeRaster(layers, "../data/covariates_1km.tif", overwrite = TRUE,
            datatype = "FLT4S", gdal = "COMPRESS=DEFLATE")
cat("Saved ../data/covariates_1km.tif. Study cells with all five layers:",
    global(sum(layers), "notNA")[1, 1], "of", global(study, "sum")[1, 1], "\n")
print(round(global(layers, c("mean", "min", "max"), na.rm = TRUE), 2))

# A picture of the five layers, side by side.
png("figures/map_layers.png", width = 2400, height = 700, res = 140)
plot(layers, nr = 1, col = hcl.colors(50, "viridis"), axes = FALSE, mar = c(1, 1, 2, 5),
     main = c("Tree cover nearby (%)", "Canopy height (m)", "Greenness (NDVI)",
              "Remnant vegetation (%)", "People per square km (log scale)"))
invisible(dev.off())
