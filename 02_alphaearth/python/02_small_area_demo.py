#!/usr/bin/env python3
"""Step 2, demo. Four things you can do with the embeddings, on one small area.

For a 4 km wide box around Mount Coot-tha Forest in Brisbane this script:

  1. takes the LATEST year (2024),
  2. makes the MEAN over all years (2017 to 2024),
  3. applies a NEIGHBOURHOOD function (the average within 100 m of each pixel),
  4. measures CHANGE (how similar each pixel's 2017 and 2024 embeddings are),

downloads each result as a small GeoTIFF and draws them side by side.

Packages needed:  pip install earthengine-api numpy rasterio matplotlib
Run it with:   python 02_small_area_demo.py
Outputs:       outputs/coot_tha_*.tif          (the downloaded rasters)
               figures/alphaearth_small_area.png
"""
import os
import urllib.request

import ee
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import rasterio

from ee_helpers import (BANDS, FIRST_YEAR, LAST_YEAR, embeddings_for_year,
                        start_earth_engine)

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "..", "outputs")
FIG_DIR = os.path.join(HERE, "..", "figures")
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(FIG_DIR, exist_ok=True)

start_earth_engine()

# The area: west, south, east, north in degrees.
box = ee.Geometry.Rectangle([152.930, -27.495, 152.975, -27.465])

# Three of the 64 bands, shown as red, green and blue. The choice is
# arbitrary: single bands have no meaning on their own. These are the three
# Google uses in its own example.
SHOW = ["A01", "A16", "A09"]

# ---------------------------------------------------------------- 1. latest
latest = embeddings_for_year(LAST_YEAR, box)

# ---------------------------------------------------------------- 2. mean
# Build a list of one image per year, wrap it as a collection, and average
# pixel by pixel. Averaging smooths over one-off years (a fire, a drought).
# Note: each year's vector has length 1, but their average is a little
# shorter than 1. That is fine for the models we use later.
yearly = [embeddings_for_year(y, box) for y in range(FIRST_YEAR, LAST_YEAR + 1)]
mean_all_years = ee.ImageCollection(yearly).mean()

# ---------------------------------------------------------------- 3. neighbourhood
# For every pixel, average the embeddings of all pixels within 100 m.
# An owl does not choose a single 10 m pixel; it responds to the patch of
# forest around it. A neighbourhood average is one simple way to describe
# "what is around here". Change the radius to change the scale of "around".
kernel = ee.Kernel.circle(radius=100, units="meters")
neighbourhood = latest.reduceNeighborhood(reducer=ee.Reducer.mean(),
                                          kernel=kernel)
# reduceNeighborhood adds "_mean" to every band name; put the names back.
neighbourhood = neighbourhood.rename(BANDS)

# ---------------------------------------------------------------- 4. change
# The dot product of two length-1 vectors is the cosine of the angle between
# them: 1 means identical, lower means the place has changed.
first = embeddings_for_year(FIRST_YEAR, box)
similarity = first.multiply(latest).reduce(ee.Reducer.sum()).rename("similarity")


# ---------------------------------------------------------------- download
def download(image, name):
    """Ask Earth Engine for a small GeoTIFF and save it.

    This direct download only works for small requests (tens of megabytes).
    For anything bigger use an export to Google Drive: see the README.
    """
    path = os.path.join(OUT_DIR, f"coot_tha_{name}.tif")
    url = image.getDownloadURL({"region": box, "scale": 10,
                                "crs": "EPSG:32756", "format": "GEO_TIFF"})
    urllib.request.urlretrieve(url, path)
    with rasterio.open(path) as src:
        data = src.read().astype("float32")
    print(f"  {name}: {data.shape[0]} band(s), {data.shape[1]} x "
          f"{data.shape[2]} pixels")
    return data


print("Downloading (each is a few megabytes at most)")
rasters = {
    f"Latest year ({LAST_YEAR})": download(latest.select(SHOW), "latest"),
    f"Mean of {FIRST_YEAR} to {LAST_YEAR}": download(
        mean_all_years.select(SHOW), "mean"),
    "Neighbourhood: mean within 100 m": download(
        neighbourhood.select(SHOW), "neighbourhood_100m"),
    f"Change: similarity of {FIRST_YEAR} and {LAST_YEAR}": download(
        similarity, "similarity"),
}

# ---------------------------------------------------------------- picture
fig, axes = plt.subplots(1, 4, figsize=(16, 3.9))
for ax, (title, data) in zip(axes, rasters.items()):
    if data.shape[0] == 3:
        # stretch -0.3..0.3 to 0..1 and put the bands last for imshow
        rgb = np.clip((np.moveaxis(data, 0, -1) + 0.3) / 0.6, 0, 1)
        ax.imshow(rgb)
    else:
        shown = ax.imshow(data[0], cmap="magma", vmin=np.nanpercentile(data, 2),
                          vmax=1)
        fig.colorbar(shown, ax=ax, fraction=0.035, pad=0.02)
    ax.set_title(title, fontsize=10)
    ax.set_xticks([]); ax.set_yticks([])
fig.suptitle("AlphaEarth embeddings, Mount Coot-tha Forest, Brisbane "
             "(three of 64 bands shown as colour)", fontsize=11)
fig.tight_layout()
out = os.path.join(FIG_DIR, "alphaearth_small_area.png")
fig.savefig(out, dpi=150)
print(f"Picture saved to {out}")
