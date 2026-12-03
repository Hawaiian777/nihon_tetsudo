/// Calendar (ICS / Google Calendar) and plain-text itinerary export (§27).
library;

import '../model/network.dart';
import '../routing/journey.dart';
import '../time/service_time.dart';

String _icsTime(DateTime utc) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${utc.year}${two(utc.month)}${two(utc.day)}T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

String _esc(String s) =>
    s.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\n', '\\n');

typedef StationNamer = String Function(String stationId);

/// RFC 5545 calendar with one event per train ride.
String journeyToIcs(Journey j, StationNamer name, {String prodId = '-//NihonTetsudo//1.0//JA'}) {
  final b = StringBuffer()
    ..writeln('BEGIN:VCALENDAR')
    ..writeln('VERSION:2.0')
    ..writeln('PRODID:$prodId')
    ..writeln('CALSCALE:GREGORIAN');
  final stamp = _icsTime(DateTime.now().toUtc());
  var i = 0;
  for (final r in j.rides) {
    final start = j.serviceDate.instantAt(r.departure);
    final end = j.serviceDate.instantAt(r.arrival);
    final title = '${r.trip.shortName.isNotEmpty ? r.trip.shortName : r.trip.category.ja} '
        '${name(r.fromStation)}→${name(r.toStation)}';
    final desc = [
      '${r.trip.category.ja} / ${r.trip.category.en}',
      if (r.trip.headsign.isNotEmpty) '${r.trip.headsign}行',
      if (r.departurePlatform != null) '発車番線 Platform ${r.departurePlatform}',
      'Personal itinerary — not a ticket. Times: published timetable (SCHEDULED).',
    ].join('\n');
    b
      ..writeln('BEGIN:VEVENT')
      ..writeln('UID:${j.signature.hashCode.toUnsigned(32)}-${i++}@nihon-tetsudo')
      ..writeln('DTSTAMP:$stamp')
      ..writeln('DTSTART:${_icsTime(start)}')
      ..writeln('DTEND:${_icsTime(end)}')
      ..writeln('SUMMARY:${_esc(title)}')
      ..writeln('LOCATION:${_esc(name(r.fromStation))}')
      ..writeln('DESCRIPTION:${_esc(desc)}')
      ..writeln('END:VEVENT');
  }
  b.writeln('END:VCALENDAR');
  return b.toString().replaceAll('\n', '\r\n');
}

/// Google Calendar "add event" URL covering the whole journey.
Uri googleCalendarUrl(Journey j, StationNamer name) {
  final start = j.serviceDate.instantAt(j.departure);
  final end = j.serviceDate.instantAt(j.arrival);
  return Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': '${name(j.originId)} → ${name(j.destinationId)}',
    'dates': '${_icsTime(start)}/${_icsTime(end)}',
    'details': journeyToText(j, name),
  });
}

/// Human-readable itinerary for sharing/printing.
String journeyToText(Journey j, StationNamer name, {bool japanese = true}) {
  final b = StringBuffer();
  b.writeln('${j.serviceDate.iso}（${j.serviceDate.weekdayJa}） ${name(j.originId)} → ${name(j.destinationId)}');
  b.writeln('${ServiceTime.hhmm(j.departure)} → ${ServiceTime.hhmm(j.arrival)} '
      '(${ServiceTime.duration(j.duration, japanese: japanese)}, ${japanese ? '乗換' : 'transfers'} ${j.transfers})');
  for (final l in j.legs) {
    if (l is RideLeg) {
      b.writeln('  ${ServiceTime.hhmm(l.departure)} ${name(l.fromStation)}'
          '${l.departurePlatform != null ? ' [${l.departurePlatform}]' : ''}');
      b.writeln('    ${l.trip.shortName.isNotEmpty ? l.trip.shortName : l.trip.category.ja}'
          '${l.trip.headsign.isNotEmpty ? ' (${l.trip.headsign})' : ''}');
      b.writeln('  ${ServiceTime.hhmm(l.arrival)} ${name(l.toStation)}');
    } else if (l is WalkLeg) {
      b.writeln('    ${japanese ? '徒歩' : 'Walk'} ${ServiceTime.duration(l.seconds, japanese: japanese)}');
    }
  }
  b.writeln(japanese ? '※時刻表データに基づく予定です。' : '* Based on published timetables.');
  return b.toString();
}

/// Station display helper: 「小樽（おたる）」.
String stationLabel(Station? s, String fallback) =>
    s == null ? fallback : (s.name.kana != null ? '${s.name.kanji}（${s.name.kana}）' : s.name.kanji);
