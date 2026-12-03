import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import 'common.dart';

enum Highlight { fastest, cheapest, simplest }

class JourneyCard extends StatelessWidget {
  final Journey journey;
  final Set<Highlight> highlights;
  final VoidCallback? onTap;
  const JourneyCard(this.journey, {super.key, this.highlights = const {}, this.onTap});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final j = app.live.hasAny ? app.live.apply(journey) : journey;
    final fare = app.fareFor(j);
    final hc = highlights.isEmpty
        ? null
        : highlights.contains(Highlight.fastest)
            ? n.of(ColorKey.fastest)
            : highlights.contains(Highlight.cheapest)
                ? n.of(ColorKey.cheapest)
                : n.of(ColorKey.simplest);
    final status = j.rides.any((r) => r.cancelled)
        ? DataStatus.cancelled
        : j.rides.any((r) => r.status == DataStatus.delayed)
            ? DataStatus.delayed
            : j.rides.any((r) => r.status == DataStatus.live)
                ? DataStatus.live
                : DataStatus.scheduled;
    return NeonCard(
      color: hc,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          TimeText(j.departure, size: 24),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward, color: n.dim)),
          TimeText(j.arrival, role: ColorKey.arrivalTimes, size: 24),
          const Spacer(),
          StatusBadge(status, compact: true),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 12, runSpacing: 4, children: [
          _Meta(Icons.timer_outlined, ServiceTime.duration(j.duration, japanese: app.settings.ja)),
          _Meta(Icons.transfer_within_a_station, '${app.t('transfers')} ${j.transfers}'),
          _Meta(Icons.currency_yen, FareBreakdown.format(fare.total, japanese: app.settings.ja)),
          if (j.walkSeconds > 0) _Meta(Icons.directions_walk, ServiceTime.duration(j.walkSeconds)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final r in j.rides)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                border: Border.all(color: lineColor(app, r.trip.lineId)),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${r.trip.category.ja}${r.trip.named != null ? ' ${r.trip.named}' : ''}'
                '${r.trip.isThroughRunning ? ' ⇄' : ''}',
                style: TextStyle(fontSize: 12 * n.scale, color: n.of(ColorKey.routeInfo)),
              ),
            ),
        ]),
        if (highlights.isNotEmpty || j.warnings.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            if (highlights.contains(Highlight.fastest)) _Tag(app.pick('最速', 'Fastest'), n.of(ColorKey.fastest)),
            if (highlights.contains(Highlight.cheapest)) _Tag(app.pick('最安', 'Cheapest'), n.of(ColorKey.cheapest)),
            if (highlights.contains(Highlight.simplest)) _Tag(app.pick('乗換最少', 'Simplest'), n.of(ColorKey.simplest)),
            for (final w in j.warnings)
              _Tag('⚠ ${app.settings.ja ? w.ja : w.en}', n.status(DataStatus.delayed)),
          ]),
        ],
      ]),
    );
  }
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Meta(this.icon, this.text);
  @override
  Widget build(BuildContext context) {
    final n = neonOf(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15 * n.scale, color: n.dim),
      const SizedBox(width: 3),
      Text(text, style: TextStyle(fontSize: 13 * n.scale)),
    ]);
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: color.withAlpha(40), borderRadius: BorderRadius.circular(4)),
        child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
      );
}
