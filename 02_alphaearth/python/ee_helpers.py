"""Small helpers shared by the Python scripts in this folder.

Earth Engine needs to know which Google Cloud project to charge the (free)
usage to. Rather than write a project name into the scripts, we read it from
an environment variable, so nobody's project name ends up in a public file.

Set it once per terminal session before running a script:

    Windows PowerShell:   $env:EE_PROJECT = "your-project-id"
    macOS or Linux:       export EE_PROJECT="your-project-id"
"""
import os
import sys

import ee

DATASET = "GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL"
BANDS = [f"A{i:02d}" for i in range(64)]        # A00, A01, ... A63
FIRST_YEAR, LAST_YEAR = 2017, 2024              # years available


def start_earth_engine():
    """Connect to Earth Engine, with a helpful message if it is not set up."""
    project = os.environ.get("EE_PROJECT")
    if not project:
        sys.exit("Set the EE_PROJECT environment variable to your Google "
                 "Cloud project id first. See the README in this folder.")
    try:
        ee.Initialize(project=project)
    except Exception as problem:
        sys.exit("Could not connect to Earth Engine. Have you run "
                 "'earthengine authenticate' on this computer?\n"
                 f"Details: {problem}")


def embeddings_for_year(year, region=None):
    """One image holding the 64 embedding bands for one calendar year.

    The collection stores each year as many tiles. filterDate picks the year,
    filterBounds (optional) keeps only tiles touching our area so the request
    is lighter, and mosaic() stitches the tiles into one image.
    """
    tiles = ee.ImageCollection(DATASET).filterDate(f"{year}-01-01",
                                                   f"{year + 1}-01-01")
    if region is not None:
        tiles = tiles.filterBounds(region)
    return tiles.mosaic().select(BANDS)
