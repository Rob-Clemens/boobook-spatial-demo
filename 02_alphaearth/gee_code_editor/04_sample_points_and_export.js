// Step 2, recipe 4. Get the numbers out: values at points, and a small raster.
//
// Running this script does not download anything straight away. It creates
// two jobs in the "Tasks" tab (top right). Click "Run" beside each one and
// the files appear in your Google Drive a few minutes later.

var dataset = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL');
var box = ee.Geometry.Rectangle([152.930, -27.495, 152.975, -27.465]);
var latest = dataset
    .filterDate('2024-01-01', '2025-01-01')
    .filterBounds(box)
    .mosaic();

// ---------------------------------------------------------------- A. points
// Three example points typed in by hand: longitude first, then latitude.
var points = ee.FeatureCollection([
  ee.Feature(ee.Geometry.Point([152.955, -27.480]), {name: 'forest'}),
  ee.Feature(ee.Geometry.Point([152.940, -27.492]), {name: 'suburb'}),
  ee.Feature(ee.Geometry.Point([152.969, -27.476]), {name: 'quarry'})
]);
// To use your own points instead: in the "Assets" tab choose NEW, then
// "CSV file", and upload a file with longitude and latitude columns. Then
// replace the lines above with:
//   var points = ee.FeatureCollection('projects/YOUR-PROJECT/assets/YOUR_FILE');

// sampleRegions looks up the image at every point. scale: 10 asks for the
// real 10 m pixels. Each point gains 64 new columns, A00 to A63.
var sampled = latest.sampleRegions({
  collection: points,
  scale: 10,
  geometries: true          // keep the coordinates in the result
});
print('Embeddings at the points', sampled);

Export.table.toDrive({
  collection: sampled,
  description: 'embeddings_at_points',
  fileFormat: 'CSV'
});

// ---------------------------------------------------------------- B. a raster
// Do the sums before exporting. One square kilometre is 10,000 pixels. With
// 64 numbers per pixel that is about 2.6 MB per square kilometre, so a whole
// region runs to hundreds of gigabytes. Ask for only what you need: fewer
// bands, a smaller area or a coarser scale.
// Here: three bands for our 4 km box, about 1.7 MB.
Export.image.toDrive({
  image: latest.select(['A01', 'A16', 'A09']).toFloat(),
  description: 'coot_tha_latest_3bands',
  region: box,
  scale: 10,                // pixel size in metres
  crs: 'EPSG:32756',        // map projection: UTM zone 56 south
  maxPixels: 1e9,
  fileFormat: 'GeoTIFF'
});

Map.centerObject(box, 14);
Map.addLayer(latest.clip(box), {min: -0.3, max: 0.3, bands: ['A01', 'A16', 'A09']},
             'Embeddings 2024');
Map.addLayer(points, {color: 'white'}, 'Example points');
