// Step 2, recipe 3. A neighbourhood function: "what is around each pixel?"
//
// A 10 m pixel describes one tree crown. An owl responds to the patch of
// forest around it. A neighbourhood (or "focal") function replaces each
// pixel's value with a summary of the pixels near it, here their mean.
//
// The radius sets the scale you are asking about:
//   100 m   the stand of trees around a possible nest
//   1 km    the surrounding landscape

var dataset = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL');
var box = ee.Geometry.Rectangle([152.930, -27.495, 152.975, -27.465]);
var latest = dataset
    .filterDate('2024-01-01', '2025-01-01')
    .filterBounds(box)
    .mosaic();

// A kernel is the shape of the neighbourhood. This one is a circle with a
// radius of 100 metres.
var circle100m = ee.Kernel.circle({radius: 100, units: 'meters'});

// reduceNeighborhood applies a reducer (here the mean) inside the kernel,
// for every pixel and every band.
var mean100m = latest.reduceNeighborhood({
  reducer: ee.Reducer.mean(),
  kernel: circle100m
});
// It renames the bands A00_mean, A01_mean, ... so we put the old names back.
mean100m = mean100m.rename(latest.bandNames());

// The same again at the landscape scale.
var circle1km = ee.Kernel.circle({radius: 1000, units: 'meters'});
var mean1km = latest.reduceNeighborhood({
  reducer: ee.Reducer.mean(),
  kernel: circle1km
}).rename(latest.bandNames());

var vis = {min: -0.3, max: 0.3, bands: ['A01', 'A16', 'A09']};
Map.centerObject(box, 14);
Map.setOptions('SATELLITE');
Map.addLayer(latest.clip(box), vis, 'Each 10 m pixel');
Map.addLayer(mean100m.clip(box), vis, 'Mean within 100 m');
Map.addLayer(mean1km.clip(box), vis, 'Mean within 1 km');

// Things to know:
//  - Other reducers work the same way: ee.Reducer.stdDev() tells you how
//    mixed the neighbourhood is; ee.Reducer.sum() adds values up.
//  - A big radius at 10 m resolution is slow, because each pixel needs
//    thousands of neighbours. For a 1 km radius, export at a coarser scale
//    (for example 100 m) unless you really need 10 m.
//  - Other kernel shapes: ee.Kernel.square, ee.Kernel.gaussian.
