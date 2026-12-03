/// Japanese national holidays (国民の祝日), computed algorithmically for
/// 2000–2099, including 振替休日 (substitute) and 国民の休日 (sandwiched days).
///
/// Equinox days use the standard astronomical approximation; the Cabinet
/// officially announces them each February, so verify far-future years.
library;

import 'jst.dart';

class JpHolidays {
  static final Map<int, Map<JstDate, String>> _cache = {};

  static Map<JstDate, String> forYear(int y) =>
      _cache.putIfAbsent(y, () => _compute(y));

  static String? nameOf(JstDate d) => forYear(d.year)[d];
  static bool isHoliday(JstDate d) => nameOf(d) != null;

  /// Day type used to pick timetables: 平日 / 土曜 / 日曜・祝日.
  static DayType dayType(JstDate d) {
    if (isHoliday(d) || d.weekday == DateTime.sunday) return DayType.sundayHoliday;
    if (d.weekday == DateTime.saturday) return DayType.saturday;
    return DayType.weekday;
  }

  static JstDate _nthMonday(int y, int month, int n) {
    var d = JstDate(y, month, 1);
    while (d.weekday != DateTime.monday) {
      d = d.addDays(1);
    }
    return d.addDays(7 * (n - 1));
  }

  static int _equinox(int y, double base) =>
      (base + 0.242194 * (y - 1980) - ((y - 1980) ~/ 4)).floor();

  static Map<JstDate, String> _compute(int y) {
    final h = <JstDate, String>{};
    void add(int m, int d, String n) => h[JstDate(y, m, d)] = n;

    add(1, 1, '元日');
    h[_nthMonday(y, 1, 2)] = '成人の日';
    add(2, 11, '建国記念の日');
    if (y >= 2020) add(2, 23, '天皇誕生日');
    if (y >= 1989 && y <= 2018) add(12, 23, '天皇誕生日');
    add(3, _equinox(y, 20.8431), '春分の日');
    add(4, 29, '昭和の日');
    add(5, 3, '憲法記念日');
    add(5, 4, 'みどりの日');
    add(5, 5, 'こどもの日');

    // Olympic-year special dates.
    if (y == 2020) {
      add(7, 23, '海の日');
      add(7, 24, 'スポーツの日');
      add(8, 10, '山の日');
    } else if (y == 2021) {
      add(7, 22, '海の日');
      add(7, 23, 'スポーツの日');
      add(8, 8, '山の日');
    } else {
      h[_nthMonday(y, 7, 3)] = '海の日';
      if (y >= 2016) add(8, 11, '山の日');
      h[_nthMonday(y, 10, 2)] = y >= 2020 ? 'スポーツの日' : '体育の日';
    }
    h[_nthMonday(y, 9, 3)] = '敬老の日';
    add(9, _equinox(y, 23.2488), '秋分の日');
    add(11, 3, '文化の日');
    add(11, 23, '勤労感謝の日');

    // 国民の休日: a weekday sandwiched between two holidays.
    final base = Set<JstDate>.of(h.keys);
    for (final d in base) {
      final mid = d.addDays(1);
      if (!base.contains(mid) &&
          base.contains(d.addDays(2)) &&
          mid.weekday != DateTime.sunday) {
        h[mid] = '国民の休日';
      }
    }

    // 振替休日: a holiday on Sunday moves to the next non-holiday day.
    final sorted = h.keys.toList()..sort();
    for (final d in sorted) {
      if (d.weekday == DateTime.sunday) {
        var s = d.addDays(1);
        while (h.containsKey(s)) {
          s = s.addDays(1);
        }
        if (s.year == y) h[s] = '振替休日';
      }
    }
    return h;
  }
}

enum DayType {
  weekday('平日', 'Weekday'),
  saturday('土曜', 'Saturday'),
  sundayHoliday('日曜・祝日', 'Sun/Holiday');

  final String ja, en;
  const DayType(this.ja, this.en);
}
