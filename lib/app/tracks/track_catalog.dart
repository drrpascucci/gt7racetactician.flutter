/// One GT7 track layout, as listed in `tracks.csv`.
class TrackInfo {
  const TrackInfo({
    required this.id,
    required this.name,
    required this.lengthMeters,
  });

  /// The game's own course id.
  final int id;
  final String name;

  /// Official length of the layout; 0 when the list has none.
  final double lengthMeters;

  @override
  String toString() => 'TrackInfo($id $name ${lengthMeters}m)';
}

/// The track list (from ddm999/gt7info, `_data/db/course.csv`, MIT-0).
///
/// Columns are found by their header, so the source may add or reorder
/// columns without breaking the app. Only `ID` and `Name` are required.
class TrackCatalog {
  TrackCatalog(Iterable<TrackInfo> tracks)
    : tracks = List.unmodifiable(
        [...tracks]..sort((a, b) => a.name.compareTo(b.name)),
      ),
      _byId = {for (final t in tracks) t.id: t};

  static final TrackCatalog empty = TrackCatalog(const []);

  /// Every layout, by name.
  final List<TrackInfo> tracks;
  final Map<int, TrackInfo> _byId;

  TrackInfo? byId(int? id) => id == null ? null : _byId[id];

  bool get isEmpty => tracks.isEmpty;

  /// Parses the csv; null when it is not a track list at all (a server
  /// error page, a truncated download).
  static TrackCatalog? tryParse(String csv) {
    final lines = csv
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) return null;
    final header = lines.first.split(',').map((h) => h.trim()).toList();
    final idCol = header.indexOf('ID');
    final nameCol = header.indexOf('Name');
    final lengthCol = header.indexOf('Length');
    if (idCol < 0 || nameCol < 0) return null;
    final tracks = <TrackInfo>[];
    for (final line in lines.skip(1)) {
      final cells = line.split(',');
      if (cells.length <= idCol || cells.length <= nameCol) continue;
      final id = int.tryParse(cells[idCol].trim());
      final name = cells[nameCol].trim();
      if (id == null || name.isEmpty) continue;
      final length = lengthCol >= 0 && cells.length > lengthCol
          ? double.tryParse(cells[lengthCol].trim()) ?? 0
          : 0.0;
      tracks.add(TrackInfo(id: id, name: name, lengthMeters: length));
    }
    return tracks.isEmpty ? null : TrackCatalog(tracks);
  }
}
