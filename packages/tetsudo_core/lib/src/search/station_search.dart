/// Station search across kanji, hiragana, katakana, rōmaji, English and
/// station codes (§6), plus nearest-station lookup (§24), entirely on-device.
library;

import '../model/network.dart';
import 'kana.dart';

class StationHit {
  final Station station;
  final int score; // lower is better
  final double? distanceM;
  const StationHit(this.station, this.score, [this.distanceM]);
}

class StationIndex {
  final List<Station> stations;
  final Map<String, Station> byId;
  final List<List<String>> _keys; // parallel to stations
  final Map<String, List<Station>> _byCode;

  StationIndex(this.stations)
      : byId = {for (final s in stations) s.id: s},
        _keys = [for (final s in stations) _keysFor(s)],
        _byCode = _codeIndex(stations);

  static List<String> _keysFor(Station s) {
    final n = s.name;
    return {
      Kana.searchKey(n.kanji),
      if (n.kana != null) Kana.searchKey(n.kana!),
      if (n.kana != null) Kana.romajiKey(n.kana!),
      if (n.romaji != null) Kana.searchKey(n.romaji!),
      if (n.english != null) Kana.searchKey(n.english!),
    }.where((k) => k.isNotEmpty).toList();
  }

  static Map<String, List<Station>> _codeIndex(List<Station> st) {
    final m = <String, List<Station>>{};
    for (final s in st) {
      for (final c in s.codes) {
        m.putIfAbsent(c.toUpperCase().replaceAll('-', ''), () => []).add(s);
      }
    }
    return m;
  }

  /// Ranked search. Exact > prefix > contains; ties broken by number of lines
  /// (bigger stations first) so 「札幌」 beats 「札幌貨物ターミナル」.
  List<StationHit> search(String query, {int limit = 30, LatLng? near}) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final hits = <StationHit>[];
    final seen = <String>{};

    final code = Kana.toHalfWidth(q).toUpperCase().replaceAll('-', '').replaceAll(' ', '');
    for (final s in _byCode[code] ?? const <Station>[]) {
      if (seen.add(s.id)) hits.add(StationHit(s, 0));
    }

    final qk = Kana.searchKey(q);
    final qr = Kana.isKanaOnly(q) ? Kana.romajiKey(q) : null;
    for (var i = 0; i < stations.length; i++) {
      final s = stations[i];
      if (seen.contains(s.id)) continue;
      var best = 1 << 30;
      for (final k in _keys[i]) {
        for (final needle in [qk, if (qr != null) qr]) {
          int sc;
          if (k == needle) {
            sc = 1;
          } else if (k.startsWith(needle)) {
            sc = 10 + (k.length - needle.length);
          } else if (k.contains(needle)) {
            sc = 100 + k.indexOf(needle);
          } else {
            continue;
          }
          if (sc < best) best = sc;
        }
      }
      if (best < (1 << 30)) {
        best = best * 10 - s.lineIds.length.clamp(0, 9);
        double? d;
        if (near != null && s.location != null) d = near.distanceTo(s.location!);
        hits.add(StationHit(s, best, d));
        seen.add(s.id);
      }
    }
    hits.sort((a, b) {
      final c = a.score.compareTo(b.score);
      if (c != 0) return c;
      if (a.distanceM != null && b.distanceM != null) return a.distanceM!.compareTo(b.distanceM!);
      return a.station.name.kanji.length.compareTo(b.station.name.kanji.length);
    });
    return hits.take(limit).toList();
  }

  /// Nearest stations to [p], optionally filtered (JR only, subway only, …).
  List<StationHit> nearest(LatLng p, {int limit = 10, bool Function(Station)? where, double maxM = 50000}) {
    final out = <StationHit>[];
    for (final s in stations) {
      if (s.location == null) continue;
      if (where != null && !where(s)) continue;
      // Cheap bounding-box reject before haversine (~0.5° ≈ 55 km).
      if ((s.location!.lat - p.lat).abs() > 0.5 || (s.location!.lon - p.lon).abs() > 0.7) continue;
      final d = p.distanceTo(s.location!);
      if (d <= maxM) out.add(StationHit(s, d.round(), d));
    }
    out.sort((a, b) => a.distanceM!.compareTo(b.distanceM!));
    return out.take(limit).toList();
  }

  /// Stations sharing a kanji name (e.g. several 「大沼」) — UI must disambiguate.
  List<Station> homonyms(Station s) =>
      stations.where((o) => o.id != s.id && o.name.kanji == s.name.kanji).toList();
}

/// Rough walking estimate when no pedestrian routing data exists: straight-line
/// distance × 1.3 detour factor at 80 m/min. Always shown as ESTIMATED (§24).
int estimatedWalkSeconds(double straightLineM) => (straightLineM * 1.3 / 80 * 60).round();

/// 「小樽駅」「小樽」「小樽（北海道）」 → 「小樽」 for cross-provider matching.
String normalizeStationName(String s) {
  var t = Kana.toHalfWidth(s).trim();
  t = t.replaceAll(RegExp(r'\s*[（(][^）)]*[）)]$'), '').trim();
  if (t.length > 1 && t.endsWith('駅')) t = t.substring(0, t.length - 1);
  return t;
}

/// Merges stations from several providers (§22): same kanji name within
/// [radiusM] are one station; providers listed earlier win field conflicts.
class StationMerger {
  final double radiusM;
  StationMerger({this.radiusM = 400});

  final List<String> conflicts = [];

  /// Returns merged list and an alias map (provider id → canonical id).
  (List<Station>, Map<String, String>) merge(List<List<Station>> providers) {
    final out = <Station>[];
    final alias = <String, String>{};
    final byName = <String, List<int>>{};
    for (final list in providers) {
      for (final s in list) {
        final key = normalizeStationName(s.name.kanji);
        final candidates = byName[key] ?? const <int>[];
        int? match;
        for (final idx in candidates) {
          final o = out[idx];
          if (o.location == null || s.location == null ||
              o.location!.distanceTo(s.location!) <= radiusM) {
            match = idx;
            break;
          }
        }
        if (match == null) {
          byName.putIfAbsent(key, () => []).add(out.length);
          out.add(s);
          alias[s.id] = s.id;
        } else {
          final o = out[match];
          if (o.name.kana != null && s.name.kana != null && o.name.kana != s.name.kana &&
              o.name.kana != s.name.kana!.replaceFirst(RegExp(r'えき$'), '')) {
            conflicts.add('${o.name.kanji}: reading ${o.name.kana} (${o.id}) vs ${s.name.kana} (${s.id})');
          }
          out[match] = _combine(o, s);
          alias[s.id] = o.id;
        }
      }
    }
    return (out, alias);
  }

  Station _combine(Station a, Station b) {
    StationName n = a.name;
    var bKana = b.name.kana;
    // 「甲駅／こうえき」 merged into 「甲」 → 「こう」 (drop the 駅 reading too).
    if (bKana != null && b.name.kanji.endsWith('駅') && !n.kanji.endsWith('駅') &&
        bKana.endsWith('えき') && bKana.length > 2) {
      bKana = bKana.substring(0, bKana.length - 2);
    }
    if (n.kana == null && bKana != null) {
      n = StationName(kanji: n.kanji, kana: bKana, kanaQuality: b.name.kanaQuality,
          romaji: n.romaji ??
              (b.name.romajiQuality == ReadingQuality.derived ? Kana.toRomaji(bKana) : b.name.romaji),
          romajiQuality: n.romaji != null ? n.romajiQuality : b.name.romajiQuality,
          english: n.english ?? b.name.english);
    } else if (n.english == null && b.name.english != null) {
      n = StationName(kanji: n.kanji, kana: n.kana, kanaQuality: n.kanaQuality,
          romaji: n.romaji ?? b.name.romaji, romajiQuality: n.romaji != null ? n.romajiQuality : b.name.romajiQuality,
          english: b.name.english);
    }
    return Station(
      id: a.id,
      name: n,
      location: a.location ?? b.location,
      lineIds: {...a.lineIds, ...b.lineIds}.toList(),
      operatorIds: {...a.operatorIds, ...b.operatorIds}.toList(),
      codes: {...a.codes, ...b.codes}.toList(),
      prefecture: a.prefecture ?? b.prefecture,
      region: a.region != Region.unknown ? a.region : b.region,
      minTransferSec: a.minTransferSec ?? b.minTransferSec,
      wikidataId: a.wikidataId ?? b.wikidataId,
      officialUrl: a.officialUrl ?? b.officialUrl,
    );
  }
}
