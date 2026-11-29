#!/usr/bin/env python3
"""Step 2, extra. Download the embeddings for a whole region on a coarse grid.

You do not need to run this: its result is in the repository as
data/alphaearth_1km.tif. It is here so you can see how that file was made,
and make one for your own region.

Why a coarse grid?
------------------
At 10 m the embeddings for our study area would be around 185 GB a year
(see the README). On a 1 km grid they are a few megabytes, small enough to
keep on a laptop. That is detailed enough for any model that works in 1 km
cells, such as the bird community models in step 7, and it means those
steps need no Earth Engine account.

What "1 km" means here
----------------------
Earth Engine keeps ready-made averaged copies of every image at coarser
pixel sizes (it calls them "pyramids"). When you ask for 1 km pixels it
reads from those copies, so each value you get is an average over a block
of 10 m pixels near the centre of the 1 km cell. It is not an exact average
over the whole cell.

What this script makes
----------------------
One file with 128 layers for every 1 km cell of the study area:
  latest_A00 ... latest_A63   the embedding for the most recent year (2024)
  mean_A00   ... mean_A63     the average embedding over 2017 to 2024
To keep the file small the numbers are stored as whole numbers: the real
value multiplied by 10,000. Divide by 10,000 when you read them.

Packages needed:  pip install earthengine-api numpy rasterio
Run it with:   python 04_download_1km_grid.py       (about 20 minutes)
Output:        ../../data/alphaearth_1km.tif
"""
import os
import time
import urllib.request

import ee
import numpy as np
import rasterio

from ee_helpers import (BANDS, FIRST_YEAR, LAST_YEAR, embeddings_for_year,
                        start_earth_engine)

HERE = os.path.dirname(os.path.abspath(__file__))
STUDY_AREA = os.path.join(HERE, "..", "..", "data", "study_area_1km.tif")
OUT = os.path.join(HERE, "..", "..", "data", "alphaearth_1km.tif")
PARTS = os.path.join(HERE, "..", "outputs", "grid_1km_parts")   # downloads
os.makedirs(PARTS, exist_ok=True)
STORED_AS = 10000           # real value x 10,000, as a whole number
BANDS_PER_REQUEST = 8       # small requests stay inside Earth Engine's limits

start_earth_engine()
with rasterio.open(STUDY_AREA) as src:
    inside = src.read(1) == 1
    b, t, profile = src.bounds, src.transform, src.profile
# The grid as an Earth Engine rectangle, pulled in by one metre on every
# side so that no extra row or column of pixels is included.
rectangle = ee.Geometry.Rectangle(
    [b.left + 1, b.bottom + 1, b.right - 1, b.top - 1],
    proj="EPSG:32756", geodesic=False)
# "crs_transform" gives the exact pixel size and top-left corner, so the
# download lines up cell for cell with our other 1 km maps.
grid_transform = [t.a, 0, t.c, 0, t.e, t.f]


def download(year, first_band):
    """Eight bands of one year, on our grid. Returns an array (8, rows, cols)."""
    path = os.path.join(PARTS, f"year{year}_band{first_band:02d}.tif")
    if not os.path.exists(path):        # skip parts we already have
        names = BANDS[first_band:first_band + BANDS_PER_REQUEST]
        # unmask(-9999) marks pixels with no data with an impossible value;
        # otherwise they would arrive as 0 and look real.
        image = embeddings_for_year(year).select(names).unmask(-9999).toFloat()
        for attempt in range(5):
            try:
                url = image.getDownloadURL({
                    "region": rectangle, "crs": "EPSG:32756",
                    "crs_transform": grid_transform, "format": "GEO_TIFF"})
                urllib.request.urlretrieve(url, path + ".part")
                os.replace(path + ".part", path)
                break
            except Exception as problem:
                print(f"  {year}, band {first_band}: {str(problem)[:100]}; "
                      "waiting 20 s", flush=True)
                time.sleep(20)
        else:
            raise SystemExit("Earth Engine kept failing; run the script "
                             "again later and it will carry on.")
    with rasterio.open(path) as src:
        values = src.read().astype("float32")
    values[values < -9000] = np.nan
    return values


total = count = latest = None
for year in range(FIRST_YEAR, LAST_YEAR + 1):
    one_year = np.concatenate([download(year, first)
                               for first in range(0, 64, BANDS_PER_REQUEST)])
    if one_year.shape[1:] != inside.shape:
        raise SystemExit(f"The download is {one_year.shape[1:]} but the study "
                         f"grid is {inside.shape}: the pixels do not line up.")
    if total is None:
        total = np.zeros(one_year.shape)
        count = np.zeros(one_year.shape)
    has_data = np.isfinite(one_year)
    total[has_data] += one_year[has_data]       # running sum, for the mean
    count[has_data] += 1
    if year == LAST_YEAR:
        latest = one_year
    print(f"{year} done", flush=True)
mean = total / np.where(count > 0, count, np.nan)

# One file, 128 layers, blank outside the study area.
layers = np.concatenate([latest, mean])
layers[:, ~inside] = np.nan
as_whole_numbers = np.where(np.isfinite(layers),
                            np.round(layers * STORED_AS), -32768).astype("int16")
profile.update(count=128, dtype="int16", nodata=-32768, compress="deflate",
               predictor=2, tiled=True, blockxsize=256, blockysize=256)
with rasterio.open(OUT, "w", **profile) as dst:
    dst.write(as_whole_numbers)
    for i, name in enumerate([f"latest_{band}" for band in BANDS]
                             + [f"mean_{band}" for band in BANDS], start=1):
        dst.set_band_description(i, name)
    dst.update_tags(
        description=("AlphaEarth Foundations satellite embeddings on a 1 km "
                     "grid: latest year (2024) and mean of 2017 to 2024. "
                     "Stored as value x 10000."),
        source=("The AlphaEarth Foundations Satellite Embedding dataset is "
                "produced by Google and Google DeepMind. CC-BY 4.0. "
                "Averaged to 1 km for this repository."))
complete = np.isfinite(layers).all(0)
print(f"Saved {OUT}: {int(complete.sum()):,} of {int(inside.sum()):,} cells "
      f"have every layer; {os.path.getsize(OUT) / 1e6:.1f} MB")
