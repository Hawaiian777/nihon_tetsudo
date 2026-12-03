import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import 'ticket_art.dart';
import 'ticket_screen.dart';

/// きっぷコレクション — Ticket Collection, stamps and statistics (§37.9).
class TicketCollectionScreen extends StatelessWidget {
  const TicketCollectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('きっぷコレクション'),
            Text('Ticket Collection', style: TextStyle(fontSize: 11)),
          ]),
          bottom: TabBar(tabs: [
            Tab(text: app.pick('きっぷ', 'Tickets')),
            Tab(text: app.pick('スタンプ', 'Stamps')),
            Tab(text: app.pick('記録', 'Statistics')),
          ]),
        ),
        body: const TabBarView(children: [_TicketsTab(), _StampsTab(), _StatsTab()]),
      ),
    );
  }
}

class _TicketsTab extends StatelessWidget {
  const _TicketsTab();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    if (app.tickets.isEmpty) {
      return EmptyState(Icons.confirmation_number_outlined, app.pick('きっぷはまだありません', 'No tickets yet'),
          app.pick('経路の詳細画面から「きっぷを作る」', 'Use “Make my ticket” on any journey'));
    }
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final t in app.tickets)
        Dismissible(
          key: ValueKey(t.reference),
          direction: DismissDirection.endToStart,
          background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.all(16), child: const Icon(Icons.delete)),
          confirmDismiss: (_) async => await showDialog<bool>(
            context: context,
            builder: (_) => AlertDialog(
              content: Text(app.pick('このきっぷを削除しますか？', 'Delete this ticket?')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.pick('やめる', 'Cancel'))),
                TextButton(onPressed: () => Navigator.pop(context, true), child: Text(app.t('delete'))),
              ],
            ),
          ),
          onDismissed: (_) {
            app.tickets.remove(t);
            app.persistTickets();
          },
          child: NeonCard(
            color: t.state == TicketState.completed ? n.of(ColorKey.selected) : null,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TicketScreen(reference: t.reference))),
            child: Row(children: [
              SizedBox(
                width: 56,
                height: 32,
                child: CustomPaint(
                    painter: CartoonTrainPainter(cartoonFor(t.journey.rides.first.trip), n.border, 0.2, animate: false)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${app.stationName(t.journey.originId)} → ${app.stationName(t.journey.destinationId)}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('${t.journey.serviceDate.iso}（${t.journey.serviceDate.weekdayJa}） '
                      '${ServiceTime.hhmm(t.journey.departure)}–${ServiceTime.hhmm(t.journey.arrival)} · ${t.reference}',
                      style: Theme.of(context).textTheme.bodySmall),
                  if (t.notes.isNotEmpty) Text(t.notes, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              Text(switch (t.state) {
                TicketState.planned => app.pick('予定', 'Planned'),
                TicketState.active => app.pick('乗車中', 'On board'),
                TicketState.paused => app.pick('一時停止', 'Paused'),
                TicketState.completed => app.pick('完了', 'Completed'),
              }),
              if (t.state == TicketState.completed)
                IconButton(icon: const Icon(Icons.edit_note), onPressed: () => _editSouvenir(context, app, t)),
            ]),
          ),
        ),
    ]);
  }

  Future<void> _editSouvenir(BuildContext context, AppState app, PersonalTicket t) async {
    final notes = TextEditingController(text: t.notes);
    final fare = TextEditingController(text: t.actualFareYen?.toString() ?? '');
    await showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(app.pick('旅の記念', 'Souvenir details')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: app.pick('メモ', 'Notes'))),
              TextField(
                controller: fare,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: app.pick('実際の運賃（円）', 'Actual fare paid (¥)'), prefixText: '¥'),
              ),
              const SizedBox(height: 8),
              if (!kIsWeb)
                OutlinedButton.icon(
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(app.pick('写真を追加 (${t.photoPaths.length})', 'Add photo (${t.photoPaths.length})')),
                  onPressed: () async {
                    final r = await FilePicker.platform.pickFiles(type: FileType.image);
                    final path = r?.files.singleOrNull?.path;
                    if (path != null) setS(() => t.photoPaths.add(path));
                  },
                ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () {
                t.notes = notes.text;
                t.actualFareYen = int.tryParse(fare.text);
                app.persistTickets();
                Navigator.pop(ctx);
              },
              child: Text(app.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

class _StampsTab extends StatelessWidget {
  const _StampsTab();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final book = StampBook.from(app.tickets, app.stations.byId, estimatedFare: (t) => app.fareValue(t.journey));
    if (book.stamps.isEmpty) {
      return EmptyState(Icons.approval_outlined, app.pick('スタンプはまだありません', 'No stamps yet'),
          app.pick('旅を完了するとオリジナルの記念スタンプが集まります（公式の駅スタンプではありません）。',
              'Complete journeys to collect original commemorative stamps (not official station stamps).'));
    }
    final colors = {
      StampKind.station: n.border,
      StampKind.line: n.of(ColorKey.selected),
      StampKind.operator: n.of(ColorKey.cheapest),
      StampKind.shinkansen: const Color(0xFF1F51FF),
      StampKind.airport: const Color(0xFF00FFFF),
      StampKind.sleeper: const Color(0xFFBC13FE),
      StampKind.prefecture: const Color(0xFFFF6EC7),
      StampKind.journey: n.of(ColorKey.notifications),
    };
    String label(Stamp s) => switch (s.kind) {
          StampKind.line => app.lineName(s.key),
          StampKind.operator => app.operatorName(s.key),
          _ => s.label,
        };
    return GridView.extent(
      maxCrossAxisExtent: 130,
      padding: const EdgeInsets.all(12),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      children: [
        for (final s in book.stamps)
          Tooltip(
            message: '${s.kind.name} · ${s.firstCollected.toLocal().toString().substring(0, 10)}',
            child: CustomPaint(
              painter: StampPainter(
                s.kind.name.toUpperCase(),
                label(s),
                '${s.firstCollected.year}.${s.firstCollected.month}.${s.firstCollected.day}',
                colors[s.kind]!,
              ),
            ),
          ),
      ],
    );
  }
}

class _StatsTab extends StatelessWidget {
  const _StatsTab();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final st = StampBook.from(app.tickets, app.stations.byId, estimatedFare: (t) => app.fareValue(t.journey)).stats;
    Widget tile(String ja, String en, String v) => NeonCard(
          child: Row(children: [
            Expanded(child: Text(app.pick(ja, en))),
            Text(v, style: TextStyle(fontSize: 22 * n.scale, fontWeight: FontWeight.bold, color: n.border)),
          ]),
        );
    return ListView(padding: const EdgeInsets.all(12), children: [
      tile('完了した旅', 'Completed journeys', '${st.journeys}'),
      tile('総距離', 'Total distance', st.distanceM > 0 ? '${(st.distanceM / 1000).toStringAsFixed(1)} km' : '—'),
      tile('乗車時間', 'Time travelling', ServiceTime.duration(st.seconds, japanese: app.settings.ja)),
      tile('交通費（記録・推定）', 'Spend (recorded/estimated)', '¥${st.spendYen}'),
      tile('訪れた駅', 'Stations visited', '${st.stations}'),
      tile('乗った路線', 'Lines travelled', '${st.lines}'),
      tile('訪れた都道府県', 'Prefectures visited', '${st.prefectures}'),
      Text(app.pick('距離は時刻表データに距離情報がある旅のみ集計します。', 'Distance counts only journeys whose data includes distances.'),
          style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}
