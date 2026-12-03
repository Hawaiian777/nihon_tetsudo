import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import '../ticket/ticket_screen.dart';
import '../widgets/common.dart';
import '../widgets/station_name.dart';
import 'trip_screen.dart';

/// Opens a journey either as the conventional itinerary or — if the user
/// chose it in ticket settings — directly as the interactive ticket (§37.10).
Future<void> openJourney(BuildContext context, Journey j) async {
  final app = AppScope.read(context);
  if (app.settings.ticket.useAsJourneyScreen) {
    final existing = app.tickets.where((t) => t.journey.signature == j.signature && t.state != TicketState.completed);
    final t = existing.isNotEmpty ? existing.first : await app.createTicket(j);
    if (context.mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => TicketScreen(reference: t.reference)));
    }
    return;
  }
  await Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyDetailScreen(journey: j)));
}

class JourneyDetailScreen extends StatefulWidget {
  final Journey journey;
  const JourneyDetailScreen({super.key, required this.journey});
  @override
  State<JourneyDetailScreen> createState() => _JourneyDetailScreenState();
}

class _JourneyDetailScreenState extends State<JourneyDetailScreen> {
  RerouteResult? _reroute;

  void _monitor(AppState app) {
    final p = app.planner;
    if (p == null) return;
    setState(() => _reroute = TransferMonitor(p).evaluate(widget.journey, app.live));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final j = app.live.hasAny ? app.live.apply(widget.journey) : widget.journey;
    final fare = app.fareFor(j);
    final ic = IcCompatibility.check(j, (sid) {
      final st = app.station(sid);
      final op = st?.operatorIds.firstOrNull;
      return op == null ? null : app.operators[op]?.icArea;
    });
    final conns = app.planner == null
        ? const <Connection>[]
        : j.connections(app.planner!.network(j.serviceDate).minTransferById);
    String name(String id) => app.stationName(id);

    return Scaffold(
      appBar: AppBar(
        title: Text('${name(j.originId)} → ${name(j.destinationId)}'),
        actions: [
          IconButton(
            tooltip: app.t('save'),
            icon: const Icon(Icons.bookmark_add_outlined),
            onPressed: () async {
              await app.saveJourney(widget.journey);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(app.pick('保存しました', 'Saved'))));
              }
            },
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'text':
                  await Share.share(journeyToText(widget.journey, name, japanese: app.settings.ja));
                case 'ics':
                  final ics = journeyToIcs(widget.journey, name);
                  await Share.shareXFiles([
                    XFile.fromData(utf8.encode(ics), mimeType: 'text/calendar', name: 'journey.ics'),
                  ]);
                case 'gcal':
                  await openUrl(googleCalendarUrl(widget.journey, name).toString());
                case 'print':
                  await Printing.layoutPdf(onLayout: (_) => _pdf(app, widget.journey));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'text', child: Text(app.pick('テキストで共有', 'Share as text'))),
              PopupMenuItem(value: 'ics', child: Text(app.pick('カレンダー (ICS)', 'Calendar file (ICS)'))),
              PopupMenuItem(value: 'gcal', child: Text(app.pick('Googleカレンダー', 'Google Calendar'))),
              PopupMenuItem(value: 'print', child: Text(app.pick('印刷 / PDF', 'Print / PDF'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.confirmation_number_outlined),
        label: Text(app.t('makeTicket')),
        onPressed: () async {
          final t = await app.createTicket(widget.journey);
          if (context.mounted) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => TicketScreen(reference: t.reference)));
          }
        },
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
        if (j.warnings.isNotEmpty)
          NeonCard(
            color: n.status(DataStatus.delayed),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final w in j.warnings) Text('⚠ ${app.settings.ja ? w.ja : w.en}'),
            ]),
          ),
        for (var i = 0; i < j.legs.length; i++) ...[
          _LegView(j.legs[i]),
          if (j.legs[i] is RideLeg)
            for (final c in conns.where((c) => identical(c.from, j.legs[i]))) _ConnectionView(c),
        ],
        SectionTitle('運賃', 'Fare'),
        NeonCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final l in fare.lines)
              Row(children: [
                Expanded(child: Text('${app.settings.ja ? l.component.ja : l.component.en}'
                    '${l.legLabel != null ? '（${l.legLabel!.contains(':') ? app.operatorName(l.legLabel!) : l.legLabel}）' : ''}')),
                Text(FareBreakdown.format(l.yen, japanese: app.settings.ja)),
                const SizedBox(width: 6),
                StatusBadge(l.yen.status, compact: true),
              ]),
            const Divider(),
            Row(children: [
              Text(app.pick('合計', 'Total'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              Text(FareBreakdown.format(fare.total, japanese: app.settings.ja),
                  style: TextStyle(fontSize: 20 * n.scale, fontWeight: FontWeight.bold)),
            ]),
            if (!fare.total.hasValue)
              Text(app.pick('公開されている無料の運賃データがありません。公式サイトでご確認ください。',
                  'No free published fare data. Please check the official operator site.'),
                  style: Theme.of(context).textTheme.bodySmall),
            SourceLine(fare.total.source),
          ]),
        ),
        SectionTitle('ICカード', 'IC cards'),
        NeonCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(ic.usable ? Icons.check_circle_outline : Icons.info_outline,
                  color: ic.usable ? n.status(DataStatus.live) : n.status(DataStatus.delayed)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(ic.usable
                    ? app.pick('ICカードで乗車できる見込みです', 'Likely usable with an IC card')
                    : app.pick('ICカード利用に制限があります', 'IC card restrictions apply')),
              ),
            ]),
            for (final s in app.settings.ja ? ic.notesJa : ic.notesEn)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $s')),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  app.pick('参考情報です。駅でご確認ください。', 'Reference information — verify at the station.'),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          ]),
        ),
        SectionTitle('乗換監視', 'Transfer monitoring'),
        NeonCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.sync_alt),
              label: Text(app.pick('ライブ情報で確認・代替経路', 'Check with live data / alternatives')),
              onPressed: () async {
                await app.refreshLive();
                if (mounted) _monitor(app);
              },
            ),
            if (_reroute != null) ...[
              const SizedBox(height: 8),
              if (_reroute!.brokenConnections.isEmpty && _reroute!.options.isEmpty)
                Text(app.live.hasAny
                    ? app.pick('現在、接続に問題は報告されていません', 'No connection problems currently reported')
                    : app.pick('この列車のライブ情報はありません（時刻表どおりとは限りません）',
                        'No live data for these trains (this does not mean they are on time)')),
              for (final o in _reroute!.options)
                ListTile(
                  leading: const Icon(Icons.alt_route),
                  title: Text(app.settings.ja ? o.kind.ja : o.kind.en),
                  subtitle: Text(o.journey.summary()),
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => JourneyDetailScreen(journey: o.journey))),
                ),
              if (_reroute!.options.isNotEmpty && !_reroute!.reachableTonight)
                Text('⚠ ${app.settings.ja ? JourneyWarning.unreachableTonight.ja : JourneyWarning.unreachableTonight.en}'),
            ],
          ]),
        ),
        SourceLine(app.timetable?.source),
      ]),
    );
  }

  Future<Uint8List> _pdf(AppState app, Journey j) async {
    final font = await PdfGoogleFonts.notoSansJPRegular();
    final doc = pw.Document();
    doc.addPage(pw.Page(
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('日本鉄道 — にほんてつどう', style: pw.TextStyle(font: font, fontSize: 20)),
        pw.SizedBox(height: 10),
        pw.Text(journeyToText(j, app.stationName, japanese: app.settings.ja),
            style: pw.TextStyle(font: font, fontSize: 12)),
        pw.SizedBox(height: 16),
        pw.Text(notValidForBoardingJa, style: pw.TextStyle(font: font, fontSize: 9)),
        pw.Text(notValidForBoardingEn, style: pw.TextStyle(font: font, fontSize: 9)),
      ]),
    ));
    return doc.save();
  }
}

class _LegView extends StatelessWidget {
  final Leg leg;
  const _LegView(this.leg);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final l = leg;
    if (l is WalkLeg) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Row(children: [
          Icon(Icons.directions_walk, color: n.dim),
          const SizedBox(width: 8),
          Text('${app.pick('徒歩', 'Walk')} ${ServiceTime.duration(l.seconds, japanese: app.settings.ja)} '
              '(${app.pick('推定', 'estimated')})'),
        ]),
      );
    }
    final r = l as RideLeg;
    final lc = lineColor(app, r.trip.lineId);
    return NeonCard(
      color: lc,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TripScreen(trip: r.trip, focusIndex: r.boardIndex))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            TimeText(r.departure, strike: (r.liveDepartureDelaySec ?? 0) >= 60),
            if ((r.liveDepartureDelaySec ?? 0) >= 60) TimeText(r.expectedDeparture, role: ColorKey.notifications),
          ]),
          const SizedBox(width: 10),
          Expanded(child: StationNameView(r.fromStation, size: 18, speak: true)),
          if (r.departurePlatform != null) _Platform(r.departurePlatform!),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(children: [
            Container(width: 4, height: 40, color: lc),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.trip.category.ja} ${r.trip.shortName}'.trim(),
                    style: TextStyle(fontWeight: FontWeight.bold, color: n.of(ColorKey.routeInfo))),
                Text([
                  if (r.trip.headsign.isNotEmpty) '${r.trip.headsign}${app.t('bound')}',
                  app.lineName(r.trip.segmentAt(r.boardIndex).lineId),
                  app.operatorName(r.trip.segmentAt(r.boardIndex).operatorId),
                  if (r.trip.isThroughRunning) app.pick('直通運転', 'through-running'),
                  '${r.alightIndex - r.boardIndex}${app.pick('駅', ' stops')}',
                ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            StatusBadge(r.status, compact: true),
          ]),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            TimeText(r.arrival, role: ColorKey.arrivalTimes, strike: (r.liveArrivalDelaySec ?? 0) >= 60),
            if ((r.liveArrivalDelaySec ?? 0) >= 60) TimeText(r.expectedArrival, role: ColorKey.notifications),
          ]),
          const SizedBox(width: 10),
          Expanded(child: StationNameView(r.toStation, size: 18, speak: true)),
          if (r.arrivalPlatform != null) _Platform(r.arrivalPlatform!),
        ]),
      ]),
    );
  }
}

class _Platform extends StatelessWidget {
  final String p;
  const _Platform(this.p);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(border: Border.all(color: n.border), borderRadius: BorderRadius.circular(6)),
      child: Text(app.settings.ja ? '$p番線' : 'Plat. $p', style: TextStyle(color: n.border, fontSize: 12 * n.scale)),
    );
  }
}

class _ConnectionView extends StatelessWidget {
  final Connection c;
  const _ConnectionView(this.c);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final r = c.rate();
    final color = switch (r) {
      ConnectionRating.comfortable => n.status(DataStatus.live),
      ConnectionRating.tight => n.status(DataStatus.delayed),
      ConnectionRating.atRisk => n.status(DataStatus.estimated),
      ConnectionRating.impossible => n.status(DataStatus.cancelled),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Row(children: [
        Icon(Icons.transfer_within_a_station, color: color, size: 20),
        const SizedBox(width: 6),
        Text('${app.settings.ja ? r.ja : r.en} · ${(c.availableSec / 60).floor()}${app.pick('分', ' min')}'
            ' (${app.pick('最低', 'min')} ${(c.requiredSec / 60).round()}${app.pick('分', ' min')})',
            style: TextStyle(color: color)),
      ]),
    );
  }
}
