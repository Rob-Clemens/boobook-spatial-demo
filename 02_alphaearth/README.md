# Step 2. Getting and using Google AlphaEarth data

This guide shows how to get AlphaEarth satellite embeddings for your own
area, and four things to do with them: take the latest year, average over
years, apply a neighbourhood function, and look up values at points.

> **This step is optional.** No other step needs it. The repository
> already includes the embeddings on a 1 km grid, the embeddings at every
> training point, and a script that reads 10 m embeddings without any
> account (step 3, script 05). Come here when you want embeddings for your
> own area or your own points.

You can follow it two ways. Both use the same Earth Engine calls.

| | Code Editor (in your web browser) | Python (on your computer) |
|---|---|---|
| Best for | Looking, exploring, first tries | Repeatable work, many points |
| Install anything? | No | Yes |
| Scripts | [`gee_code_editor/`](gee_code_editor) | [`python/`](python) |

## What the data are

AlphaEarth Foundations is a model from Google and Google DeepMind. It has
read years of satellite images and radar for every place on land, and
summarises each 10 m square, for each year, as 64 numbers. That list of 64
numbers is called an **embedding**. Think of it as a fingerprint of the
place: two places with similar vegetation, structure and seasonal behaviour
get similar fingerprints.

Useful facts:

- **Where to find it:** Earth Engine dataset
  `GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL`
  ([catalogue page](https://developers.google.com/earth-engine/datasets/catalog/GOOGLE_SATELLITE_EMBEDDING_V1_ANNUAL)).
- **Resolution:** 10 m pixels.
- **Years:** one image per calendar year, 2017 to 2024.
- **Bands:** 64, named `A00` to `A63`. A single band has no meaning by
  itself. Use them together.
- **Scaling:** each pixel's 64 numbers are scaled so that their squares
  add up to 1. (Mathematicians say the vector has length 1. That is not
  the same as `length()` in R, which would say 64.)

![Four views of one small area](figures/alphaearth_small_area.png)

*Mount Coot-tha Forest, Brisbane, made by
[`python/02_small_area_demo.py`](python/02_small_area_demo.py). Nobody told
the model where the forest, suburbs or quarry are.*

## What to install

> **Why is this step not in R?** Google Earth Engine has official tools for
> JavaScript (the Code Editor) and Python only. There is a community R
> package, [rgee](https://github.com/r-spatial/rgee), but it works by
> calling the Python tools, so you would need Python anyway. Every other
> step in this repository is in R. The table of points this step produces
> is an ordinary CSV file, which R reads directly.

1. A Google account.
2. Access to Google Earth Engine, which is free for research and teaching.
   Sign up at <https://earthengine.google.com>. You will be asked to create
   or choose a Google Cloud project. Note its **project id**.

For the Code Editor that is all. Open <https://code.earthengine.google.com>.

For Python you also need Python 3.10 or newer and five packages:

```
pip install earthengine-api rasterio matplotlib pandas numpy
earthengine authenticate
```

| Package | Used for |
|---|---|
| `earthengine-api` | Talking to Google Earth Engine |
| `pandas`, `numpy` | Tables and arithmetic |
| `rasterio` | Reading the small maps that are downloaded |
| `matplotlib` | Drawing the pictures |

Then tell the scripts your project id, once per terminal session:

```
$env:EE_PROJECT = "your-project-id"        (Windows PowerShell)
export EE_PROJECT="your-project-id"        (macOS or Linux)
```

and check it works:

```
cd python
python 01_check_access.py
```

## The recipes

Each recipe is a short script with comments on every step. The code below
shows only the key lines.

### 1. Look at the embeddings

Script: [`gee_code_editor/01_look_at_embeddings.js`](gee_code_editor/01_look_at_embeddings.js)

The dataset stores each year as many tiles. Three steps turn them into one
image for your area:

```js
var latest = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL')
    .filterDate('2024-01-01', '2025-01-01')   // one calendar year
    .filterBounds(box)                        // tiles touching our area
    .mosaic();                                // stitch into one image
```

### 2. The latest year, and the mean over years

Script: [`gee_code_editor/02_mean_and_latest.js`](gee_code_editor/02_mean_and_latest.js)

- The **latest year** describes the place as it is now.
- The **mean over years** describes what the place is usually like, and is
  less affected by one odd year such as a fire or a drought.

```js
var years = [2017, 2018, 2019, 2020, 2021, 2022, 2023, 2024];
var meanAllYears = ee.ImageCollection(years.map(embeddingsForYear)).mean();
```

Our habitat models use both: 64 "latest" numbers and 64 "mean" numbers for
every point.

### 3. A neighbourhood function

Script: [`gee_code_editor/03_neighbourhood.js`](gee_code_editor/03_neighbourhood.js)

A neighbourhood (or focal) function replaces each pixel with a summary of
the pixels around it. It answers "what is this place surrounded by?".

```js
var mean100m = latest.reduceNeighborhood({
  reducer: ee.Reducer.mean(),
  kernel: ee.Kernel.circle({radius: 100, units: 'meters'})
});
```

Change the radius to change the question: 100 m describes the stand of
trees around a possible nest, 1 km describes the surrounding landscape.
Swap `ee.Reducer.mean()` for `ee.Reducer.stdDev()` to ask how mixed the
neighbourhood is.

### 4. Values at your own points, and getting data out

Scripts: [`gee_code_editor/04_sample_points_and_export.js`](gee_code_editor/04_sample_points_and_export.js)
and [`python/03_sample_embeddings_at_points.py`](python/03_sample_embeddings_at_points.py)

This is the step that feeds a habitat model. For each point you get the 64
numbers of the pixel it falls in.

```js
var sampled = latest.sampleRegions({collection: points, scale: 10});
```

The Python script does this for a whole table of points, for both the latest
year and the mean, and writes one table with 128 new columns:

```
python 03_sample_embeddings_at_points.py points.csv points_with_embeddings.csv
```

### 5. Find places like a place you know

Script: [`gee_code_editor/05_find_similar_places.js`](gee_code_editor/05_find_similar_places.js)

Pick one pixel, compare its fingerprint with every other pixel, and map the
similarity. A habitat model (step 3 of this repository) does the same job
with thousands of known places at once.

### 6. A whole region on a coarse grid

Script: [`python/04_download_1km_grid.py`](python/04_download_1km_grid.py)

For models that work in 1 km cells you can download the embeddings for a
whole region on a 1 km grid. At that size they are small: 15 MB for our
study area, against about 185 GB at 10 m. The result is in the repository
as `data/alphaearth_1km.tif`, and [step 7](../07_bird_communities) uses it
from R with no Earth Engine account.

Earth Engine keeps ready-made averaged copies of every image at coarser
pixel sizes. When you ask for 1 km pixels it reads from those, so each
value is an average over a block of 10 m pixels near the centre of the
cell.

## Getting data out: do the sums first

| Way out | Good for | Limits |
|---|---|---|
| Table export (`Export.table.toDrive`) | Values at points | Practically none |
| Direct download (`getDownloadURL`, Python) | A small raster, straight away | Small requests only, tens of megabytes |
| Image export (`Export.image.toDrive`) | Larger rasters | Slow, and files get very big |

One square kilometre is 10,000 pixels. With 64 numbers each, that is about
2.6 MB per square kilometre before compression. Our study area is about
72,500 km², so the raw embeddings for it would be around 185 GB for a single
year.

**You usually do not need to download the embeddings at all.** Two cheaper
routes:

1. **Sample at points.** A model is trained on a table of points, which is
   a few megabytes.
2. **Send the model to the data.** The habitat model in step 3 is a weighted
   sum of the bands. Earth Engine can calculate that sum itself and send
   back one small map, in place of 64 large ones.

## Things that tripped us up

- **Ask for one year at a time when sampling points.** One request for all
  eight years at once ran out of memory. Because a mean is a sum divided by
  a count, averaging the eight yearly answers on your own computer gives
  exactly the same numbers.
- **Always give `scale: 10`.** If you leave the scale out, Earth Engine
  picks one for you, and it may not be the 10 m you expect.
- **After averaging, the squares no longer add up to 1.** That is fine for
  the linear models used here. If a method needs them to, rescale each
  pixel's 64 numbers afterwards: divide them by the square root of the sum
  of their squares.
- **A large neighbourhood at 10 m is slow.** For a 1 km radius, work at a
  coarser scale such as 100 m unless you need the detail.
- **Match the year to your question.** For a record from 2019, the 2019
  embedding describes the place when the animal was seen. We used the latest
  year and the long-term mean because we wanted maps of where the habitat is
  now.

## What we ran and what we did not

The Python scripts in this folder were run on 28 and 29 November 2026 and
made the picture above. The Code Editor scripts use the same Earth Engine calls and
were checked line by line against the Python versions, but were not run in
the Code Editor by the author. If one fails, please open an issue.

## Credit and licence for the data

The AlphaEarth Foundations Satellite Embedding dataset is produced by Google
and Google DeepMind. It is licensed under CC-BY 4.0.

Brown, C. F., Kazmierski, M. R., Pasquarella, V. J., Rucklidge, W. J.,
Samsikova, M., Zhang, C., Shelhamer, E., Lahera, E., Wiles, O.,
Ilyushchenko, S., Gorelick, N., Zhang, L. L., Alj, S., Schechter, E.,
Askay, S., Guinan, O., Moore, R., Boukouvalas, A., & Kohli, P. (2025).
AlphaEarth Foundations: An embedding field model for accurate and efficient
global mapping from sparse label data. arXiv preprint.
<https://doi.org/10.48550/arXiv.2507.22291>
