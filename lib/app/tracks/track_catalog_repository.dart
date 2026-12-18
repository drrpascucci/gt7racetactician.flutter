import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'car_catalog.dart';
import 'track_catalog.dart';

/// The track and car lists shipped with the app (`assets/data/`, sources in
/// `assets/data/SOURCES.md`).
///
/// It changes a few times a year at most: a new copy comes with a new app
/// version.
class TrackCatalogRepository {
  TrackCatalogRepository({
    Future<String> Function()? loadBundled,
    Future<String> Function()? loadCars,
  }) : _loadBundled =
           loadBundled ?? (() => rootBundle.loadString(bundledAsset)),
       _loadCars = loadCars ?? (() => rootBundle.loadString(carsAsset));

  static const bundledAsset = 'assets/data/tracks.csv';
  static const carsAsset = 'assets/data/cars.csv';

  final Future<String> Function() _loadBundled;
  final Future<String> Function() _loadCars;

  final ValueNotifier<CarCatalog> cars = ValueNotifier(CarCatalog.empty);

  final ValueNotifier<TrackCatalog> catalog = ValueNotifier(TrackCatalog.empty);

  Future<TrackCatalog> load() async {
    try {
      catalog.value =
          TrackCatalog.tryParse(await _loadBundled()) ?? TrackCatalog.empty;
    } catch (error) {
      debugPrint('Track list load failed: $error');
    }
    try {
      cars.value = CarCatalog.tryParse(await _loadCars()) ?? CarCatalog.empty;
    } catch (error) {
      debugPrint('Car list load failed: $error');
    }
    return catalog.value;
  }
}
