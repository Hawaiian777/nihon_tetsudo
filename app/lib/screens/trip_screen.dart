import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import '../widgets/station_name.dart';

/// Complete individual train information (§10).
class TripScreen extends StatelessWidget {
  final TimetableTrip trip;
  final int? focusIndex;
  const TripScreen({super.key, required this.trip, this.focusIndex});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final live = app.live.forTrip(trip);
    final today = JstDate.today();
    final nowSec = serviceSecondsNow(today);
    final first = trip.stops.first, last = trip.stops.last;
    final dist = (first.distM != null && last.distM != null) ? (last.distM! - first.distM!) : null;
    final reservation = trip.tags.contains(TrainCategory.shinkansen) || trip.tags.contains(TrainCategory.limitedExpress)
        ? app.pick('特急券・新幹線特急券が必要です。指定席の有無は公式サイトでご確認ください。',
            'A Limited Express / Shinkansen ticket is required. Check seat classes on the official site.')
        : app.pick('乗車券のみで乗車できる種別です（一部座席指定を除く）。',
            'Base fare only for this category (except optional reserved seats).');

    // Pass-through stations only when the line's station order is known (never invent times).
    final order = app.lines[trip.lineId]?.stationIds ?? const <String>[];
    final rows = <(TripStop?, String, bool)>[]; // (stop or null for pass, stationId, isPass)
    for (var i = 0; i < trip.stops.length; i++) {
      final s = trip.stops[i];
      rows.add((s, s.stationId, false));
      if (i < trip.stops.length - 1 && order.isNotEmpty) {
        final a = order.indexOf(s.stationId), b = order.indexOf(trip.stops[i + 1].stationId);
        if (a >= 0 && b >= 0 && (b - a).abs() > 1) {
          final step = b > a ? 1 : -1;
          for (var k = a + step; k != b; k += step) {
            rows.add((null, order[k], true));
          }
        }
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text('${trip.category.ja} ${trip.shortName}'.trim())),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        NeonCard(
          color: lineColor(app, trip.lineId),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${trip.named?.toString() ?? trip.shortName}  ${trip.headsign.isNotEmpty ? '${trip.headsign}${app.t('bound')}' : ''}',
                style: TextStyle(fontSize: 20 * n.scale, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final t in trip.tags) Chip(label: Text(app.settings.ja ? t.ja : t.en)),
            ]),
            Text([
              if (trip.trainNumber != null) '${app.pick('列車番号', 'Train No.')} ${trip.trainNumber}',
              for (final seg in trip.segments) '${app.operatorName(seg.operatorId)} ${app.lineName(seg.lineId)}',
            ].join('\n')),
            const SizedBox(height: 6),
            Text('${app.pick('所要時間', 'Duration')}: ${ServiceTime.duration(last.arr - first.dep, japanese: app.settings.ja)}'
                '${dist != null ? ' · ${(dist / 1000).toStringAsFixed(1)} km' : ''}'),
            if (trip.isThroughRunning)
              Text(app.pick('⇄ 直通運転：乗り換えなしで路線・会社が変わります', '⇄ Through-running: changes line/operator without changing trains')),
            const SizedBox(height: 6),
            Text(reservation, style: Theme.of(context).textTheme.bodySmall),
            Text(app.pick('座席種別：データなし', 'Seat classes: no data'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 6),
            Row(children: [
              StatusBadge(live == null
                  ? DataStatus.scheduled
                  : live.cancelled
                      ? DataStatus.cancelled
                      : (live.delaySec ?? 0) >= 60
                          ? DataStatus.delayed
                          : DataStatus.live),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  app.pick('現在位置：公式のライブ位置情報なし', 'Current location: no verified live position'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ]),
          ]),
        ),
        const SizedBox(height: 8),
        for (final (stop, sid, pass) in rows) _row(context, app, n, stop, sid, pass, live, nowSec),
        SourceLine(app.timetable?.source),
      ]),
    );
  }

  Widget _row(BuildContext context, AppState app, Neon n, TripStop? s, String sid, bool pass, TripLive? live, int nowSec) {
    final delay = live?.delayAt(sid) ?? 0;
    final visited = s != null && s.dep + delay < nowSec;
    final idx = s == null ? -1 : trip.stops.indexOf(s);
    final upcomingNext = s != null && !visited && (idx == 0 || trip.stops[idx - 1].dep + delay < nowSec);
    final color = pass ? n.dim : visited ? n.dim : n.of(ColorKey.stationNames);
    final remaining = s == null ? null : s.arr + delay - nowSec;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: upcomingNext ? n.box(selected: true, radius: 8) : null,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        SizedBox(
          width: 28,
          child: Icon(
            pass ? Icons.more_vert : visited ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 18 * n.scale,
            color: pass ? n.dim : visited ? n.dim : n.border,
          ),
        ),
        SizedBox(
          width: 64 * n.scale,
          child: pass
              ? Text(app.pick('通過', 'pass'), style: TextStyle(color: n.dim, fontSize: 12 * n.scale))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (s!.arr != s.dep) TimeText(s.arr, role: ColorKey.arrivalTimes, size: 13),
                  TimeText(s.dep, size: 15),
                  if (delay >= 60) Text('+${delay ~/ 60}${app.pick('分', 'm')}', style: TextStyle(color: n.status(DataStatus.delayed), fontSize: 11)),
                ]),
        ),
        Expanded(child: StationNameView(sid, size: pass ? 14 : 16, showCode: !pass, color: color)),
        if (s?.platform != null) Text(app.settings.ja ? '${s!.platform}番線' : 'P${s!.platform}', style: TextStyle(color: n.dim)),
        if (upcomingNext && remaining != null && remaining > 0)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text('${(remaining / 60).ceil()}${app.pick('分後', ' min')}', style: TextStyle(color: n.of(ColorKey.selected))),
          ),
      ]),
    );
  }
}
