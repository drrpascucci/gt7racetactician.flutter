import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'track_catalog.dart';

/// The track list shipped with the app (`assets/data/tracks.csv`).
///
/// It changes a few times a year at most: a new copy comes with a new app
/// version.
class TrackCatalogRepository {
  TrackCatalogRepository({Future<String> Function()? loadBundled})
    : _loadBundled = loadBundled ?? (() => rootBundle.loadString(bundledAsset));

  static const bundledAsset = 'assets/data/tracks.csv';

  final Future<String> Function() _loadBundled;

  final ValueNotifier<TrackCatalog> catalog = ValueNotifier(TrackCatalog.empty);

  Future<TrackCatalog> load() async {
    try {
      catalog.value =
          TrackCatalog.tryParse(await _loadBundled()) ?? TrackCatalog.empty;
    } catch (error) {
      debugPrint('Track list load failed: $error');
    }
    return catalog.value;
  }
}
