/// Session name for the log file: `<track>_<laps or minutes>_<date>`.
String sessionName({
  required String trackName,
  required bool timeRace,
  required int laps,
  required Duration raceTime,
  required DateTime date,
}) {
  // Plain letters for the file name: Nürburgring, Autódromo.
  const accents = {
    'á': 'a',
    'à': 'a',
    'é': 'e',
    'è': 'e',
    'í': 'i',
    'ó': 'o',
    'ö': 'o',
    'ú': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
    'Š': 'S',
    'š': 's',
  };
  final plain = trackName.split('').map((c) => accents[c] ?? c).join();
  final track = plain
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final length = timeRace ? '${raceTime.inMinutes}min' : '${laps}L';
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp =
      '${date.year}${two(date.month)}${two(date.day)}_'
      '${two(date.hour)}${two(date.minute)}${two(date.second)}';
  return '${track.isEmpty ? 'session' : track}_${length}_$stamp';
}
