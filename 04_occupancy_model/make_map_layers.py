#!/usr/bin/env python3
"""Step 4 (optional). Rebuild the five ordinary map layers from open sources.

You do not need to run this: the finished layers are in the repository as
data/covariates_1km.tif. It is here so that you can see exactly where every
layer comes from, and remake them for another region.

The occupancy model in this step uses five "ordinary" map layers alongside
the AlphaEarth habitat map. Each is a 1 km grid over the study area.

  layer                    what it measures                 open source
  -----------------------  -------------------------------  -----------------
  tree_cover_nearby_pct    tree cover within about 5 km     Copernicus Global
                                                            Land Cover 2019
  canopy_height_m          mean height of the vegetation    ETH Global Canopy
                                                            Height 2020
  ndvi                     greenness, 2019 to 2023 average  MODIS MOD13Q1
  remnant_cover_pct        share of the cell that is        Queensland
                           remnant native vegetation        Government
  people_per_km2_log10     city to bush gradient            GHSL population 2020

Four come from Google Earth Engine (see step 2 for how to connect). The
fifth, remnant vegetation, is Queensland Government mapping, read from the
government's public map service.

Why is this script in Python when the rest of this step is in R? Because it
reads from Google Earth Engine, whose own tools are for Python and JavaScript.

Packages needed:  pip install earthengine-api numpy rasterio matplotlib
                              requests scipy pillow
Run it with:   python make_map_layers.py        (about ten minutes)
Outputs:       ../data/covariates_1km.tif
               figures/map_layers.png
"""
import io
import os
import sys
import time
import urllib.request

import ee
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import rasterio
import requests
from PIL import Image
from scipy.ndimage import uniform_filter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "02_alphaearth", "python"))
from ee_helpers import start_earth_engine

STUDY_AREA = os.path.join(HERE, "..", "data", "study_area_1km.tif")
OUT_TIF = os.path.join(HERE, "..", "data", "covariates_1km.tif")
TMP_DIR = os.path.join(HERE, "outputs")
FIG_DIR = os.path.join(HERE, "figures")
os.makedirs(TMP_DIR, exist_ok=True)
os.makedirs(FIG_DIR, exist_ok=True)

with rasterio.open(STUDY_AREA) as src:
    inside = src.read(1) == 1
    profile, bounds, t = src.profile, src.bounds, src.transform
n_rows, n_cols = inside.shape
grid_transform = [t.a, 0, t.c, 0, t.e, t.f]     # where our 1 km pixels sit

# ================================================================ Earth Engine
start_earth_engine()
grid_rectangle = ee.Geometry.Rectangle(
    [bounds.left + 1, bounds.bottom + 1, bounds.right - 1, bounds.top - 1],
    proj="EPSG:32756", geodesic=False)


def average_onto_grid(image):
    """Average a finer image up to our 1 km grid, properly.

    If you simply ask Earth Engine for a coarse version of a fine image, it
    may pick one fine pixel to stand for the whole cell. reduceResolution
    with a mean takes the average of ALL the fine pixels in each cell.
    It can combine up to about a thousand fine pixels per cell here, which
    is why the layers below start from 100 m or 250 m data: a 1 km cell
    holds 100 pixels of 100 m, but 10,000 pixels of 10 m. (We tried a 10 m
    land cover map first; Earth Engine refused the request as too large.)
    """
    return (image.reduceResolution(ee.Reducer.mean(), maxPixels=1024)
            .reproject(crs="EPSG:32756", crsTransform=grid_transform))


def download(image, name):
    """Fetch a 1 km layer that sits exactly on our grid (see step 3e)."""
    path = os.path.join(TMP_DIR, f"layer_{name}.tif")
    url = image.unmask(-9999).toFloat().getDownloadURL({
        "region": grid_rectangle, "crs": "EPSG:32756",
        "crs_transform": grid_transform, "format": "GEO_TIFF"})
    urllib.request.urlretrieve(url, path)
    with rasterio.open(path) as src:
        data = src.read(1).astype("float32")
    if data.shape != inside.shape:
        sys.exit(f"{name}: got {data.shape}, expected {inside.shape}")
    data[data == -9999] = np.nan
    print(f"  {name}: downloaded")
    return data


print("Earth Engine layers")
# --- tree cover: Copernicus Global Land Cover 2019. Its "tree-coverfraction"
# band gives the percent of each 100 m pixel covered by trees.
tree_image = (ee.Image("COPERNICUS/Landcover/100m/Proba-V-C3/Global/2019")
              .select("tree-coverfraction"))
tree_cover = download(average_onto_grid(tree_image), "tree_cover_pct")

# --- canopy height: ETH Global Canopy Height 2020, in metres. The data are
# at 10 m. Asking for them at 100 m first makes Earth Engine use its stored
# 100 m averages, and from there we average up to 1 km.
height_image = (ee.Image("users/nlang/ETH_GlobalCanopyHeight_2020_10m_v1")
                .reproject(crs="EPSG:32756", scale=100))
canopy_height = download(average_onto_grid(height_image), "canopy_height_m")

# --- greenness: MODIS NDVI, one image every 16 days at 250 m. Average five
# years so that one wet or dry year does not dominate. Stored values are
# NDVI x 10,000.
modis = ee.ImageCollection("MODIS/061/MOD13Q1").select("NDVI")
ndvi_image = (modis.filterDate("2019-01-01", "2024-01-01").mean()
              .multiply(0.0001)
              .setDefaultProjection(modis.first().projection()))
ndvi = download(average_onto_grid(ndvi_image), "ndvi")

# --- people: GHSL population 2020, people in each 100 m cell. The mean of
# those cells x 100 is people per square kilometre.
people_image = (ee.Image("JRC/GHSL/P2023A/GHS_POP/2020")
                .select("population_count").unmask(0).max(0))
people = download(average_onto_grid(people_image).multiply(100),
                  "people_per_km2")

# ================================================================ Queensland
# Remnant vegetation: native vegetation that has never been cleared, or has
# grown back to near its original structure. The Queensland Herbarium maps
# it as polygons (regional ecosystem mapping, version 13.1, remnant 2021).
#
# We need "what percent of each 1 km cell is remnant". Downloading the
# polygons is 310 MB. A lighter way: ask the government's public map service
# to DRAW the layer as a picture with 100 m pixels. A pixel that is drawn is
# remnant. Each 1 km cell holds 10 x 10 such pixels, so counting the drawn
# ones gives the percent directly.
print("Queensland remnant vegetation")
SERVICE = ("https://spatial-gis.information.qld.gov.au/arcgis/rest/services/"
           "Biota/RegionalEcosystemMapping/MapServer")
LAYER_REMNANT = 4        # "Landzone - remnant": drawn only where remnant
LAYER_PRE_CLEARING = 3   # "Landzone - preclear": drawn wherever Queensland
                         # has mapping at all, used to spot cells with no data
PIXEL_M = 100            # must be finer than about 115 m or the service
                         # refuses to draw the layer (it has a zoom limit)
TILE_W, TILE_H = 3000, 2000     # pixels per request (service limit 4096 x 2048)
HEADERS = {"User-Agent": "boobook-spatial-demo (teaching example)"}


def draw_layer(layer):
    """Return a true/false array at 100 m: was this pixel drawn?"""
    width, height = n_cols * 10, n_rows * 10
    drawn = np.zeros((height, width), bool)
    for r0 in range(0, height, TILE_H):
        for c0 in range(0, width, TILE_W):
            h, w = min(TILE_H, height - r0), min(TILE_W, width - c0)
            box = [bounds.left + c0 * PIXEL_M, bounds.top - (r0 + h) * PIXEL_M,
                   bounds.left + (c0 + w) * PIXEL_M, bounds.top - r0 * PIXEL_M]
            for attempt in range(4):
                try:
                    reply = requests.get(SERVICE + "/export", params={
                        "bbox": ",".join(f"{v:.3f}" for v in box),
                        "bboxSR": 32756, "imageSR": 32756, "size": f"{w},{h}",
                        "layers": f"show:{layer}", "format": "png32",
                        "transparent": "true", "dpi": 96, "f": "image"},
                        headers=HEADERS, timeout=600)
                    picture = np.array(Image.open(io.BytesIO(reply.content))
                                       .convert("RGBA"))
                    break
                except Exception as problem:
                    print(f"    retrying a tile ({problem})")
                    time.sleep(20)
            else:
                sys.exit("The Queensland map service did not answer.")
            # channel 3 is transparency: more than half opaque = drawn
            drawn[r0:r0 + h, c0:c0 + w] = picture[..., 3] > 127
    return drawn


def percent_per_cell(drawn):
    # group the 100 m pixels into blocks of 10 x 10 and average each block
    return 100 * drawn.reshape(n_rows, 10, n_cols, 10).mean(axis=(1, 3))


remnant = percent_per_cell(draw_layer(LAYER_REMNANT)).astype("float32")
mapped = percent_per_cell(draw_layer(LAYER_PRE_CLEARING))
# where less than half the cell has any Queensland mapping, we do not know
remnant[mapped < 50] = np.nan
print(f"  remnant_cover_pct: done ({int((inside & (mapped < 50)).sum())} "
      "study cells have no Queensland mapping and are left blank)")

# ================================================================ finishing
# Tree cover "nearby": the average tree cover of the 11 x 11 block of cells
# centred on each cell (about 5 km in every direction). An owl's home range
# is larger than one cell, so the surroundings matter.


def mean_of_block(values, size):
    known = np.isfinite(values)
    total = uniform_filter(np.where(known, values, 0.0), size, mode="constant")
    count = uniform_filter(known.astype(float), size, mode="constant")
    return np.where(count > 0, total / np.maximum(count, 1e-9), np.nan)


layers = {
    "tree_cover_nearby_pct": mean_of_block(tree_cover, 11),
    "canopy_height_m": canopy_height,
    "ndvi": ndvi,
    "remnant_cover_pct": remnant,
    # people per km2 runs from 0 to thousands; its logarithm spreads it out
    "people_per_km2_log10": np.log10(1 + people),
}
profile.update(count=len(layers), dtype="float32", nodata=np.nan,
               compress="deflate")
with rasterio.open(OUT_TIF, "w", **profile) as dst:
    for band, (name, values) in enumerate(layers.items(), start=1):
        values = np.where(inside, values, np.nan).astype("float32")
        layers[name] = values
        dst.write(values, band)
        dst.set_band_description(band, name)
complete = np.all([np.isfinite(v) for v in layers.values()], axis=0)
print(f"\nSaved {OUT_TIF}")
print(f"Study cells with all five layers: {int((complete & inside).sum()):,} "
      f"of {int(inside.sum()):,}")
for name, values in layers.items():
    print(f"  {name:24s} mean {np.nanmean(values):7.2f}   range "
          f"{np.nanmin(values):.2f} to {np.nanmax(values):.2f}")

fig, axes = plt.subplots(1, 5, figsize=(17, 4.6))
titles = ["Tree cover nearby (%)", "Canopy height (m)", "Greenness (NDVI)",
          "Remnant vegetation (%)", "People per km² (log scale)"]
for ax, title, values in zip(axes, titles, layers.values()):
    shown = ax.imshow(values, cmap="viridis", interpolation="nearest")
    ax.set_title(title, fontsize=10)
    ax.set_xticks([]); ax.set_yticks([])
    fig.colorbar(shown, ax=ax, fraction=0.04, pad=0.02)
fig.tight_layout()
fig.savefig(os.path.join(FIG_DIR, "map_layers.png"), dpi=140)
print("Picture saved in", FIG_DIR)
