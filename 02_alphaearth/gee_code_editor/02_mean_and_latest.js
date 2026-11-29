// Step 2, recipe 2. The latest year, and the mean over all years.
//
// Why two versions?
//   LATEST year  describes the place as it is now.
//   MEAN of years describes what the place is usually like, and is less
//                 affected by a single odd year (a fire, a drought, a flood).
// Our habitat models use both: 64 "latest" numbers and 64 "mean" numbers.

var dataset = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL');
var box = ee.Geometry.Rectangle([152.930, -27.495, 152.975, -27.465]);

// A small helper so we do not repeat ourselves: the embeddings for one year.
function embeddingsForYear(year) {
  return dataset
      .filterDate(year + '-01-01', (year + 1) + '-01-01')
      .filterBounds(box)
      .mosaic();
}

// ---- latest year
var latest = embeddingsForYear(2024);

// ---- mean over all years, pixel by pixel
var years = [2017, 2018, 2019, 2020, 2021, 2022, 2023, 2024];
var yearlyImages = years.map(embeddingsForYear);      // a list of 8 images
var meanAllYears = ee.ImageCollection(yearlyImages).mean();

// Note: each year's 64 numbers form a vector of length exactly 1. The mean of
// several such vectors is a little shorter than 1 (shorter still where the
// place changed a lot). That is fine for the models used in this repository.

// ---- how much did each pixel change between the first and last year?
// The dot product of two length-1 vectors is 1 when they are identical and
// smaller when they differ.
var first = embeddingsForYear(2017);
var similarity = first.multiply(latest).reduce(ee.Reducer.sum());

var vis = {min: -0.3, max: 0.3, bands: ['A01', 'A16', 'A09']};
Map.centerObject(box, 14);
Map.setOptions('SATELLITE');
Map.addLayer(latest.clip(box), vis, 'Latest year (2024)');
Map.addLayer(meanAllYears.clip(box), vis, 'Mean of 2017 to 2024');
Map.addLayer(similarity.clip(box), {min: 0.9, max: 1, palette: ['black', 'white']},
             'Similarity of 2017 and 2024 (dark = changed)');

// Things to try:
//  - switch layers on and off: the latest and mean pictures are nearly the
//    same where nothing happened, and differ where land was cleared or built on
//  - make a mean of only the last three years by shortening the "years" list
