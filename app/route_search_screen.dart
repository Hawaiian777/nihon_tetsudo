import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/official_links.dart';
import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../state/search_draft.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import '../widgets/journey_card.dart';
import '../widgets/station_name.dart';
import '../widgets/station_picker.dart';
import 'journey_detail_screen.dart';
import 'trains_screen.dart';

/// Route search form (§6). Compact on Home, full on the Route Search screen.
class SearchForm extends StatelessWidget {
  final bool compact;
  const SearchForm({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final d = app.draft;
    return ListenableBuilder(
      listenable: d,
      builder: (context, _) {
        final n = Neon(app.settings);
        return NeonCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(children: [
                  _StationField(label: app.t('from'), id: d.from, onPick: (id) => d.update((x) => x.from = id)),
                  const SizedBox(height: 8),
                  _StationField(label: app.t('to'), id: d.to, onPick: (id) => d.update((x) => x.to = id)),
                ]),
              ),
              IconButton(
                tooltip: app.t('reverse'),
                icon: Icon(Icons.swap_vert, size: 30 * n.scale, color: n.border),
                onPressed: d.swap,
              ),
            ]),
            if (!compact) ...[
              for (var i = 0; i < d.via.length; i++)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: [
                    Expanded(
                      child: _StationField(
                          label: '${app.t('via')} ${i + 1}', id: d.via[i], onPick: (id) => d.update((x) => x.via[i] = id)),
                    ),
                    IconButton(icon: const Icon(Icons.close), onPressed: () => d.update((x) => x.via.removeAt(i))),
                  ]),
                ),
              if (d.via.length < 3)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: Text(app.t('via')),
                    onPressed: () async {
                      final id = await pickStation(context, title: app.t('via'));
                      if (id != null) d.update((x) => x.via.add(id));
                    },
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              DropdownButton<SearchMode>(
                value: d.mode,
                underline: const SizedBox.shrink(),
                items: [
                  for (final m in SearchMode.values)
                    DropdownMenuItem(value: m, child: Text(app.settings.ja ? m.ja : m.en)),
                ],
                onChanged: (m) => d.update((x) => x.mode = m!),
              ),
              if (d.mode != SearchMode.departNow) ...[
                OutlinedButton(
                  onPressed: () async {
                    final now = DateTime.now();
                    final p = await showDatePicker(
                      context: context,
                      initialDate: DateTime(d.date.year, d.date.month, d.date.day),
                      firstDate: now.subtract(const Duration(days: 1)),
                      lastDate: now.add(const Duration(days: 365)),
                    );
                    if (p != null) d.update((x) => x.date = JstDate(p.year, p.month, p.day));
                  },
                  child: Text('${d.date.month}/${d.date.day}（${d.date.weekdayJa}）'),
                ),
                if (d.mode == SearchMode.departAt || d.mode == SearchMode.arriveBy)
                  OutlinedButton(
                    onPressed: () async {
                      final p = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(hour: (d.timeSec ~/ 3600) % 24, minute: (d.timeSec % 3600) ~/ 60));
                      if (p != null) d.update((x) => x.timeSec = p.hour * 3600 + p.minute * 60);
                    },
                    child: Text(ServiceTime.hhmm(d.timeSec)),
                  ),
              ],
              FilterChip(
                label: Text(app.t('directOnly')),
                selected: d.directOnly,
                onSelected: (v) => d.update((x) => x.directOnly = v),
              ),
              ActionChip(
                avatar: const Icon(Icons.filter_alt_outlined, size: 18),
                label: Text(app.t('categories')),
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const TrainsScreen(initialTab: TrainsTab.filter))),
              ),
            ]),
            if (!compact) _AdvancedOptions(d),
            const SizedBox(height: 10),
            FilledButton.icon(
              icon: const Icon(Icons.search),
              label: Text(app.t('search')),
              onPressed: d.ready
                  ? () {
                      app.rememberRoute(d.from!, d.to!);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteResultsScreen()));
                    }
                  : null,
            ),
          ]),
        );
      },
    );
  }
}

class _AdvancedOptions extends StatelessWidget {
  final SearchDraft d;
  const _AdvancedOptions(this.d);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(app.pick('詳細条件', 'More options')),
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in SearchPreset.values)
            FilterChip(
              label: Text(app.settings.ja ? p.ja : p.en),
              selected: d.presets.contains(p),
              onSelected: (v) => d.update((x) => v ? x.presets.add(p) : x.presets.remove(p)),
            ),
        ]),
        _Stepper(app.pick('最大乗換回数', 'Max transfers'), d.maxTransfers, 0, 8,
            (v) => d.update((x) => x.maxTransfers = v)),
        _Stepper(app.pick('最低乗換時間（分）', 'Min transfer time (min)'),
            d.minTransferMin ?? app.settings.minTransferMin, 0, 30, (v) => d.update((x) => x.minTransferMin = v)),
        Row(children: [
          Expanded(child: Text(app.pick('運賃の上限（円）', 'Max fare (¥)'))),
          SizedBox(
            width: 110,
            child: TextFormField(
              initialValue: d.maxFareYen?.toString() ?? '',
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(isDense: true, prefixText: '¥'),
              onChanged: (v) => d.maxFareYen = int.tryParse(v),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Text(app.pick('徒歩の上限は設定で変更できます', 'Maximum walking distance is set in Settings'),
            style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  final String label;
  final int value, min, max;
  final ValueChanged<int> onChanged;
  const _Stepper(this.label, this.value, this.min, this.max, this.onChanged);
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(label)),
        IconButton(icon: const Icon(Icons.remove), onPressed: value > min ? () => onChanged(value - 1) : null),
        Text('$value'),
        IconButton(icon: const Icon(Icons.add), onPressed: value < max ? () => onChanged(value + 1) : null),
      ]);
}

class _StationField extends StatelessWidget {
  final String label;
  final String? id;
  final ValueChanged<String> onPick;
  const _StationField({required this.label, required this.id, required this.onPick});
  @override
  Widget build(BuildContext context) {
    final n = neonOf(context);
    return InkWell(
      onTap: () async {
        final r = await pickStation(context, title: label);
        if (r != null) onPick(r);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, isDense: true),
        child: id == null
            ? Text('—', style: TextStyle(color: n.dim))
            : StationNameView(id!, size: 18, showCode: true),
      ),
    );
  }
}

class RouteSearchScreen extends StatelessWidget {
  const RouteSearchScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(app.pick('経路検索', 'Route Search'))),
      body: ListView(padding: const EdgeInsets.all(14), children: const [SearchForm()]),
    );
  }
}

/// Results with sorting, highlights and comparison (§7).
class RouteResultsScreen extends StatefulWidget {
  const RouteResultsScreen({super.key});
  @override
  State<RouteResultsScreen> createState() => _RouteResultsScreenState();
}

class _RouteResultsScreenState extends State<RouteResultsScreen> {
  SearchResult? _res;
  bool _busy = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_res == null) _run();
  }

  Future<void> _run() async {
    final app = AppScope.read(context);
    setState(() => _busy = true);
    await Future<void>.delayed(Duration.zero);
    final p = app.planner;
    if (p != null && app.draft.ready) {
      _res = p.search(app.draft.request(app.settings.filter));
      if (_res!.journeys.isNotEmpty) app.addHistory(_res!.journeys.first);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final d = app.draft;
    final res = _res;
    var js = res?.journeys ?? const <Journey>[];
    final hiddenByPrice = d.maxFareYen == null
        ? 0
        : js.where((j) => (app.fareValue(j) ?? 0) > d.maxFareYen!).length;
    if (d.maxFareYen != null) js = js.where((j) => (app.fareValue(j) ?? 0) <= d.maxFareYen!).toList();
    js = sortJourneys(js, d.sort, fareOf: app.fareValue);
    final hl = JourneyHighlights(js, fareOf: app.fareValue);

    Widget body;
    if (_busy) {
      body = const Center(child: CircularProgressIndicator());
    } else if (app.planner == null || (res != null && !res.coverageComplete && js.isEmpty)) {
      final st = app.station(d.from);
      final opName = st?.operatorIds.map(app.operatorName).firstOrNull;
      final links = opName == null ? null : linksForOperatorName(opName);
      body = ListView(padding: const EdgeInsets.all(14), children: [
        CoverageNotice(
          operatorName: links?.nameJa,
          onOpen: links == null ? null : () => openUrl(links.timetable ?? links.home),
        ),
      ]);
    } else if (js.isEmpty) {
      body = EmptyState(Icons.do_not_disturb_alt, app.pick('経路が見つかりません', 'No route found'),
          [for (final n in res?.notes ?? const <String>[]) n].join('\n'));
    } else {
      body = ListView(padding: const EdgeInsets.all(12), children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in JourneySort.values)
            ChoiceChip(
              label: Text(app.settings.ja ? s.ja : s.en),
              selected: d.sort == s,
              onSelected: (_) => setState(() => d.sort = s),
            ),
        ]),
        if (hiddenByPrice > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(app.pick('$hiddenByPrice件が運賃上限により非表示', '$hiddenByPrice hidden by max fare'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
        for (final note in res?.notes ?? const <String>[])
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('⚠ $note')),
        const SizedBox(height: 6),
        _ComparisonTable(js),
        for (final j in js)
          JourneyCard(
            j,
            highlights: {
              if (identical(j, hl.fastest)) Highlight.fastest,
              if (identical(j, hl.cheapest)) Highlight.cheapest,
              if (identical(j, hl.simplest)) Highlight.simplest,
            },
            onTap: () => openJourney(context, j),
          ),
        const SizedBox(height: 8),
        SourceLine(app.timetable?.source),
      ]);
    }

    return Scaffold(
      appBar: AppBar(
        title: d.ready
            ? Text('${app.stationName(d.from!)} → ${app.stationName(d.to!)}')
            : Text(app.pick('検索結果', 'Results')),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _run)],
      ),
      body: body,
    );
  }
}

/// Side-by-side comparison of departure, arrival, duration, transfers, fare.
class _ComparisonTable extends StatelessWidget {
  final List<Journey> js;
  const _ComparisonTable(this.js);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (js.length < 2) return const SizedBox.shrink();
    TextStyle h = TextStyle(color: neonOf(context).dim, fontSize: 12);
    return NeonCard(
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 18,
          headingRowHeight: 30,
          dataRowMinHeight: 28,
          dataRowMaxHeight: 34,
          columns: [
            DataColumn(label: Text(app.pick('発', 'Dep'), style: h)),
            DataColumn(label: Text(app.pick('着', 'Arr'), style: h)),
            DataColumn(label: Text(app.pick('所要', 'Time'), style: h)),
            DataColumn(label: Text(app.pick('乗換', 'Xfer'), style: h)),
            DataColumn(label: Text(app.t('fare'), style: h)),
          ],
          rows: [
            for (final j in js)
              DataRow(cells: [
                DataCell(Text(ServiceTime.hhmm(j.departure))),
                DataCell(Text(ServiceTime.hhmm(j.arrival))),
                DataCell(Text(ServiceTime.duration(j.duration, japanese: app.settings.ja))),
                DataCell(Text('${j.transfers}')),
                DataCell(Text(FareBreakdown.format(app.fareFor(j).total, japanese: app.settings.ja))),
              ]),
          ],
        ),
      ),
    );
  }
}
