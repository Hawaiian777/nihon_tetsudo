/// Japan Standard Time helpers.
///
/// Japan has no daylight-saving time, so JST is a fixed UTC+9 offset. All railway
/// calculations use [JstDate] / [ServiceTime] and never the device's local zone (§23).
library;

const Duration jstOffset = Duration(hours: 9);

/// Current instant expressed as a JST wall-clock DateTime (the returned value is a
/// UTC DateTime whose fields read as JST — use only for field access/formatting).
DateTime nowJst([DateTime? instant]) =>
    (instant ?? DateTime.now()).toUtc().add(jstOffset);

/// Converts a JST wall-clock reading back to a real UTC instant.
DateTime jstWallToUtc(DateTime jstWall) =>
    DateTime.utc(jstWall.year, jstWall.month, jstWall.day, jstWall.hour,
            jstWall.minute, jstWall.second)
        .subtract(jstOffset);

/// A calendar date in Japan (no time component).
class JstDate implements Comparable<JstDate> {
  final int year, month, day;
  const JstDate(this.year, this.month, this.day);

  factory JstDate.fromDateTime(DateTime jstWall) =>
      JstDate(jstWall.year, jstWall.month, jstWall.day);

  factory JstDate.today([DateTime? instant]) =>
      JstDate.fromDateTime(nowJst(instant));

  /// Parses GTFS `YYYYMMDD`.
  factory JstDate.parseGtfs(String s) {
    final t = s.trim();
    if (t.length != 8) throw FormatException('Bad GTFS date: $s');
    return JstDate(int.parse(t.substring(0, 4)), int.parse(t.substring(4, 6)),
        int.parse(t.substring(6, 8)));
  }

  /// Parses ISO `YYYY-MM-DD`.
  factory JstDate.parseIso(String s) {
    final p = s.split('-');
    return JstDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  DateTime get _utc => DateTime.utc(year, month, day);

  /// ISO weekday 1=Mon … 7=Sun.
  int get weekday => _utc.weekday;

  JstDate addDays(int n) => JstDate.fromDateTime(_utc.add(Duration(days: n)));

  int daysUntil(JstDate other) => other._utc.difference(_utc).inDays;

  String get gtfs =>
      '${year.toString().padLeft(4, '0')}${month.toString().padLeft(2, '0')}${day.toString().padLeft(2, '0')}';

  String get iso =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  /// Japanese weekday kanji: 月火水木金土日.
  String get weekdayJa => const ['月', '火', '水', '木', '金', '土', '日'][weekday - 1];
  String get weekdayEn =>
      const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1];

  /// Real UTC instant of service-time [seconds] on this service day.
  DateTime instantAt(int seconds) =>
      _utc.add(Duration(seconds: seconds)).subtract(jstOffset);

  @override
  int compareTo(JstDate o) => _utc.compareTo(o._utc);
  @override
  bool operator ==(Object o) =>
      o is JstDate && o.year == year && o.month == month && o.day == day;
  @override
  int get hashCode => Object.hash(year, month, day);
  @override
  String toString() => iso;
}

/// Japanese era (和暦) for the Reiwa period, used on the home screen and tickets.
String wareki(JstDate d) {
  // Reiwa began 2019-05-01.
  if (d.compareTo(const JstDate(2019, 5, 1)) >= 0) {
    final y = d.year - 2018;
    return '令和${y == 1 ? '元' : y}年${d.month}月${d.day}日';
  }
  final y = d.year - 1988;
  return '平成${y == 1 ? '元' : y}年${d.month}月${d.day}日';
}
