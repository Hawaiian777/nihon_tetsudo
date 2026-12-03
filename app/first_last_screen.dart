import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/official_links.dart';
import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import '../widgets/journey_card.dart';
import 'journey_detail_screen.dart';
import 'route_search_screen.dart';

/// 始発・終電 finder (§8).
class FirstLastScreen extends StatefulWidget {
  final bool first;
  const FirstLastScreen({super.key, required this.first});
  @override
  State<FirstLastScreen> createState() => _FirstLastScreenState();
}

class _FirstLastScreenState extends State<FirstLastScreen> {
  FirstLastResult? _r;

  void _run(AppState app) {
    final d = app.draft;
    final p = app.planner;
    if (!d.ready || p == null) return;
    setState(() {
      _r = p.firstLast(
        origins: [d.from!],
        destinations: [d.to!],
        date: d.mode == SearchMode.departNow ? JstDate.today() : d.date,
        fromSec: widget.first ? 0 : serviceSecondsNow(JstDate.today()),
        filter: d.filterOverride ?? (app.settings.filter.mode == FilterMode.all ? null : app.settings.filter),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final r = _r;
    Widget item(String ja, String en, Journey? j) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionTitle(ja, en),
          if (j == null)
            Text(app.pick('該当なし / 確認できません', 'None found / cannot be confirmed'),
                style: Theme.of(context).textTheme.bodySmall)
          else
            JourneyCard(j, onTap: () => openJourney(context, j)),
        ]);

    return Scaffold(
      appBar: AppBar(title: Text(widget.first ? '始発 First Train' : '終電 Last Train')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const SearchForm(compact: true),
        FilledButton.icon(
          icon: Icon(widget.first ? Icons.wb_twilight : Icons.nightlight_round),
          label: Text(widget.first ? app.t('firstTrain') : app.t('lastTrain')),
          onPressed: app.draft.ready ? () => _run(app) : null,
        ),
        if (app.planner == null && app.draft.ready) ...[
          const SizedBox(height: 8),
          Builder(builder: (_) {
            final opName = app.station(app.draft.from)?.operatorIds.map(app.operatorName).firstOrNull;
            final links = opName == null ? null : linksForOperatorName(opName);
            return CoverageNotice(operatorName: links?.nameJa, onOpen: links == null ? null : () => openUrl(links.home));
          }),
        ],
        if (r != null) ...[
          if (r.warnings.isNotEmpty)
            NeonCard(
              color: n.status(DataStatus.delayed),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final w in r.warnings) Text('⚠ ${app.settings.ja ? w.ja : w.en}'),
              ]),
            ),
          if (widget.first) ...[
            item('始発（最も早い到着）', 'First available', r.firstAny),
            item('始発の直通列車', 'First direct train', r.firstDirect),
          ] else ...[
            item('終電（目的地に到着できる最終）', 'Last departure that reaches the destination', r.lastAny),
            item('最終の直通列車', 'Last direct train', r.lastDirect),
            item('最終の新幹線', 'Last Shinkansen', r.lastShinkansen),
            item('最終の空港連絡列車', 'Last airport train', r.lastAirport),
            if (r.lastFiltered != null) item('選択した種別での最終', 'Last with selected categories', r.lastFiltered),
          ],
          const SizedBox(height: 10),
          Text(app.pick('終電は目的地に実際に到着できる列車で判定しています。', 'Last trains are checked against actually reaching the destination.'),
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ]),
    );
  }
}
