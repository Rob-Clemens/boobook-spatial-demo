#!/usr/bin/env python3
"""Step 2, the useful one. Look up the embeddings at your own points.

Give this script a table of points (columns "lon" and "lat", in degrees) and
it adds 128 columns to each point:

  latest_A00 ... latest_A63   the embedding for the most recent year (2024)
  mean_A00   ... mean_A63     the average embedding over 2017 to 2024

That table is what a habitat model is trained on in step 3. It is an
ordinary CSV file, so R reads it with read.csv().

Packages needed:  pip install earthengine-api numpy pandas
Run it with, for example:
    python 03_sample_embeddings_at_points.py ^
        ../../01_occurrence_records/outputs/boobook_presence_points.csv ^
        ../outputs/boobook_points_with_embeddings.csv --limit 50

(--limit 50 uses only the first 50 points, a quick way to try it. Leave it
off to do them all: about 3,000 points takes roughly half an hour.)
"""
import argparse
import os
import time

import ee
import numpy as np
import pandas as pd

from ee_helpers import (BANDS, FIRST_YEAR, LAST_YEAR, embeddings_for_year,
                        start_earth_engine)

parser = argparse.ArgumentParser()
parser.add_argument("points_csv", help="table with lon and lat columns")
parser.add_argument("output_csv")
parser.add_argument("--limit", type=int, default=None,
                    help="use only the first N points (for a quick try)")
args = parser.parse_args()

points = pd.read_csv(args.points_csv)
if args.limit:
    points = points.head(args.limit)
points = points.reset_index(drop=True)
print(f"{len(points)} points to look up")

start_earth_engine()
YEARS = list(range(FIRST_YEAR, LAST_YEAR + 1))
CHUNK = 250             # points per request
MIN_YEARS = 6           # a point needs data in at least this many years

# Why one year at a time, in chunks?
# Earth Engine limits how much one interactive request may return. 250 points
# x 64 bands for one year stays well inside the limit. Asking for all eight
# years at once does not. Because an average is just a sum divided by a
# count, averaging the eight yearly answers here gives exactly the same
# numbers as sampling the "mean over years" image would.
rows = []
for begin in range(0, len(points), CHUNK):
    chunk = points.iloc[begin:begin + CHUNK]
    features = ee.FeatureCollection([
        ee.Feature(ee.Geometry.Point([float(p.lon), float(p.lat)]),
                   {"row": int(index)})
        for index, p in chunk.iterrows()])
    totals = {}         # row number -> running sum, count and latest vector
    for year in YEARS:
        for attempt in range(4):
            try:
                answer = embeddings_for_year(year).sampleRegions(
                    collection=features, scale=10).getInfo()
                break
            except Exception as problem:
                print(f"  rows {begin}+, {year}: {problem}; waiting 15 s")
                time.sleep(15)
        else:
            raise SystemExit("Earth Engine kept failing; try again later.")
        for feature in answer["features"]:
            props = feature["properties"]
            vector = np.array([props.get(b, np.nan) for b in BANDS], float)
            if not np.isfinite(vector).all():
                continue        # no data here this year (for example, sea)
            entry = totals.setdefault(props["row"], {"sum": np.zeros(64),
                                                     "n": 0, "latest": None})
            entry["sum"] += vector
            entry["n"] += 1
            if year == LAST_YEAR:
                entry["latest"] = vector
    for row_number, entry in totals.items():
        if entry["latest"] is None or entry["n"] < MIN_YEARS:
            continue
        row = {"row": row_number}
        row.update({f"latest_{b}": v for b, v in zip(BANDS, entry["latest"])})
        row.update({f"mean_{b}": v
                    for b, v in zip(BANDS, entry["sum"] / entry["n"])})
        rows.append(row)
    print(f"  done {min(begin + CHUNK, len(points))} of {len(points)}")

embeddings = pd.DataFrame(rows).set_index("row")
result = points.join(embeddings, how="inner")
os.makedirs(os.path.dirname(os.path.abspath(args.output_csv)), exist_ok=True)
result.to_csv(args.output_csv, index=False)
print(f"\n{len(result)} of {len(points)} points had embeddings "
      f"(points over water or outside the data are dropped).")
print(f"Saved to {args.output_csv}")
