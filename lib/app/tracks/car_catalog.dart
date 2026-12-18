/// Car names by game car id, the telemetry `carCode` (`assets/data/cars.csv`).
class CarCatalog {
  const CarCatalog(this._names);

  static const empty = CarCatalog({});

  final Map<int, String> _names;

  String? nameOf(int? carCode) => carCode == null ? null : _names[carCode];

  int get length => _names.length;

  /// Columns `ID` and `Name`, found by header; null when not a car list.
  static CarCatalog? tryParse(String csv) {
    final lines = csv
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) return null;
    final header = lines.first.split(',').map((h) => h.trim()).toList();
    final idCol = header.indexOf('ID');
    final nameCol = header.indexOf('Name');
    if (idCol < 0 || nameCol < 0) return null;
    final names = <int, String>{};
    for (final line in lines.skip(1)) {
      final cells = line.split(',');
      if (cells.length <= idCol || cells.length <= nameCol) continue;
      final id = int.tryParse(cells[idCol].trim());
      final name = cells[nameCol].trim();
      if (id != null && name.isNotEmpty) names[id] = name;
    }
    return names.isEmpty ? null : CarCatalog(names);
  }
}
