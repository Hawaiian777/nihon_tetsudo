import 'package:tetsudo_core/tetsudo_core.dart';

/// Downloads an allow-listed ODPT operator's stations, railways and train
/// timetables and converts them into a *personal* offline pack (§21-A).
/// CC BY data may be redistributed; Basic-Licence data stays on this device
/// and expires after [validDays] so it is refreshed rather than kept forever.
Future<DataPack> buildOdptPack(OdptClient client, OdptOperatorInfo op,
    {int validDays = 14, void Function(String step)? onStep}) async {
  final needsKey = op.needsKey;
  onStep?.call('odpt:Railway');
  final railways = await client.query('odpt:Railway', {'odpt:operator': op.odptId}, needsKey: needsKey);
  onStep?.call('odpt:Station');
  final stationRows = await client.query('odpt:Station', {'odpt:operator': op.odptId}, needsKey: needsKey);
  const conv = OdptTimetableConverter();
  final stations = conv.stations(stationRows);

  final lines = <Line>[];
  final ttRows = <Map<String, Object?>>[];
  for (final r in railways) {
    final id = r['owl:sameAs'] as String;
    final title = r['odpt:railwayTitle'];
    final order = [
      for (final o in (r['odpt:stationOrder'] as List? ?? const []))
        (o as Map)['odpt:station'] as String
    ];
    final colorHex = (r['odpt:color'] as String?)?.replaceAll('#', '');
    final color = colorHex == null ? null : int.tryParse(colorHex, radix: 16);
    lines.add(Line(
      id: id,
      operatorId: op.odptId,
      nameJa: (title is Map ? title['ja'] as String? : null) ?? (r['dc:title'] as String? ?? id),
      nameEn: title is Map ? title['en'] as String? : null,
      colorArgb: color == null ? null : 0xFF000000 | color,
      stationIds: order,
    ));
    onStep?.call(id);
    ttRows.addAll(await client.query('odpt:TrainTimetable', {'odpt:railway': id}, needsKey: needsKey));
  }

  final today = JstDate.today();
  final tt = conv.timetable(ttRows,
      feedId: 'odpt-${op.odptId.split(':').last}', op: op, validFrom: today, validTo: today.addDays(validDays));
  // Station → line membership from railway station orders.
  final byStation = <String, Set<String>>{};
  for (final l in lines) {
    for (final s in l.stationIds) {
      byStation.putIfAbsent(s, () => {}).add(l.id);
    }
  }
  final withLines = [
    for (final s in stations)
      Station(
        id: s.id, name: s.name, location: s.location, codes: s.codes, region: s.region,
        lineIds: {...s.lineIds, ...?byStation[s.id]}.toList(),
        operatorIds: s.operatorIds.isEmpty ? [op.odptId] : s.operatorIds,
      )
  ];
  return DataPack(
    meta: PackMeta(
      id: 'odpt:${op.odptId}',
      titleJa: '時刻表: ${op.nameJa}（ODPT）',
      titleEn: 'Timetable: ${op.nameEn} (ODPT)',
      region: Region.kanto,
      version: today.iso,
      builtAt: DateTime.now().toUtc(),
      validUntil: today.addDays(validDays),
      sources: [tt.source],
      redistributable: op.licence.startsWith('CC BY'),
    ),
    operators: [Operator(id: op.odptId, nameJa: op.nameJa, nameEn: op.nameEn, icArea: 'Suica/PASMO')],
    lines: lines,
    stations: withLines,
    timetable: tt,
  );
}
