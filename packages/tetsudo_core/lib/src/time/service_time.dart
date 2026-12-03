/// Railway service time: seconds since midnight of the *service day*.
///
/// GTFS allows values past 24:00 (e.g. `24:30:00`, `25:15:00`) for trips that
/// start on one service day and run after midnight (§23). We keep that
/// representation everywhere and only convert to wall-clock for display.
library;

class ServiceTime {
  ServiceTime._();

  static const int day = 86400;

  /// Parses `H:MM:SS`, `HH:MM:SS` or `HH:MM`. Returns null for empty input.
  static int? parse(String? s) {
    if (s == null) return null;
    final t = s.trim();
    if (t.isEmpty) return null;
    final p = t.split(':');
    if (p.length < 2 || p.length > 3) {
      throw FormatException('Bad GTFS time: $s');
    }
    final h = int.parse(p[0]);
    final m = int.parse(p[1]);
    final sec = p.length == 3 ? int.parse(p[2]) : 0;
    if (h < 0 || m < 0 || m > 59 || sec < 0 || sec > 59) {
      throw FormatException('Bad GTFS time: $s');
    }
    return h * 3600 + m * 60 + sec;
  }

  /// GTFS-style string, keeping hours ≥ 24.
  static String gtfs(int t) {
    final h = t ~/ 3600, m = (t % 3600) ~/ 60, s = t % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  /// Wall-clock `HH:MM` (wraps past midnight). Negative values (previous
  /// service day's late trips shifted into today) are wrapped too.
  static String hhmm(int t) {
    var w = t % day;
    if (w < 0) w += day;
    final h = w ~/ 3600, m = (w % 3600) ~/ 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  /// True when the time falls after midnight of the service day.
  static bool isAfterMidnight(int t) => t >= day;

  /// Duration label like `1時間05分` / `1h 05m`.
  static String duration(int seconds, {bool japanese = false}) {
    final mins = (seconds / 60).round();
    final h = mins ~/ 60, m = mins % 60;
    if (japanese) return h > 0 ? '$h時間${m.toString().padLeft(2, '0')}分' : '$m分';
    return h > 0 ? '${h}h ${m.toString().padLeft(2, '0')}m' : '${m}m';
  }
}
