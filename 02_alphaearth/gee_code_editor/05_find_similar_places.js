// Step 2, recipe 5. Find places that look like a place you know.
//
// This is the idea behind the habitat models in step 3, in its simplest
// form. Pick one pixel you know something about (here, tall forest on Mount
// Coot-tha). Compare its 64 numbers with every other pixel. Pixels with a
// similar "fingerprint" light up.

var dataset = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL');
var box = ee.Geometry.Rectangle([152.930, -27.495, 152.975, -27.465]);
var latest = dataset
    .filterDate('2024-01-01', '2025-01-01')
    .filterBounds(box)
    .mosaic();

// The place we know.
var reference = ee.Geometry.Point([152.955, -27.480]);

// Read the 64 numbers at that pixel (a dictionary: band name -> value) ...
var referenceValues = latest.reduceRegion({
  reducer: ee.Reducer.first(),
  geometry: reference,
  scale: 10
});
// ... and turn them into an image that has those same 64 numbers everywhere.
var referenceImage = referenceValues.toImage(latest.bandNames());

// Multiply band by band and add up: the dot product. For length-1 vectors
// this is 1 for an identical place and falls towards 0 as places differ.
var similarity = latest.multiply(referenceImage).reduce(ee.Reducer.sum());

Map.centerObject(box, 14);
Map.setOptions('SATELLITE');
Map.addLayer(similarity.clip(box),
             {min: 0.5, max: 1, palette: ['black', 'purple', 'orange', 'yellow']},
             'Similarity to the reference pixel');
Map.addLayer(reference, {color: 'white'}, 'Reference pixel');

// Things to try:
//  - move the reference point onto the quarry or a suburb and run again
//  - a habitat model does the same job with many known places at once, and
//    learns which of the 64 numbers matter for the species (step 3)
