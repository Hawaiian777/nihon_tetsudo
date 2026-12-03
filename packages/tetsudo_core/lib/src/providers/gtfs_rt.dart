/// Dependency-free GTFS-Realtime decoder (protobuf wire format) for the
/// fields the app uses: TripUpdates, VehiclePositions, Alerts (§21-B).
/// Works on the Dart VM and on the web (no 64-bit shifts on JS numbers).
library;

import 'dart:convert';
import 'dart:typed_data';

class _Reader {
  final Uint8List b;
  int p = 0;
  final int end;
  _Reader(this.b, [int start = 0, int? end])
      : p = start,
        end = end ?? b.length;

  bool get done => p >= end;

  /// Returns (low 32 bits as unsigned, full value as double-safe int when < 2^53).
  (int, int) varint() {
    var low = 0;
    var full = 0;
    var mul = 1;
    for (var i = 0; i < 10; i++) {
      if (p >= end) throw const FormatException('Truncated varint');
      final byte = b[p++];
      final v = byte & 0x7f;
      if (i < 5) {
        low = (low + v * _pow2(7 * i)) % 4294967296;
      }
      if (i < 8) full += v * mul;
      mul *= 128;
      if (byte & 0x80 == 0) break;
    }
    return (low, full);
  }

  static int _pow2(int n) {
    var r = 1;
    for (var i = 0; i < n; i++) {
      r *= 2;
    }
    return r;
  }

  int int32() {
    final (low, _) = varint();
    return low >= 2147483648 ? low - 4294967296 : low;
  }

  int uint64() => varint().$2;

  double float32() {
    final v = ByteData.sublistView(b, p, p + 4).getFloat32(0, Endian.little);
    p += 4;
    return v;
  }

  _Reader sub() {
    final (len, _) = varint();
    final r = _Reader(b, p, p + len);
    p += len;
    return r;
  }

  String str() {
    final (len, _) = varint();
    final s = utf8.decode(b.sublist(p, p + len), allowMalformed: true);
    p += len;
    return s;
  }

  void skip(int wire) {
    switch (wire) {
      case 0:
        varint();
      case 1:
        p += 8;
      case 2:
        final (len, _) = varint();
        p += len;
      case 5:
        p += 4;
      default:
        throw FormatException('Unsupported wire type $wire');
    }
  }

  /// Iterates (fieldNumber, wireType).
  Iterable<(int, int)> fields() sync* {
    while (!done) {
      final (key, _) = varint();
      yield (key >> 3, key & 7);
    }
  }
}

class RtStopTimeUpdate {
  int? stopSequence;
  String? stopId;
  int? arrivalDelay, departureDelay;
  int? arrivalTime, departureTime; // POSIX seconds
  bool skipped = false;
}

class RtTripUpdate {
  String? tripId, routeId, startDate, startTime;
  bool cancelled = false;
  int? delay;
  int? timestamp;
  final List<RtStopTimeUpdate> stops = [];
}

class RtVehicle {
  String? tripId, routeId, stopId, vehicleLabel;
  double? lat, lon, bearing;
  int? currentStopSequence, currentStatus, timestamp;
}

class RtAlert {
  final List<(int?, int?)> activePeriods = [];
  final List<String> routeIds = [], stopIds = [], tripIds = [], agencyIds = [];
  int? cause, effect;
  final Map<String, String> header = {}, description = {}, url = {};
}

class GtfsRtFeed {
  int? timestamp;
  final List<RtTripUpdate> tripUpdates = [];
  final List<RtVehicle> vehicles = [];
  final List<RtAlert> alerts = [];

  /// Safety limit on payload size (§31).
  static const int maxBytes = 32 * 1024 * 1024;

  static GtfsRtFeed decode(Uint8List bytes) {
    if (bytes.length > maxBytes) throw const FormatException('GTFS-RT payload too large');
    final f = GtfsRtFeed();
    final r = _Reader(bytes);
    for (final (n, w) in r.fields()) {
      if (n == 1 && w == 2) {
        final h = r.sub();
        for (final (hn, hw) in h.fields()) {
          if (hn == 3 && hw == 0) {
            f.timestamp = h.uint64();
          } else {
            h.skip(hw);
          }
        }
      } else if (n == 2 && w == 2) {
        _entity(r.sub(), f);
      } else {
        r.skip(w);
      }
    }
    return f;
  }

  static void _entity(_Reader r, GtfsRtFeed f) {
    for (final (n, w) in r.fields()) {
      if (n == 3 && w == 2) {
        f.tripUpdates.add(_tripUpdate(r.sub()));
      } else if (n == 4 && w == 2) {
        f.vehicles.add(_vehicle(r.sub()));
      } else if (n == 5 && w == 2) {
        f.alerts.add(_alert(r.sub()));
      } else {
        r.skip(w);
      }
    }
  }

  static void _tripDesc(_Reader r, void Function(String?, String?, String?, String?, int?) out) {
    String? trip, route, date, time;
    int? rel;
    for (final (n, w) in r.fields()) {
      switch ((n, w)) {
        case (1, 2):
          trip = r.str();
        case (2, 2):
          time = r.str();
        case (3, 2):
          date = r.str();
        case (4, 0):
          rel = r.int32();
        case (5, 2):
          route = r.str();
        default:
          r.skip(w);
      }
    }
    out(trip, route, date, time, rel);
  }

  static RtTripUpdate _tripUpdate(_Reader r) {
    final u = RtTripUpdate();
    for (final (n, w) in r.fields()) {
      switch ((n, w)) {
        case (1, 2):
          _tripDesc(r.sub(), (t, ro, d, ti, rel) {
            u.tripId = t;
            u.routeId = ro;
            u.startDate = d;
            u.startTime = ti;
            u.cancelled = rel == 3 || rel == 7;
          });
        case (2, 2):
          u.stops.add(_stu(r.sub()));
        case (4, 0):
          u.timestamp = r.uint64();
        case (5, 0):
          u.delay = r.int32();
        default:
          r.skip(w);
      }
    }
    return u;
  }

  static RtStopTimeUpdate _stu(_Reader r) {
    final s = RtStopTimeUpdate();
    (int?, int?) event(_Reader e) {
      int? delay, time;
      for (final (n, w) in e.fields()) {
        if (n == 1 && w == 0) {
          delay = e.int32();
        } else if (n == 2 && w == 0) {
          time = e.uint64();
        } else {
          e.skip(w);
        }
      }
      return (delay, time);
    }

    for (final (n, w) in r.fields()) {
      switch ((n, w)) {
        case (1, 0):
          s.stopSequence = r.int32();
        case (2, 2):
          final (d, t) = event(r.sub());
          s.arrivalDelay = d;
          s.arrivalTime = t;
        case (3, 2):
          final (d, t) = event(r.sub());
          s.departureDelay = d;
          s.departureTime = t;
        case (4, 2):
          s.stopId = r.str();
        case (5, 0):
          s.skipped = r.int32() == 1;
        default:
          r.skip(w);
      }
    }
    return s;
  }

  static RtVehicle _vehicle(_Reader r) {
    final v = RtVehicle();
    for (final (n, w) in r.fields()) {
      switch ((n, w)) {
        case (1, 2):
          _tripDesc(r.sub(), (t, ro, _, __, ___) {
            v.tripId = t;
            v.routeId = ro;
          });
        case (2, 2):
          final pr = r.sub();
          for (final (pn, pw) in pr.fields()) {
            if (pw == 5 && pn == 1) {
              v.lat = pr.float32();
            } else if (pw == 5 && pn == 2) {
              v.lon = pr.float32();
            } else if (pw == 5 && pn == 3) {
              v.bearing = pr.float32();
            } else {
              pr.skip(pw);
            }
          }
        case (3, 0):
          v.currentStopSequence = r.int32();
        case (4, 0):
          v.currentStatus = r.int32();
        case (5, 0):
          v.timestamp = r.uint64();
        case (7, 2):
          v.stopId = r.str();
        case (8, 2):
          final vd = r.sub();
          for (final (vn, vw) in vd.fields()) {
            if (vn == 2 && vw == 2) {
              v.vehicleLabel = vd.str();
            } else {
              vd.skip(vw);
            }
          }
        default:
          r.skip(w);
      }
    }
    return v;
  }

  static Map<String, String> _translated(_Reader r) {
    final out = <String, String>{};
    for (final (n, w) in r.fields()) {
      if (n == 1 && w == 2) {
        final t = r.sub();
        String? text, lang;
        for (final (tn, tw) in t.fields()) {
          if (tn == 1 && tw == 2) {
            text = t.str();
          } else if (tn == 2 && tw == 2) {
            lang = t.str();
          } else {
            t.skip(tw);
          }
        }
        if (text != null) out[lang ?? ''] = text;
      } else {
        r.skip(w);
      }
    }
    return out;
  }

  static RtAlert _alert(_Reader r) {
    final a = RtAlert();
    for (final (n, w) in r.fields()) {
      switch ((n, w)) {
        case (1, 2):
          final tr = r.sub();
          int? s, e;
          for (final (tn, tw) in tr.fields()) {
            if (tn == 1 && tw == 0) {
              s = tr.uint64();
            } else if (tn == 2 && tw == 0) {
              e = tr.uint64();
            } else {
              tr.skip(tw);
            }
          }
          a.activePeriods.add((s, e));
        case (5, 2):
          final es = r.sub();
          for (final (en, ew) in es.fields()) {
            switch ((en, ew)) {
              case (1, 2):
                a.agencyIds.add(es.str());
              case (2, 2):
                a.routeIds.add(es.str());
              case (4, 2):
                _tripDesc(es.sub(), (t, _, __, ___, ____) {
                  if (t != null) a.tripIds.add(t);
                });
              case (5, 2):
                a.stopIds.add(es.str());
              default:
                es.skip(ew);
            }
          }
        case (6, 0):
          a.cause = r.int32();
        case (7, 0):
          a.effect = r.int32();
        case (8, 2):
          a.url.addAll(_translated(r.sub()));
        case (10, 2):
          a.header.addAll(_translated(r.sub()));
        case (11, 2):
          a.description.addAll(_translated(r.sub()));
        default:
          r.skip(w);
      }
    }
    return a;
  }
}
