#!/usr/bin/env python3
"""Step 2, check 1. Can this computer talk to Earth Engine?

Run this first. It asks for the embedding of a single 10 m pixel and prints
it. If you see 64 numbers and a length close to 1, everything works.

Packages needed:  pip install earthengine-api
Run it with:   python 01_check_access.py
"""
import math

import ee

from ee_helpers import BANDS, LAST_YEAR, embeddings_for_year, start_earth_engine

start_earth_engine()

# A point in Mount Coot-tha Forest, a public reserve in Brisbane.
point = ee.Geometry.Point([152.955, -27.480])
image = embeddings_for_year(LAST_YEAR, point)

# reduceRegion reads the pixel values at a place. scale=10 asks for the
# data at its real 10 m resolution.
values = image.reduceRegion(reducer=ee.Reducer.first(), geometry=point,
                            scale=10).getInfo()
vector = [values[b] for b in BANDS]
length = math.sqrt(sum(v * v for v in vector))

print(f"Embedding for {LAST_YEAR} at one pixel in Mount Coot-tha Forest:")
print("  first five numbers:", [round(v, 3) for v in vector[:5]])
print(f"  how many numbers: {len(vector)}")
print(f"  length of the vector: {length:.3f}   (should be very close to 1)")
print("\nEarth Engine is working.")
