import 'dart:ui' show FontFeature;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';

/// Customisable neon status bar (§29): JST clock, connectivity, GPS, live
/// data, alerts, database status, travel monitoring. Expand / minimise / hide.
class NeonStatusBar extends StatefulWidget {
  const NeonStatusBar({super.key});
  @override
  State<NeonStatusBar> createState() => _NeonStatusBarState();
}

class _NeonStatusBarState extends State<NeonStatusBar> {
  late Timer _tick;
  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    if (s.statusBar == StatusBarMode.hidden) return const SizedBox.shrink();
    final n = Neon(s);
    final c = n.of(ColorKey.statusBar);
    final now = nowJst();
    final clock = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final expanded = s.statusBar == StatusBarMode.expanded;
    final outdated = app.packs.installed.any((p) => p.isExpired);

    Widget ind(IconData i, bool? ok, String tip) => Tooltip(
          message: tip,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(i, size: 16 * n.scale, color: ok == null ? n.dim : (ok ? c : n.status(DataStatus.cancelled))),
          ),
        );

    return GestureDetector(
      onTap: () => app.updateSettings(s.copyWith(statusBar: expanded ? StatusBarMode.minimized : StatusBarMode.expanded)),
      onLongPress: () => app.updateSettings(s.copyWith(statusBar: StatusBarMode.hidden)),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: expanded ? 5 : 2),
        decoration: BoxDecoration(
          color: absoluteBlack,
          border: Border(bottom: BorderSide(color: c, width: s.borderWidth)),
          boxShadow: n.glow(c, strength: 0.5),
        ),
        child: Row(children: [
          Text('JST $clock',
              style: TextStyle(color: n.of(ColorKey.clocks), fontWeight: FontWeight.bold,
                  fontSize: (expanded ? 13 : 11) * n.scale, fontFeatures: const [FontFeature.tabularFigures()])),
          const Spacer(),
          if (expanded) ...[
            ind(app.online == false ? Icons.wifi_off : Icons.wifi, app.online, app.pick('通信', 'Internet')),
            ind(
                app.location.state == GpsState.ok ? Icons.gps_fixed : Icons.gps_off,
                app.location.state == GpsState.off ? null : app.location.state == GpsState.ok,
                'GPS: ${app.location.state.name}'),
            ind(Icons.sensors, app.settings.liveData ? (app.lastLiveFetch != null ? true : null) : null,
                app.pick('ライブ情報', 'Live data')),
            ind(Icons.storage, app.hasStations ? !outdated : false,
                outdated ? app.pick('データ期限切れ', 'Data outdated') : app.pick('データ', 'Database')),
            if (app.monitoring) ind(Icons.train, true, app.pick('乗車中モニタリング', 'Travel monitoring')),
          ],
          if (app.activeAlerts > 0)
            Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                  border: Border.all(color: n.of(ColorKey.notifications)), borderRadius: BorderRadius.circular(10)),
              child: Text('⚠ ${app.activeAlerts}',
                  style: TextStyle(color: n.of(ColorKey.notifications), fontSize: 11 * n.scale)),
            ),
        ]),
      ),
    );
  }
}
