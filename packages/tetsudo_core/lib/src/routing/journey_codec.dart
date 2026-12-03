/// Self-contained journey serialisation (saved journeys, history, tickets).
/// Trips are embedded so a saved ticket survives dataset updates (§32).
library;

import '../model/timetable.dart';
import '../time/jst.dart';
import 'journey.dart';

class JourneyCodec {
  static Map<String, Object?> encode(Journey j) => {
        'v': 1,
        'date': j.serviceDate.iso,
        'mt': j.minTransferDefault,
        'warn': j.warnings.map((w) => w.name).toList(),
        'legs': [
          for (final l in j.legs)
            switch (l) {
              RideLeg r => {
                  't': 'r',
                  'trip': r.trip.toJson(),
                  'b': r.boardIndex,
                  'a': r.alightIndex,
                },
              WalkLeg w => {
                  't': 'w',
                  'f': w.fromStation,
                  'to': w.toStation,
                  'd': w.departure,
                  's': w.seconds,
                },
            }
        ],
      };

  static Journey decode(Map<String, Object?> m) {
    final legs = <Leg>[];
    for (final raw in m['legs'] as List) {
      final l = (raw as Map).cast<String, Object?>();
      if (l['t'] == 'r') {
        legs.add(RideLeg(
          TimetableTrip.fromJson((l['trip'] as Map).cast<String, Object?>()),
          l['b'] as int,
          l['a'] as int,
        ));
      } else {
        legs.add(WalkLeg(l['f'] as String, l['to'] as String, l['d'] as int, l['s'] as int));
      }
    }
    return Journey(
      JstDate.parseIso(m['date'] as String),
      legs,
      minTransferDefault: m['mt'] as int? ?? 120,
      warnings: [
        for (final w in (m['warn'] as List? ?? const []))
          ...JourneyWarning.values.where((x) => x.name == w)
      ],
    );
  }
}
