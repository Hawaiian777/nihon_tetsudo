import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:tetsudo_core/tetsudo_core.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../state/settings.dart';

/// Passenger Mode (§37.7): local GPS progress, station progression,
/// reminders, transfer alerts and arrival alarm.
class PassengerController extends ChangeNotifier {
  final AppState app;
  PersonalTicket ticket;
  late List<ProgressStop> stops;
  late ProgressTracker _tracker;
  ProgressState? state;
  Timer? _timer;
  StreamSubscription<GpsFix>? _gpsSub;
  GpsFix? _fix;
  bool lowPower = false;
  bool arrivedShown = false;
  RerouteResult? reroute;
  final Set<String> _sent = {};

  PassengerController(this.app, this.ticket) {
    _rebuild();
    _tick();
  }

  bool get running => ticket.state == TicketState.active;

  void _rebuild() {
    final j = app.live.hasAny ? app.live.apply(ticket.journey) : ticket.journey;
    stops = stationProgression(j, lineStationOrder: (lid) => app.lines[lid]?.stationIds ?? const []);
    final locs = <String, LatLng>{
      for (final s in stops)
        if (app.station(s.stationId)?.location != null) s.stationId: app.station(s.stationId)!.location!
    };
    _tracker = ProgressTracker(j, stops, locs, shapeFor: (leg) {
      final id = leg.trip.shapeId;
      final shape = id == null ? null : app.timetable?.shapes[id];
      return shape == null ? const [] : [shape];
    });
  }

  Future<void> start() async {
    ticket.state = TicketState.active;
    ticket.startedAt ??= DateTime.now().toUtc();
    app.monitoring = true;
    final level = await app.battery.level();
    lowPower = level != null && level < 20;
    final gpsOk = await app.location.startTracking(lowPower: lowPower);
    if (gpsOk) {
      _gpsSub = app.location.fixes.listen((f) {
        _fix = f;
        _tick();
      });
    }
    if (app.settings.ticket.keepAwake) {
      try {
        await WakelockPlus.enable();
      } catch (_) {}
    }
    _scheduleReminders();
    _timer = Timer.periodic(Duration(seconds: lowPower ? 60 : 15), (_) => _tick());
    await app.persistTickets();
    _tick();
  }

  Future<void> pause() async {
    ticket.state = TicketState.paused;
    await _stopTracking();
    await app.persistTickets();
    notifyListeners();
  }

  Future<void> end({bool completed = false}) async {
    ticket.state = completed ? TicketState.completed : TicketState.planned;
    if (completed) ticket.completedAt = DateTime.now().toUtc();
    await _stopTracking();
    await app.persistTickets();
    notifyListeners();
  }

  Future<void> _stopTracking() async {
    _timer?.cancel();
    _timer = null;
    await _gpsSub?.cancel();
    _gpsSub = null;
    await app.location.stopTracking();
    app.notifier.cancelAll();
    app.monitoring = false;
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }

  void _scheduleReminders() {
    final prefs = app.settings.notifications;
    final j = ticket.journey;
    for (final r in j.rides) {
      final at = j.serviceDate.instantAt(r.departure);
      if (prefs.enabled.contains(NotificationKind.departure.name)) {
        for (final m in prefs.reminderMinutes) {
          app.notifier.remind(at, Duration(minutes: m), () => _notify(NotificationKind.departure,
              '${app.stationName(r.fromStation)} ${ServiceTime.hhmm(r.departure)}',
              app.pick('$m分後に発車：${r.trip.category.ja} ${r.trip.shortName}', 'Departs in $m min: ${r.trip.shortName}')));
        }
      }
    }
  }

  void _notify(NotificationKind k, String title, String body) {
    if (!app.settings.notifications.enabled.contains(k.name)) return;
    if (!_sent.add('$k|$title')) return;
    app.notifier.show(k, title, body,
        accentArgb: app.settings.color(ColorKey.notifications),
        sound: app.settings.notifications.sound,
        vibrate: app.settings.notifications.vibration);
  }

  void _tick() {
    final j = ticket.journey;
    final now = serviceSecondsNow(j.serviceDate);
    final recent = _fix != null && DateTime.now().toUtc().difference(_fix!.timeUtc).inSeconds < 90 ? _fix : null;
    final s = _tracker.update(nowSec: now, gps: running ? recent : null);
    state = s;
    for (var i = 0; i <= s.lastPassedStop && i < stops.length; i++) {
      ticket.completedStops.add(i);
    }
    if (running) {
      // Upcoming station & transfer reminders.
      final next = s.nextStop;
      if (next != null) {
        final st = stops[next];
        final eta = (st.scheduledArr ?? st.scheduledDep ?? 0) - now;
        if (st.role == StopRole.transfer && eta < 240) {
          _notify(NotificationKind.transfer, app.pick('まもなく乗換', 'Transfer soon'), app.stationName(st.stationId));
        } else if (st.role == StopRole.destination && eta < 240) {
          _notify(NotificationKind.approaching, app.pick('まもなく到着', 'Approaching destination'), app.stationName(st.stationId));
        } else if (eta < 120 && st.role == StopRole.stop) {
          _notify(NotificationKind.approaching, app.pick('次は', 'Next'), app.stationName(st.stationId));
        }
      }
      // Live connection check (§37.5).
      if (app.live.hasAny && app.planner != null) {
        reroute = TransferMonitor(app.planner!).evaluate(ticket.journey, app.live);
        if (reroute!.brokenConnections.isNotEmpty) {
          _notify(NotificationKind.missed, app.pick('乗換に間に合わない可能性', 'Connection at risk'),
              app.pick('代わりの経路があります', 'Alternative routes available'));
        }
      }
      if (s.arrived && !arrivedShown) {
        arrivedShown = true;
        _arrived();
      }
    }
    notifyListeners();
  }

  Future<void> _arrived() async {
    try {
      await AudioPlayer().play(AssetSource('sounds/arrival_chime.wav'));
    } catch (_) {}
    await end(completed: true);
  }

  /// Replace the itinerary with an alternative, keeping the original (§37.5).
  Future<void> applyReroute(Journey j) async {
    final idx = app.tickets.indexOf(ticket);
    ticket = ticket.rerouted(j);
    if (idx >= 0) app.tickets[idx] = ticket;
    reroute = null;
    _rebuild();
    await app.persistTickets();
    _tick();
  }

  void refreshLive() {
    _rebuild();
    _tick();
  }

  @override
  void dispose() {
    if (running) {
      _timer?.cancel();
      _gpsSub?.cancel();
    }
    super.dispose();
  }
}
