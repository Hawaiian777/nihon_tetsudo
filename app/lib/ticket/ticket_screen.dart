import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../screens/journey_detail_screen.dart';
import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import '../widgets/station_name.dart';
import 'passenger_controller.dart';
import 'ticket_art.dart';

enum StationFilter {
  all('全駅', 'All stations'),
  stopping('停車駅', 'Stopping stations'),
  transfer('乗換駅', 'Transfer stations'),
  remaining('残りの駅', 'Remaining'),
  completed('通過済み', 'Completed');

  final String ja, en;
  const StationFilter(this.ja, this.en);
}

/// 旅のきっぷ — the interactive personal ticket (§37).
class TicketScreen extends StatefulWidget {
  final String reference;
  const TicketScreen({super.key, required this.reference});
  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  PassengerController? _pc;
  /// Animation phase 0..1, advanced at ~12 fps only when animations are on,
  /// so the ticket never redraws at full frame rate (battery, §37.8).
  final ValueNotifier<double> _anim = ValueNotifier(0);
  Timer? _animTimer;
  final _boundary = GlobalKey();
  bool _hidePersonal = false;
  StationFilter _filter = StationFilter.all;
  bool? _landscape;
  bool _showArrival = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pc == null) {
      final app = AppScope.read(context);
      final t = app.tickets.firstWhere((t) => t.reference == widget.reference);
      _pc = PassengerController(app, t)..addListener(() => setState(() {}));
      final speed = app.settings.ticket.animationSpeed;
      if (app.settings.ticket.animations && app.settings.animation >= 0.05) {
        _animTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
          _anim.value = (_anim.value + 0.08 / 6 * speed) % 1;
        });
      }
    }
  }

  @override
  void dispose() {
    _pc?.dispose();
    _animTimer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  Future<Uint8List?> _png() async {
    final ro = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (ro == null) return null;
    final img = await ro.toImage(pixelRatio: 2.5);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<void> _export(String how) async {
    final prevHide = _hidePersonal;
    setState(() => _hidePersonal = true); // personal info hidden for sharing by default
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final png = await _png();
    setState(() => _hidePersonal = prevHide);
    if (png == null) return;
    final name = 'kippu-${_pc!.ticket.reference}';
    if (how == 'png') {
      await Share.shareXFiles([XFile.fromData(png, mimeType: 'image/png', name: '$name.png')]);
      return;
    }
    final doc = pw.Document();
    final image = pw.MemoryImage(png);
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain))));
    final bytes = await doc.save();
    if (how == 'pdf') {
      await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'application/pdf', name: '$name.pdf')]);
    } else {
      await Printing.layoutPdf(onLayout: (_) async => bytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pc = _pc!;
    final t = pc.ticket;
    final prefs = app.settings.ticket;
    final landscape = _landscape ?? prefs.landscape;
    final season = seasonOf(t.journey.serviceDate);
    final pal = TicketPalette.of(t.style, Color(app.settings.color(ColorKey.borders)), season);

    final ticket = RepaintBoundary(
      key: _boundary,
      child: ValueListenableBuilder<double>(
        valueListenable: _anim,
        builder: (context, phase, _) => _TicketCard(
          pc: pc,
          pal: pal,
          phase: phase,
          season: season,
          hidePersonal: _hidePersonal,
          filter: _filter,
          landscape: landscape,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(app.pick('旅のきっぷ', 'The Ticketed Passenger')),
        actions: [
          IconButton(
            tooltip: app.pick('個人情報を隠す', 'Hide personal info'),
            icon: Icon(_hidePersonal ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => _hidePersonal = !_hidePersonal),
          ),
          IconButton(
            tooltip: app.pick('縦横切替', 'Portrait / landscape'),
            icon: const Icon(Icons.screen_rotation_alt),
            onPressed: () => setState(() => _landscape = !landscape),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v.startsWith('style:')) {
                t.style = TicketStyle.values.byName(v.substring(6));
                await app.persistTickets();
                setState(() {});
              } else if (v == 'journey') {
                if (context.mounted) {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyDetailScreen(journey: t.journey)));
                }
              } else {
                await _export(v);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'png', child: Text(app.pick('画像で共有 (PNG)', 'Share image (PNG)'))),
              PopupMenuItem(value: 'pdf', child: Text(app.pick('PDFで共有', 'Share PDF'))),
              PopupMenuItem(value: 'print', child: Text(app.pick('印刷', 'Print'))),
              PopupMenuItem(value: 'journey', child: Text(app.pick('旅程の詳細', 'Journey details'))),
              const PopupMenuDivider(),
              for (final s in TicketStyle.values)
                CheckedPopupMenuItem(value: 'style:${s.name}', checked: t.style == s, child: Text('${s.ja} ${s.en}')),
            ],
          ),
        ],
      ),
      body: Stack(children: [
        ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 110), children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final f in StationFilter.values)
              ChoiceChip(
                label: Text(app.settings.ja ? f.ja : f.en),
                selected: _filter == f,
                onSelected: (_) => setState(() => _filter = f),
              ),
          ]),
          const SizedBox(height: 10),
          if (pc.reroute != null && pc.reroute!.options.isNotEmpty) _RerouteCard(pc),
          Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: landscape ? 1100 : 560), child: ticket)),
        ]),
        if (pc.ticket.state == TicketState.completed && pc.arrivedShown && _showArrival)
          _ArrivalOverlay(pal: pal, anim: _anim, onClose: () => setState(() => _showArrival = false)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            if (t.state == TicketState.planned || t.state == TicketState.paused)
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: Text(t.state == TicketState.paused ? app.t('resume') : app.t('startJourney')),
                  onPressed: pc.start,
                ),
              ),
            if (t.state == TicketState.active) ...[
              Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.pause), label: Text(app.t('pause')), onPressed: pc.pause)),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.stop),
                  label: Text(app.t('endJourney')),
                  onPressed: () => pc.end(completed: pc.state?.arrived ?? false),
                ),
              ),
            ],
            if (t.state == TicketState.completed)
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.collections_bookmark_outlined),
                  label: Text(app.pick('きっぷコレクションに保存済み', 'Saved to Ticket Collection')),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _RerouteCard extends StatelessWidget {
  final PassengerController pc;
  const _RerouteCard(this.pc);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: n.box(color: n.status(DataStatus.delayed)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(app.pick('⚠ 乗換に間に合わない可能性があります', '⚠ A connection may no longer be possible'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
        for (final o in pc.reroute!.options.take(3))
          ListTile(
            dense: true,
            title: Text(app.settings.ja ? o.kind.ja : o.kind.en),
            subtitle: Text(o.journey.summary()),
            trailing: TextButton(
              onPressed: () => pc.applyReroute(o.journey),
              child: Text(app.pick('きっぷを更新', 'Update ticket')),
            ),
          ),
        Text(app.pick('元の旅程は比較用に保存されます', 'Your original itinerary is kept for comparison'),
            style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

class _TicketCard extends StatelessWidget {
  final PassengerController pc;
  final TicketPalette pal;
  final double phase;
  final Season season;
  final bool hidePersonal, landscape;
  final StationFilter filter;
  const _TicketCard({
    required this.pc,
    required this.pal,
    required this.phase,
    required this.season,
    required this.hidePersonal,
    required this.filter,
    required this.landscape,
  });

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    final prefs = s.ticket;
    final t = pc.ticket;
    final j = app.live.hasAny ? app.live.apply(t.journey) : t.journey;
    final fare = app.fareFor(j);
    final sc = s.size.scale;
    final deco = prefs.decorations && t.style != TicketStyle.minimalist;
    final anim = prefs.animations && s.animation > 0.05;
    final particle = deco ? particleFor(t.style, season) : Particle.none;
    final status = j.rides.any((r) => r.cancelled)
        ? DataStatus.cancelled
        : j.rides.any((r) => r.status == DataStatus.delayed)
            ? DataStatus.delayed
            : j.rides.any((r) => r.status == DataStatus.live)
                ? DataStatus.live
                : DataStatus.scheduled;
    TextStyle ts(double size, {FontWeight w = FontWeight.normal, Color? c}) =>
        TextStyle(fontSize: size * sc, fontWeight: w, color: c ?? pal.text);
    final perf = Perforation(color: pal.accent, background: pal.background);
    final ic = IcCompatibility.check(j, (sid) {
      final op = app.station(sid)?.operatorIds.firstOrNull;
      return op == null ? null : app.operators[op]?.icArea;
    });

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
      child: Row(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('日本鉄道', style: ts(20, w: FontWeight.w900, c: pal.accent)),
          Text('旅のきっぷ · たびのきっぷ', style: ts(11, c: pal.dim)),
        ]),
        const Spacer(),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${t.style.ja} · ${t.style.en}', style: ts(10, c: pal.dim)),
          Text(hidePersonal ? 'MY-••••••' : t.reference, style: ts(12, w: FontWeight.bold, c: pal.accent2)),
        ]),
      ]),
    );

    final main = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${j.serviceDate.year}年${j.serviceDate.month}月${j.serviceDate.day}日（${j.serviceDate.weekdayJa}）'
            '  ${j.serviceDate.weekdayEn}',
            style: ts(13, c: pal.dim)),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: StationNameView(j.originId, size: 26, color: pal.text)),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Icon(Icons.arrow_forward_rounded, color: pal.accent, size: 28 * sc),
          ),
          Expanded(
              child: StationNameView(j.destinationId, size: 26, color: pal.text, align: CrossAxisAlignment.end)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Text(ServiceTime.hhmm(j.departure), style: ts(26, w: FontWeight.w900, c: pal.accent)),
          const Spacer(),
          Text(ServiceTime.duration(j.duration, japanese: s.ja), style: ts(13, c: pal.dim)),
          const Spacer(),
          Text(ServiceTime.hhmm(j.arrival), style: ts(26, w: FontWeight.w900, c: pal.accent2)),
        ]),
      ]),
    );

    String v(String? x) => x ?? (s.ja ? '情報なし' : 'n/a');
    final rides = j.rides;
    final info = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Wrap(spacing: 18, runSpacing: 8, children: [
        if (!hidePersonal && (t.passengerName ?? '').isNotEmpty) _kv(app.pick('旅客', 'Passenger'), t.passengerName!, ts, pal),
        _kv(app.t('transfers'), '${j.transfers}', ts, pal),
        _kv(app.pick('列車', 'Trains'),
            rides.map((r) => '${r.trip.category.ja}${r.trip.named != null ? ' ${r.trip.named}' : ''}').join(' → '), ts, pal),
        if (rides.any((r) => r.trip.trainNumber != null))
          _kv(app.pick('列車番号', 'Train No.'), rides.map((r) => r.trip.trainNumber ?? '—').join(' / '), ts, pal),
        _kv(app.pick('事業者', 'Operator'), {for (final r in rides) app.operatorName(r.trip.operatorId)}.join('・'), ts, pal),
        _kv(app.pick('路線', 'Line'), {for (final r in rides) app.lineName(r.trip.lineId)}.join('・'), ts, pal),
        _kv(app.pick('番線', 'Platform'), v(rides.first.departurePlatform), ts, pal),
        _kv(app.t('fare'), FareBreakdown.format(fare.total, japanese: s.ja), ts, pal),
        _kv(app.pick('座席', 'Seat'), app.pick('データなし', 'no data'), ts, pal),
        _kv(app.pick('予約', 'Reservation'),
            j.usesSurchargeService ? app.pick('特急券が必要', 'Surcharge ticket needed') : app.pick('不要（乗車券のみ）', 'Not required'), ts, pal),
        _kv('IC', ic.usable ? app.pick('利用可（参考）', 'Usable (ref.)') : app.pick('制限あり', 'Restricted'), ts, pal),
        if (j.distanceM != null) _kv(app.pick('距離', 'Distance'), '${(j.distanceM! / 1000).toStringAsFixed(1)} km', ts, pal),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(statusIcon(status), size: 16, color: Color(s.statusColor(status))),
          const SizedBox(width: 4),
          Text(s.ja ? status.ja : status.en, style: ts(12, w: FontWeight.bold, c: Color(s.statusColor(status)))),
        ]),
      ]),
    );

    final sections = Column(children: [
      for (var li = 0; li < rides.length; li++) ...[
        _LegSection(pc: pc, legIndex: li, pal: pal, filter: filter, phase: phase, anim: anim),
        if (li < rides.length - 1) _TransferStrip(pc: pc, from: rides[li], to: rides[li + 1], pal: pal),
      ],
    ]);

    final progress = _ProgressStrip(pc: pc, pal: pal, phase: phase, anim: anim);

    final footer = Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$notValidForBoardingJa\n$notValidForBoardingEn', style: ts(9.5, c: pal.dim)),
        Text('${app.pick('出典', 'Source')}: ${app.timetable?.source.attribution ?? '—'}', style: ts(9, c: pal.dim)),
      ]),
    );

    final body = landscape
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(children: [header, main, perf, info])),
            Container(width: 1, height: 300, color: pal.accent.withAlpha(120)),
            Expanded(child: Column(children: [sections, perf, progress, footer])),
          ])
        : Column(children: [header, main, perf, info, perf, sections, perf, progress, footer]);

    return Container(
      decoration: BoxDecoration(
        color: pal.background,
        borderRadius: BorderRadius.circular(pal.radius),
        border: Border.all(color: pal.accent, width: s.borderWidth * 1.4),
        boxShadow: t.style == TicketStyle.traditional || t.style == TicketStyle.vintage
            ? const []
            : [BoxShadow(color: pal.accent.withAlpha((90 * s.glow).round()), blurRadius: 18 * s.glow)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(pal.radius),
        child: Stack(children: [
          if (particle != Particle.none)
            Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: ParticlePainter(particle, anim ? phase : 0.3, pal.accent)))),
          if (deco && t.style != TicketStyle.minimalist)
            Positioned(
              right: -10,
              top: 60,
              child: Opacity(
                opacity: 0.08,
                child: Text('鉄', style: TextStyle(fontSize: 160, color: pal.accent, fontWeight: FontWeight.w900)),
              ),
            ),
          body,
        ]),
      ),
    );
  }

  Widget _kv(String k, String v, TextStyle Function(double, {FontWeight w, Color? c}) ts, TicketPalette pal) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(k, style: ts(10, c: pal.dim)),
        Text(v, style: ts(13, w: FontWeight.bold)),
      ]);
}

class _LegSection extends StatelessWidget {
  final PassengerController pc;
  final int legIndex;
  final TicketPalette pal;
  final StationFilter filter;
  final double phase;
  final bool anim;
  const _LegSection({required this.pc, required this.legIndex, required this.pal, required this.filter, required this.phase, required this.anim});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    final r = pc.ticket.journey.rides[legIndex];
    final st = pc.state;
    final rows = <(int, ProgressStop)>[
      for (var i = 0; i < pc.stops.length; i++)
        if (pc.stops[i].legIndex == legIndex) (i, pc.stops[i])
    ];
    bool show(int i, ProgressStop p) {
      final done = pc.ticket.completedStops.contains(i);
      return switch (filter) {
        StationFilter.all => true,
        StationFilter.stopping => p.role != StopRole.pass,
        StationFilter.transfer => p.role == StopRole.transfer || p.role == StopRole.departure || p.role == StopRole.destination,
        StationFilter.remaining => !done,
        StationFilter.completed => done,
      };
    }

    final icon = switch (s.ticket.completionIcon) {
      'stamp' => '印',
      'star' => '★',
      'sakura' => '🌸',
      _ => '✓',
    };
    final density = s.ticket.density;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: density != 'compact',
        iconColor: pal.accent,
        collapsedIconColor: pal.accent,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        leading: SizedBox(
          width: 54,
          height: 30,
          child: CustomPaint(painter: CartoonTrainPainter(cartoonFor(r.trip), pal.accent, phase, animate: anim)),
        ),
        title: Text('${r.trip.category.ja} ${r.trip.named?.toString() ?? r.trip.shortName}'.trim(),
            style: TextStyle(color: pal.text, fontWeight: FontWeight.bold)),
        subtitle: Text(
          '${ServiceTime.hhmm(r.departure)} ${app.stationName(r.fromStation)} → '
          '${ServiceTime.hhmm(r.arrival)} ${app.stationName(r.toStation)}'
          '${r.departurePlatform != null ? ' · ${s.ja ? '${r.departurePlatform}番線' : 'P${r.departurePlatform}'}' : ''}'
          ' · ${app.operatorName(r.trip.operatorId)}',
          style: TextStyle(color: pal.dim, fontSize: 12),
        ),
        children: [
          for (final (i, p) in rows)
            if (show(i, p))
              _StopRow(
                p: p,
                done: pc.ticket.completedStops.contains(i),
                next: st?.nextStop == i,
                icon: icon,
                pal: pal,
                delay: r.liveArrivalDelaySec ?? r.liveDepartureDelaySec,
                detailed: density == 'detailed',
              ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Text(FareBreakdown.format(app.fareFor(Journey(pc.ticket.journey.serviceDate, [r])).total, japanese: s.ja),
                style: TextStyle(color: pal.dim, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _StopRow extends StatelessWidget {
  final ProgressStop p;
  final bool done, next, detailed;
  final String icon;
  final TicketPalette pal;
  final int? delay;
  const _StopRow({required this.p, required this.done, required this.next, required this.icon, required this.pal, this.delay, required this.detailed});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pass = p.role == StopRole.pass;
    final color = pass || done ? pal.dim : pal.text;
    final t = p.scheduledArr ?? p.scheduledDep;
    final isLate = (delay ?? 0) >= 60;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: next
          ? BoxDecoration(border: Border.all(color: pal.accent, width: 1.6), borderRadius: BorderRadius.circular(8),
              color: pal.accent.withAlpha(25))
          : null,
      child: Row(children: [
        SizedBox(
          width: 22,
          child: Text(done ? icon : (pass ? '┊' : '○'), style: TextStyle(color: done ? pal.accent : pal.dim)),
        ),
        SizedBox(
          width: 86,
          child: pass
              ? Text(app.pick('通過', 'pass'), style: TextStyle(color: pal.dim, fontSize: 11))
              : Row(children: [
                  Text(t == null ? '' : ServiceTime.hhmm(t),
                      style: TextStyle(color: isLate ? pal.dim : pal.accent, fontWeight: FontWeight.bold,
                          decoration: isLate ? TextDecoration.lineThrough : null)),
                  if (isLate && t != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(ServiceTime.hhmm(t + delay!), style: TextStyle(color: pal.accent2, fontWeight: FontWeight.bold)),
                    ),
                ]),
        ),
        Expanded(child: StationNameView(p.stationId, size: pass ? 13 : (detailed ? 16 : 15), showCode: detailed, color: color)),
        if (p.role == StopRole.transfer)
          Text(app.pick('乗換', 'Transfer'), style: TextStyle(color: pal.accent2, fontSize: 11, fontWeight: FontWeight.bold)),
        if (p.platform != null && !pass)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(app.settings.ja ? '${p.platform}番線' : 'P${p.platform}', style: TextStyle(color: pal.dim, fontSize: 11)),
          ),
      ]),
    );
  }
}

class _TransferStrip extends StatelessWidget {
  final PassengerController pc;
  final RideLeg from, to;
  final TicketPalette pal;
  const _TransferStrip({required this.pc, required this.from, required this.to, required this.pal});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final net = app.planner?.network(pc.ticket.journey.serviceDate);
    final walk = from.toStation == to.fromStation ? 0 : null;
    final c = Connection(from.toStation, from, to, walk ?? 0,
        net?.minTransferById[from.toStation] ?? 120);
    final r = c.rate();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: pal.accent2.withAlpha(160)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Icon(Icons.transfer_within_a_station, color: pal.accent2),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${app.stationName(from.toStation)} · ${(c.availableSec / 60).floor()}${app.pick('分', ' min')} · '
            '${from.arrivalPlatform ?? '?'} → ${to.departurePlatform ?? '?'}${app.settings.ja ? '番線' : ''} · '
            '${app.settings.ja ? r.ja : r.en}'
            '${walk == null ? ' · ${app.pick('徒歩（推定）', 'walk (estimated)')}' : ''}',
            style: TextStyle(color: pal.text, fontSize: 12),
          ),
        ),
      ]),
    );
  }
}

class _ProgressStrip extends StatelessWidget {
  final PassengerController pc;
  final TicketPalette pal;
  final double phase;
  final bool anim;
  const _ProgressStrip({required this.pc, required this.pal, required this.phase, required this.anim});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final st = pc.state;
    final stops = pc.stops;
    final frac = st?.fraction ?? 0;
    final total = st?.totalM;
    final milestones = <double>[
      for (var i = 0; i < stops.length; i++) if (stops[i].role != StopRole.pass) stops.length <= 1 ? 0 : i / (stops.length - 1)
    ];
    final passedMilestones = st == null
        ? -1
        : [for (var i = 0; i <= st.lastPassedStop && i < stops.length; i++) if (stops[i].role != StopRole.pass) i].length - 1;
    final estimated = st?.source != ProgressSource.passengerGps;
    final r = pc.ticket.journey.rides[stops.isEmpty ? 0 : stops[(st?.nextStop ?? 0).clamp(0, stops.length - 1)].legIndex];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          return SizedBox(
            height: 64,
            child: Stack(children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: TrackPainter(
                    fraction: frac,
                    stopFractions: milestones,
                    lastPassed: passedMilestones,
                    track: pal.dim,
                    accent: pal.accent,
                    dim: pal.dim,
                    estimated: estimated,
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeInOut,
                left: (12 + (w - 24) * frac - 30).clamp(0.0, w < 60 ? 0.0 : w - 60).toDouble(),
                top: 4,
                child: SizedBox(
                  width: 60,
                  height: 34,
                  child: CustomPaint(painter: CartoonTrainPainter(cartoonFor(r.trip), pal.accent, phase,
                      animate: anim && pc.running)),
                ),
              ),
            ]),
          );
        }),
        Wrap(spacing: 14, runSpacing: 4, children: [
          Text('${(frac * 100).round()}%', style: TextStyle(color: pal.accent, fontWeight: FontWeight.bold, fontSize: 16)),
          if (total != null && st?.doneM != null)
            Text('${(st!.doneM! / 1000).toStringAsFixed(1)} / ${(total / 1000).toStringAsFixed(1)} km'
                ' (${app.pick('残り', 'left')} ${((total - st.doneM!) / 1000).toStringAsFixed(1)} km)',
                style: TextStyle(color: pal.text, fontSize: 12)),
          if (st?.remainingSec != null)
            Text('${app.pick('残り時間', 'Remaining')} ${ServiceTime.duration(st!.remainingSec!, japanese: app.settings.ja)}',
                style: TextStyle(color: pal.text, fontSize: 12)),
          if (st?.etaSec != null)
            Text('${app.pick('到着予定', 'ETA')} ${ServiceTime.hhmm(st!.etaSec!)}', style: TextStyle(color: pal.text, fontSize: 12)),
          if (st?.nextStop != null)
            Text('${app.pick('次は', 'Next')} ${app.stationName(stops[st!.nextStop!].stationId)}',
                style: TextStyle(color: pal.accent2, fontSize: 12, fontWeight: FontWeight.bold)),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          Icon(statusIcon(st?.source.status ?? DataStatus.unavailable), size: 14, color: pal.dim),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              '${app.settings.ja ? (st?.source.ja ?? '') : (st?.source.en ?? '')}'
              '${st?.source == ProgressSource.passengerGps ? app.pick('（列車の公式位置ではありません）', ' (not an official train position)') : ''}'
              '${pc.lowPower ? app.pick(' · 省電力モード', ' · low-power mode') : ''}',
              style: TextStyle(color: pal.dim, fontSize: 11),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _ArrivalOverlay extends StatelessWidget {
  final TicketPalette pal;
  final ValueNotifier<double> anim;
  final VoidCallback onClose;
  const _ArrivalOverlay({required this.pal, required this.anim, required this.onClose});
  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: GestureDetector(
        onTap: onClose,
        child: Container(
          color: Colors.black.withAlpha(215),
          child: ValueListenableBuilder<double>(
            valueListenable: anim,
            builder: (_, __, ___) => Stack(children: [
              Positioned.fill(child: CustomPaint(painter: ParticlePainter(Particle.sakura, anim.value, pal.accent))),
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Transform.scale(
                    scale: 1 + 0.04 * (1 + (anim.value * 6.28).remainder(1)),
                    child: Text('ご乗車ありがとうございます！',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: pal.accent,
                            shadows: [Shadow(color: pal.accent, blurRadius: 18)])),
                  ),
                  const SizedBox(height: 8),
                  Text('ごじょうしゃありがとうございます！', style: TextStyle(color: pal.text)),
                  Text('Thank you for travelling with us!', style: TextStyle(color: pal.dim, fontStyle: FontStyle.italic)),
                  const SizedBox(height: 18),
                  SizedBox(width: 120, height: 70, child: CustomPaint(painter: CartoonTrainPainter(CartoonTrain.commuter, pal.accent, anim.value))),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
