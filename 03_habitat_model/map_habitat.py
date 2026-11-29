#!/usr/bin/env python3
"""Step 3e. Turn the fitted models into maps.

The trick: send the model to the data
-------------------------------------
Our linear model is just a weighted sum:

    score = constant + w1 x A00 + w2 x A01 + ... (128 embedding numbers)
    suitability = 1 / (1 + exp(-score))

Earth Engine can do that sum itself, for every pixel, and send back ONE small
map. That is far cheaper than downloading 128 large layers and doing the sum
at home (see the "do the sums first" table in step 2).

Survey effort is held at its average value everywhere, so its part of the
sum is the same for every pixel. The map therefore shows habitat, not where
people go birdwatching.

What this script makes, for both models from step 3d
----------------------------------------------------
- a 1 km map of the whole study area
- a 10 m close-up of Mount Coot-tha Forest in Brisbane

Why is this script in Python when the rest of this step is in R?
Earth Engine's own tools are for Python and JavaScript. This script only
sends the weights (fitted in R in step 3d) to Earth Engine and brings the
finished maps back.

Packages needed:  pip install earthengine-api rasterio numpy matplotlib
Run it with:   python map_habitat.py      (needs Earth Engine, see step 2)
Inputs:        results/linear_model_<set>.json   (from fit_habitat_models.R)
Outputs:       results/boobook_suitability_1km_<set>.tif
               outputs/boobook_suitability_10m_<set>.tif
               figures/habitat_maps.png
"""
import json
import os
import sys
import urllib.request

import ee
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import rasterio

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "02_alphaearth", "python"))
from ee_helpers import (BANDS, FIRST_YEAR, LAST_YEAR, embeddings_for_year,
                        start_earth_engine)

RES_DIR = os.path.join(HERE, "results")
OUT_DIR = os.path.join(HERE, "outputs")
FIG_DIR = os.path.join(HERE, "figures")
STUDY_AREA = os.path.join(HERE, "..", "data", "study_area_1km.tif")
os.makedirs(OUT_DIR, exist_ok=True)

SETS = {"all_records": "All records",
        "breeding_season_places": "Breeding-season places"}
ZOOM_BOX = [152.930, -27.495, 152.975, -27.465]      # Mount Coot-tha Forest

start_earth_engine()
with rasterio.open(STUDY_AREA) as src:
    inside = src.read(1) == 1
    b, t = src.bounds, src.transform
# The whole 1 km grid as an Earth Engine rectangle, in the grid's own
# coordinates (metres, UTM zone 56 south). It is pulled in by one metre on
# every side so that no extra row or column of pixels is included.
grid_rectangle = ee.Geometry.Rectangle(
    [b.left + 1, b.bottom + 1, b.right - 1, b.top - 1],
    proj="EPSG:32756", geodesic=False)
# "crs_transform" tells Earth Engine exactly where our pixels sit: pixel
# size and the position of the top-left corner. Asking only for a pixel size
# ("scale") is not enough: Earth Engine would then choose its own corner and
# the map would be shifted by part of a pixel against our other layers.
grid_transform = [t.a, 0, t.c, 0, t.e, t.f]
zoom_rectangle = ee.Geometry.Rectangle(ZOOM_BOX)


def suitability_image(model):
    """Build the model's suitability map inside Earth Engine."""
    # The model file from step 3d holds one weight for each variable.
    weights = dict(zip(model["variables"], model["weights"]))
    # Survey effort is held at its average (see top), so its part of the sum
    # is one fixed number. We take it out of the weights and add it to the
    # constant.
    constant = (model["constant"]
                + weights.pop("effort_log") * model["effort_log_training_mean"])
    # part 1: the 64 "latest year" bands times their weights, added up
    latest = (embeddings_for_year(LAST_YEAR)
              .multiply(ee.Image.constant([weights[f"latest_{band}"]
                                           for band in BANDS]))
              .reduce(ee.Reducer.sum()))
    # part 2: the 64 "mean over years" bands. Doing the weighted sum for each
    # year and then averaging the answers gives the same result as averaging
    # the bands first, and uses much less memory.
    yearly = [embeddings_for_year(year)
              .multiply(ee.Image.constant([weights[f"mean_{band}"]
                                           for band in BANDS]))
              .reduce(ee.Reducer.sum())
              for year in range(FIRST_YEAR, LAST_YEAR + 1)]
    mean_part = ee.ImageCollection(yearly).mean()
    score = latest.add(mean_part).add(constant)
    # the logistic curve squeezes the score into the range 0 to 1
    return score.multiply(-1).exp().add(1).pow(-1).rename("suitability").toFloat()


def download(image, region, path, scale=None, crs_transform=None):
    request = {"region": region, "crs": "EPSG:32756", "format": "GEO_TIFF"}
    if crs_transform is not None:
        request["crs_transform"] = crs_transform     # exact pixel positions
    else:
        request["scale"] = scale                     # just a pixel size
    # Some pixels have no embeddings (open water, for example). In a
    # download they would quietly arrive as 0 and look like real values.
    # unmask(-1) marks them with an impossible value so we can blank them.
    urllib.request.urlretrieve(image.unmask(-1).getDownloadURL(request), path)
    with rasterio.open(path) as src:
        data = src.read(1).astype("float32")
    data[data < 0] = np.nan
    return data


maps = {}
for key, label in SETS.items():
    with open(os.path.join(RES_DIR, f"linear_model_{key}.json")) as f:
        model = json.load(f)
    image = suitability_image(model)
    # 1 km: Earth Engine first averages the embeddings up to 1 km pixels,
    # then applies the model.
    path_1km = os.path.join(RES_DIR, f"boobook_suitability_1km_{key}.tif")
    region_map = download(image, grid_rectangle, path_1km,
                          crs_transform=grid_transform)
    if region_map.shape != inside.shape:
        sys.exit(f"The downloaded map is {region_map.shape} but the study "
                 f"grid is {inside.shape}: the pixels do not line up.")
    region_map[~inside] = np.nan
    # write the map again with everything outside the study area blanked out
    with rasterio.open(STUDY_AREA) as src:
        profile = src.profile
    profile.update(dtype="float32", nodata=np.nan, compress="deflate")
    with rasterio.open(path_1km, "w", **profile) as dst:
        dst.write(region_map, 1)
    # 10 m close-up
    path_10m = os.path.join(OUT_DIR, f"boobook_suitability_10m_{key}.tif")
    zoom_map = download(image, zoom_rectangle, path_10m, scale=10)
    maps[label] = (region_map, zoom_map, model)
    print(f"{label}: 1 km map {region_map.shape}, median suitability "
          f"{np.nanmedian(region_map):.2f}; 10 m close-up {zoom_map.shape}")

# ---------------------------------------------------------------- picture
# The two models put their scores on different ranges (a strongly penalised
# model keeps all its scores close together), so raw scores cannot be
# compared by eye. We show RANK instead: each pixel's position among all the
# pixels in the panel, from 0 (least suitable) to 1 (most suitable).


def as_rank(values):
    ranks = np.full(values.shape, np.nan, dtype="float32")
    good = np.isfinite(values)
    order = np.sort(values[good])
    ranks[good] = np.searchsorted(order, values[good], side="right") / order.size
    return ranks


fig, axes = plt.subplots(2, 2, figsize=(9, 9.6),
                         gridspec_kw={"height_ratios": [1.9, 1]})
for column, (label, (region_map, zoom_map, model)) in enumerate(maps.items()):
    top, bottom = axes[0, column], axes[1, column]
    shown = top.imshow(as_rank(region_map), cmap="viridis", vmin=0, vmax=1,
                       interpolation="nearest")
    top.set_title(f"{label}\n{model['presences']} presence points, "
                  f"AUC of the map {model['map_auc_mean']:.2f}", fontsize=10)
    bottom.imshow(as_rank(zoom_map), cmap="viridis", vmin=0, vmax=1,
                  interpolation="nearest")
    bottom.set_title("10 m close-up: Mount Coot-tha Forest", fontsize=9)
    for ax in (top, bottom):
        ax.set_xticks([]); ax.set_yticks([])
bar = fig.colorbar(shown, ax=axes, fraction=0.025, pad=0.02)
bar.set_label("Rank within the panel (0 = least suitable, 1 = most suitable)")
fig.suptitle("Southern Boobook habitat from AlphaEarth embeddings: "
             "whole study area at 1 km (top)", fontsize=11)
fig.savefig(os.path.join(FIG_DIR, "habitat_maps.png"), dpi=150,
            bbox_inches="tight")
print("Picture saved in", FIG_DIR)

# How alike are the two maps?
a, c = (maps[label][0] for label in SETS.values())
both = np.isfinite(a) & np.isfinite(c)
print(f"Correlation between the two 1 km maps: "
      f"{np.corrcoef(a[both], c[both])[0, 1]:.2f}")
