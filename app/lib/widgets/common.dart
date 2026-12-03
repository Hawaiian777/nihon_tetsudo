import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';

Neon neonOf(BuildContext context) => Neon(AppScope.of(context).settings);

/// Neon-bordered panel used everywhere (§3).
class NeonCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final Color? color;
  final bool selected;
  final VoidCallback? onTap;
  const NeonCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.symmetric(vertical: 6),
    this.color,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final n = neonOf(context);
    final body = AnimatedContainer(
      duration: n.anim(220),
      margin: margin,
      padding: padding,
      decoration: n.box(color: color, selected: selected),
      child: child,
    );
    if (onTap == null) return body;
    return InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: body);
  }
}

class SectionTitle extends StatelessWidget {
  final String ja, en;
  final Widget? trailing;
  const SectionTitle(this.ja, this.en, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Row(children: [
        Container(width: 4, height: 18 * n.scale, color: n.border),
        const SizedBox(width: 8),
        Expanded(
          child: Text(app.settings.ja ? ja : en,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// Status badge — colour + icon + text, never colour alone (§23).
class StatusBadge extends StatelessWidget {
  final DataStatus status;
  final String? detail;
  final bool compact;
  const StatusBadge(this.status, {super.key, this.detail, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final c = n.status(status);
    final label = app.settings.ja ? status.ja : status.en;
    return Semantics(
      label: '${status.en}${detail != null ? ', $detail' : ''}',
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 8, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: c, width: 1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(statusIcon(status), size: (compact ? 12 : 14) * n.scale, color: c),
          const SizedBox(width: 4),
          Text(detail == null ? label : '$label · $detail',
              style: TextStyle(color: c, fontSize: (compact ? 10 : 12) * n.scale, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

/// Source + update time line (§23: display source and last update).
class SourceLine extends StatelessWidget {
  final Provenance? source;
  const SourceLine(this.source, {super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = source;
    if (s == null) return const SizedBox.shrink();
    final when = s.fetchedAt?.toLocal();
    final ts = when == null
        ? ''
        : ' · ${app.pick('更新', 'updated')} ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';
    return Text('${app.pick('出典', 'Source')}: ${s.attribution}$ts',
        style: Theme.of(context).textTheme.bodySmall);
  }
}

/// Clock time with colour role.
class TimeText extends StatelessWidget {
  final int? sec;
  final ColorKey role;
  final double size;
  final bool strike;
  const TimeText(this.sec, {super.key, this.role = ColorKey.departureTimes, this.size = 18, this.strike = false});
  @override
  Widget build(BuildContext context) {
    final n = neonOf(context);
    return Text(
      sec == null ? '--:--' : ServiceTime.hhmm(sec!),
      style: TextStyle(
        fontFeatures: const [FontFeature.tabularFigures()],
        fontSize: size * n.scale,
        fontWeight: FontWeight.bold,
        color: strike ? n.dim : n.of(role),
        decoration: strike ? TextDecoration.lineThrough : null,
      ),
    );
  }
}

/// Banner shown wherever timetable coverage is missing (§4, §23).
class CoverageNotice extends StatelessWidget {
  final String? operatorName;
  final String? officialUrl;
  final VoidCallback? onOpen;
  const CoverageNotice({super.key, this.operatorName, this.officialUrl, this.onOpen});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    return NeonCard(
      color: n.status(DataStatus.unavailable),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const StatusBadge(DataStatus.unavailable),
          const SizedBox(width: 8),
          Expanded(child: Text(app.t('noTimetable'), style: const TextStyle(fontWeight: FontWeight.bold))),
        ]),
        const SizedBox(height: 6),
        Text(app.t('noTimetableDetail'), style: Theme.of(context).textTheme.bodySmall),
        if (onOpen != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.open_in_new),
            label: Text('${app.t('officialSite')}${operatorName != null ? ' — $operatorName' : ''}'),
          ),
        ],
      ]),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, detail;
  final Widget? action;
  const EmptyState(this.icon, this.title, this.detail, {super.key, this.action});
  @override
  Widget build(BuildContext context) {
    final n = neonOf(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56 * n.scale, color: n.border),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(detail, style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ]),
      ),
    );
  }
}

Color lineColor(AppState app, String lineId) {
  final n = Neon(app.settings);
  final c = app.lines[lineId]?.colorArgb;
  if (app.settings.officialLineColors && c != null) return Color(c);
  return n.of(ColorKey.railwayLines);
}
