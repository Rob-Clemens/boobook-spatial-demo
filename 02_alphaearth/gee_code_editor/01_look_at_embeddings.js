// Step 2, recipe 1. Look at the AlphaEarth embeddings on a map.
//
// How to use: open https://code.earthengine.google.com, paste this whole file
// into the middle panel and press "Run". Nothing is downloaded.
//
// What you will see: Mount Coot-tha Forest in Brisbane, coloured by three of
// the 64 embedding bands. Places that look alike on the ground get similar
// colours. Forest, suburb and the quarry all stand out, although
// nobody told the model what any of them are.

var dataset = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL');

// Our area of interest: west, south, east, north, in degrees.
var box = ee.Geometry.Rectangle([152.930, -27.495, 152.975, -27.465]);

// One year of embeddings.
// The collection stores each year as many tiles:
//   filterDate   keeps the tiles for one calendar year
//   filterBounds keeps the tiles that touch our box
//   mosaic       stitches them into a single image
var latest = dataset
    .filterDate('2024-01-01', '2025-01-01')
    .filterBounds(box)
    .mosaic();

// The image has 64 bands called A00 to A63. A single band means nothing on
// its own: think of the 64 numbers together as a "fingerprint" of the place.
print('Band names', latest.bandNames());

// To draw a picture we must pick three bands for red, green and blue.
// These are the three Google uses in its own example; try others.
var vis = {min: -0.3, max: 0.3, bands: ['A01', 'A16', 'A09']};

Map.centerObject(box, 14);
Map.setOptions('SATELLITE');
Map.addLayer(latest.clip(box), vis, 'Embeddings 2024 (3 of 64 bands)');
Map.addLayer(ee.Image().paint(box, 1, 2), {palette: ['white']}, 'Our box');

// Things to try:
//  - untick the layer (top right "Layers") to compare with the satellite photo
//  - change the bands in "vis" and run again
//  - use the "Inspector" tab and click on the map to see all 64 numbers
