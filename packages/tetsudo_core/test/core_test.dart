import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:tetsudo_core/tetsudo_core.dart';
import 'package:test/test.dart';

import 'fixtures/fictional_feed.dart';

const date = JstDate(2026, 12, 3); // a Thursday
int t(int h, int m) => h * 3600 + m * 60;

GtfsImportResult load() => const GtfsImporter().import(fictionalFeed,
    feedId: 'fx', attribution: 'Fictional test feed', redistributable: false);

String sid(String s) => 'fx:$s';

void main() {
  group('Service time (§23)', () {
    test('parses GTFS times beyond 24:00', () {
      expect(ServiceTime.parse('25:15:00'), 25 * 3600 + 15 * 60);
      expect(ServiceTime.parse('24:30'), 24 * 3600 + 30 * 60);
      expect(ServiceTime.hhmm(t(25, 15)), '01:15');
      expect(ServiceTime.gtfs(t(25, 15)), '25:15:00');
      expect(ServiceTime.isAfterMidnight(t(24, 0)), isTrue);
      expect(() => ServiceTime.parse('12:61:00'), throwsFormatException);
    });

    test('JST is fixed UTC+9 regardless of device zone', () {
      final instant = DateTime.utc(2026, 12, 2, 15, 30); // 00:30 JST on 12-03
      expect(JstDate.today(instant), const JstDate(2026, 12, 3));
      expect(date.instantAt(t(6, 5)), DateTime.utc(2026, 12, 2, 21, 5));
      expect(date.weekdayJa, '木');
      expect(wareki(date), '令和8年12月3日');
    });
  });

  group('Japanese holidays', () {
    test('2026 holidays incl. substitute and citizens\' holiday', () {
      expect(JpHolidays.nameOf(const JstDate(2026, 1, 1)), '元日');
      expect(JpHolidays.nameOf(const JstDate(2026, 1, 12)), '成人の日');
      expect(JpHolidays.nameOf(const JstDate(2026, 2, 23)), '天皇誕生日');
      expect(JpHolidays.nameOf(const JstDate(2026, 3, 20)), '春分の日');
      expect(JpHolidays.nameOf(const JstDate(2026, 5, 6)), '振替休日');
      expect(JpHolidays.nameOf(const JstDate(2026, 9, 21)), '敬老の日');
      expect(JpHolidays.nameOf(const JstDate(2026, 9, 22)), '国民の休日');
      expect(JpHolidays.nameOf(const JstDate(2026, 9, 23)), '秋分の日');
      expect(JpHolidays.nameOf(const JstDate(2026, 10, 12)), 'スポーツの日');
      expect(JpHolidays.isHoliday(const JstDate(2026, 12, 3)), isFalse);
      expect(JpHolidays.dayType(const JstDate(2026, 12, 5)), DayType.saturday);
      expect(JpHolidays.dayType(const JstDate(2026, 11, 23)), DayType.sundayHoliday);
    });
  });

  group('Kana & search (§6, §11)', () {
    test('transliterates verified kana; never kanji', () {
      expect(Kana.toRomaji('おたる'), 'otaru');
      expect(Kana.toRomaji('さっぽろ'), 'sapporo');
      expect(Kana.toRomaji('しんちとせくうこう'), 'shinchitosekūkō');
      expect(Kana.toRomaji('とうきょう'), 'tōkyō');
      expect(Kana.toHiragana('ヘイエキ'), 'へいえき');
      expect(Kana.searchKey('Tōkyō'), Kana.searchKey('toukyou'));
    });

    test('finds stations by kanji, kana, katakana, romaji, English, code', () {
      final r = load();
      final idx = StationIndex(r.stations);
      expect(idx.search('乙駅').first.station.id, sid('OTSU'));
      expect(idx.search('おつ').first.station.id, sid('OTSU'));
      expect(idx.search('オツ').first.station.id, sid('OTSU'));
      expect(idx.search('otsu').first.station.id, sid('OTSU'));
      expect(idx.search('Ko').first.station.id, sid('KO'));
      expect(idx.search('T03').first.station.id, sid('HEI'));
      expect(idx.search('ｔ０３').first.station.id, sid('HEI'));
    });

    test('readings missing from data stay missing (no guessing)', () {
      final r = load();
      final tei = r.stations.firstWhere((s) => s.id == sid('TEI'));
      expect(tei.name.kana, isNull);
      expect(tei.name.kanaQuality, ReadingQuality.missing);
      final hei = r.stations.firstWhere((s) => s.id == sid('HEI'));
      expect(hei.name.kana, 'へいえき');
      expect(hei.name.romajiQuality, ReadingQuality.derived);
    });

    test('nearest station is computed on-device', () {
      final idx = StationIndex(load().stations);
      final n = idx.nearest(const LatLng(43.001, 141.199));
      expect(n.first.station.id, sid('HEI'));
      expect(n.first.distanceM, lessThan(200));
    });
  });

  group('GTFS import', () {
    test('classifies categories and named services (§5)', () {
      final tt = load().timetable;
      final rapid = tt.trips.firstWhere((x) => x.id == 'rapid0605');
      expect(rapid.category, TrainCategory.rapid);
      expect(rapid.tags, contains(TrainCategory.airport));
      expect(rapid.named?.name, '快速エアポート');
      final ltd = tt.trips.firstWhere((x) => x.id == 'ltd0700');
      expect(ltd.category, TrainCategory.limitedExpress);
      expect(ltd.named?.name, 'ライラック');
      expect(ltd.named?.number, 1);
      final local = tt.trips.firstWhere((x) => x.id == 'local0600');
      expect(local.named, isNull);
    });

    test('classifier keeps 特別快速/新快速/快速急行 distinct', () {
      const c = CategoryClassifier();
      expect(c.classify(routeType: 2, tripName: '特別快速').primary, TrainCategory.specialRapid);
      expect(c.classify(routeType: 2, tripName: '新快速').primary, TrainCategory.newRapid);
      expect(c.classify(routeType: 2, tripName: '快速急行').primary, TrainCategory.express);
      expect(c.classify(routeType: 2, tripName: '区間快速').primary, TrainCategory.sectionRapid);
      final s = c.classify(routeType: 2, tripName: 'サンライズ出雲');
      expect(s.tags, containsAll([TrainCategory.sleeper, TrainCategory.overnight]));
      expect(c.classify(routeType: 1).primary, TrainCategory.subway);
      expect(c.classify(routeType: 0).primary, TrainCategory.tram);
      expect(c.classify(routeType: 12).primary, TrainCategory.monorail);
    });

    test('merges block_id through-running into one train', () {
      final tt = load().timetable;
      final thru = tt.trips.where((x) => x.isThroughRunning).toList();
      expect(thru, hasLength(1));
      expect(thru.single.segments.map((s) => s.lineId), ['fx:L1', 'fx:L3']);
      expect(thru.single.stops.map((s) => s.stationId), [sid('KO'), sid('TEI'), sid('KI')]);
    });

    test('child platforms resolve to parent station with platform code', () {
      final tt = load().timetable;
      final local = tt.trips.firstWhere((x) => x.id == 'local0600');
      expect(local.stops.first.stationId, sid('KO'));
      expect(local.stops.first.platform, '1');
    });

    test('pack JSON round-trip', () {
      final r = load();
      final pack = DataPack(
        meta: PackMeta(id: 'test', titleJa: 'テスト', titleEn: 'Test', version: '1', builtAt: DateTime.utc(2026)),
        operators: r.operators, lines: r.lines, stations: r.stations, timetable: r.timetable,
      );
      final back = DataPack.fromJson(pack.toJson());
      expect(back.stations.length, r.stations.length);
      expect(back.timetable!.trips.length, r.timetable.trips.length);
      expect(back.timetable!.calendar.isActive('ALL', const JstDate(2026, 12, 24)), isFalse);
    });
  });

  group('Routing (§6, §7, §30)', () {
    late JourneyPlanner planner;
    setUp(() => planner = JourneyPlanner(load().timetable));

    test('earliest arrival respects minimum transfer time', () {
      final net = planner.network(date);
      final js = net.route(origins: [sid('KO')], destinations: [sid('BO')], departAt: t(6, 0));
      final best = js.last;
      expect(best.arrival, t(6, 37)); // rapid 06:05 → 丙 06:15 (+3 min) → 06:22
      expect(best.transfers, 1);
      expect(best.rides.first.trip.id, 'rapid0605');
    });

    test('category exclusion changes the result; local misses the tight 06:22', () {
      final res = planner.search(SearchRequest(
        origins: [sid('KO')], destinations: [sid('BO')], date: date, timeSec: t(6, 0),
        filter: const ServiceFilter(mode: FilterMode.exclude, categories: {TrainCategory.rapid}),
        alternatives: 1,
      ));
      expect(res.journeys.first.arrival, t(6, 40));
      expect(res.journeys.first.rides.first.trip.id, 'local0600');
    });

    test('direct-only is independent from category (rapid can be direct)', () {
      final res = planner.search(SearchRequest(
          origins: [sid('KO')], destinations: [sid('TEI')], date: date, timeSec: t(6, 0),
          directOnly: true, alternatives: 3));
      expect(res.journeys.every((j) => j.isDirect), isTrue);
      expect(res.journeys.map((j) => j.rides.first.trip.id), contains('rapid0605'));
    });

    test('local-only preset excludes rapid and limited express', () {
      final res = planner.search(SearchRequest(
          origins: [sid('KO')], destinations: [sid('TEI')], date: date, timeSec: t(6, 0),
          presets: {SearchPreset.localOnly}, alternatives: 5));
      expect(res.journeys.every((j) => j.rides.every((r) => r.trip.category == TrainCategory.local)), isTrue);
    });

    test('named-service isolation (e.g. only ライラック)', () {
      final res = planner.search(SearchRequest(
          origins: [sid('KO')], destinations: [sid('TEI')], date: date, timeSec: t(5, 0),
          filter: const ServiceFilter(namedServices: {'ライラック'}), alternatives: 3));
      expect(res.journeys.first.departure, t(7, 0));
      expect(res.journeys.every((j) => j.rides.every((r) => r.trip.named?.name == 'ライラック')), isTrue);
    });

    test('through-running counts as zero transfers', () {
      final js = planner.network(date)
          .route(origins: [sid('KO')], destinations: [sid('KI')], departAt: t(7, 30));
      expect(js.last.arrival, t(8, 50));
      expect(js.last.transfers, 0);
    });

    test('previous service day trips after midnight are visible', () {
      final js = planner.network(date)
          .route(origins: [sid('HEI')], destinations: [sid('TEI')], departAt: t(0, 5));
      expect(js.last.arrival, t(0, 20));
    });

    test('calendar exceptions remove service', () {
      final js = planner.network(const JstDate(2026, 12, 24))
          .route(origins: [sid('KO')], destinations: [sid('TEI')], departAt: t(6, 0), horizonSec: 6 * 3600);
      expect(js, isEmpty);
    });

    test('arrive-by returns the latest departure that arrives in time', () {
      final res = planner.search(SearchRequest(
          origins: [sid('KO')], destinations: [sid('TEI')], date: date, timeSec: t(6, 35),
          mode: SearchMode.arriveBy, alternatives: 2));
      expect(res.journeys.first.departure, t(6, 5));
      expect(res.journeys.first.arrival, lessThanOrEqualTo(t(6, 35)));
    });

    test('sorting: fewest transfers and cheapest with unavailable fares last', () {
      final a = planner.network(date).route(origins: [sid('KO')], destinations: [sid('BO')], departAt: t(6, 0));
      final sorted = sortJourneys(a, JourneySort.fewestTransfers);
      expect(sorted.first.transfers, lessThanOrEqualTo(sorted.last.transfers));
      final c = sortJourneys(a, JourneySort.cheapest, fareOf: (_) => null);
      expect(c, hasLength(a.length));
    });
  });

  group('First / last train (§8)', () {
    test('last train actually reaches the destination, after midnight', () {
      final p = JourneyPlanner(load().timetable);
      final r = p.firstLast(origins: [sid('KO')], destinations: [sid('TEI')], date: date, fromSec: t(12, 0));
      expect(r.lastAny!.departure, t(23, 50));
      expect(r.lastAny!.arrival, t(24, 20));
      expect(r.lastAny!.warnings, contains(JourneyWarning.afterMidnight));
      expect(r.firstAny!.arrival, t(6, 22));
      expect(r.lastShinkansen, isNull);
      expect(r.reliable, isTrue);
    });

    test('last train to a destination needing a transfer', () {
      final p = JourneyPlanner(load().timetable);
      final r = p.firstLast(origins: [sid('KO')], destinations: [sid('BO')], date: date);
      expect(r.lastAny!.departure, t(6, 5)); // no later connection to 戊駅 exists
      expect(r.lastDirect, isNull);
    });

    test('flags incomplete coverage instead of guessing', () {
      final p = JourneyPlanner(load().timetable);
      final r = p.firstLast(origins: [sid('KO')], destinations: ['n02:otaru'], date: date);
      expect(r.reliable, isFalse);
      expect(r.warnings, contains(JourneyWarning.incompleteCoverage));
      expect(r.lastAny, isNull);
    });
  });

  group('Live data, transfers, rerouting (§13, §14)', () {
    test('delay breaks a connection and a reroute is proposed', () {
      final p = JourneyPlanner(load().timetable);
      final orig = p.network(date)
          .route(origins: [sid('KO')], destinations: [sid('BO')], departAt: t(6, 0)).last;
      final live = LiveSnapshot(
          trips: {'rapid0605': const TripLive(delaySec: 480)}, fetchedAt: DateTime.now().toUtc());
      final res = TransferMonitor(p).evaluate(orig, live);
      expect(res.brokenConnections, hasLength(1));
      expect(res.options, isNotEmpty);
      expect(res.options.first.journey.arrival, t(6, 50));
      expect(res.original.signature, orig.signature); // original preserved
      expect(res.live.rides.first.status, DataStatus.delayed);
    });

    test('no live data ⇒ SCHEDULED, never assumed on time', () {
      final p = JourneyPlanner(load().timetable);
      final j = p.network(date).route(origins: [sid('KO')], destinations: [sid('TEI')], departAt: t(6, 0)).last;
      final applied = LiveSnapshot.empty.apply(j);
      expect(applied.rides.first.status, DataStatus.scheduled);
    });

    test('connection rating thresholds', () {
      final p = JourneyPlanner(load().timetable);
      final net = p.network(date);
      final j = net.route(origins: [sid('KO')], destinations: [sid('BO')], departAt: t(6, 0)).last;
      final c = j.connections(net.minTransferById).single;
      expect(c.requiredSec, 180);
      expect(c.scheduledSlack, 240);
      expect(c.rate(), ConnectionRating.tight);
    });
  });

  group('Fares (§15)', () {
    test('published single-ride fare is SCHEDULED; multi-ride is ESTIMATED', () {
      final r = load();
      final p = JourneyPlanner(r.timetable);
      final calc = FareCalculator(r.timetable.fares);
      final direct = p.network(date).route(origins: [sid('KO')], destinations: [sid('TEI')], departAt: t(6, 0)).last;
      final f1 = calc.calculate(direct);
      expect(f1.total.value, 640);
      expect(f1.total.status, DataStatus.scheduled);
      final xfer = p.network(date).route(origins: [sid('KO')], destinations: [sid('BO')], departAt: t(6, 0)).last;
      expect(calc.calculate(xfer).total.status, DataStatus.estimated);
      expect(FareBreakdown.format(calc.calculate(xfer).total), '≈ ¥640');
    });

    test('missing surcharge ⇒ "Fare unavailable", never invented', () {
      final r = load();
      final p = JourneyPlanner(r.timetable);
      final res = p.search(SearchRequest(origins: [sid('KO')], destinations: [sid('TEI')], date: date,
          timeSec: t(6, 50), filter: const ServiceFilter(namedServices: {'ライラック'}), alternatives: 1));
      final f = FareCalculator(r.timetable.fares).calculate(res.journeys.single);
      expect(f.total.hasValue, isFalse);
      expect(FareBreakdown.format(f.total), 'Fare unavailable');
    });
  });

  group('GTFS-Realtime decoding', () {
    test('decodes trip update with negative delay, cancellation and alert', () {
      final bytes = _sampleFeed();
      final f = GtfsRtFeed.decode(bytes);
      expect(f.timestamp, 1764716400);
      expect(f.tripUpdates.first.tripId, 'rapid0605');
      expect(f.tripUpdates.first.delay, -60);
      expect(f.tripUpdates.first.stops.first.stopId, 'HEI');
      expect(f.tripUpdates.first.stops.first.arrivalDelay, 300);
      expect(f.tripUpdates[1].cancelled, isTrue);
      expect(f.alerts.single.header['ja'], '運転見合わせ');
      expect(f.alerts.single.effect, 1);
      expect(f.vehicles.single.lat, closeTo(43.0, 1e-4));
    });
  });

  group('ODPT normalisation', () {
    test('train information status', () {
      final s = OdptStatusProvider.parseTrainInformation({
        'odpt:railway': 'odpt.Railway:Toei.Asakusa',
        'odpt:trainInformationStatus': {'ja': '運転見合わせ', 'en': 'Suspended'},
        'odpt:trainInformationText': {'ja': '信号故障のため運転を見合わせています。'},
        'dc:date': '2026-12-03T08:00:00+09:00',
      }, odptAllowedOperators.first);
      expect(s.condition, LineCondition.suspended);
      expect(s.cause, DisruptionCause.signal);
      expect(s.textJa, contains('信号故障'));
      expect(s.source.licence, 'CC BY 4.0');
    });

    test('timetable wraps past midnight and chains nextTrainTimetable', () {
      final tt = const OdptTimetableConverter().timetable([
        {
          'owl:sameAs': 'a', 'odpt:railway': 'R1', 'odpt:calendar': 'odpt.Calendar:Weekday',
          'odpt:trainType': 'odpt.TrainType:X.Local', 'odpt:nextTrainTimetable': ['b'],
          'odpt:trainTimetableObject': [
            {'odpt:departureTime': '23:50', 'odpt:departureStation': 'S1'},
            {'odpt:arrivalTime': '00:05', 'odpt:arrivalStation': 'S2'},
          ],
        },
        {
          'owl:sameAs': 'b', 'odpt:railway': 'R2', 'odpt:calendar': 'odpt.Calendar:Weekday',
          'odpt:trainTimetableObject': [
            {'odpt:departureTime': '00:07', 'odpt:departureStation': 'S2'},
            {'odpt:arrivalTime': '00:20', 'odpt:arrivalStation': 'S3'},
          ],
        },
      ], feedId: 'o', op: odptAllowedOperators.first, validFrom: date, validTo: date.addDays(30));
      expect(tt.trips, hasLength(1));
      final trip = tt.trips.single;
      expect(trip.stops.last.arr, t(24, 20));
      expect(trip.segments, hasLength(2));
      expect(tt.calendar.isActive('Weekday', date), isTrue);
      expect(tt.calendar.isActive('Weekday', const JstDate(2026, 12, 5)), isFalse);
      expect(tt.calendar.isActive('SaturdayHoliday', const JstDate(2026, 12, 5)), isTrue);
    });
  });

  group('Ticketed Passenger (§37)', () {
    late Journey j;
    late Map<String, LatLng> locs;
    setUp(() {
      final r = load();
      j = JourneyPlanner(r.timetable).network(date)
          .route(origins: [sid('KO')], destinations: [sid('TEI')], departAt: t(5, 59)).last;
      locs = {for (final s in r.stations) if (s.location != null) s.id: s.location!};
    });

    test('reference is personal, not an official-looking code', () {
      final ticket = PersonalTicket.create(j, now: DateTime.utc(2026, 12, 3));
      expect(ticket.reference, startsWith('MY-261203-'));
      expect(notValidForBoardingEn, contains('Not Valid for Boarding'));
    });

    test('progression lists stops, passes (no invented times) and destination', () {
      final rapid = PersonalTicket.create(j).journey;
      final prog = stationProgression(rapid,
          lineStationOrder: (_) => [sid('KO'), sid('OTSU'), sid('HEI'), sid('TEI')]);
      expect(prog.first.role, StopRole.departure);
      expect(prog.last.role, StopRole.destination);
      if (rapid.rides.single.trip.id == 'rapid0605') {
        final pass = prog.firstWhere((p) => p.role == StopRole.pass);
        expect(pass.stationId, sid('OTSU'));
        expect(pass.scheduledArr, isNull);
        expect(pass.scheduledDep, isNull);
      }
    });

    test('GPS progress vs timetable estimate are distinguished', () {
      final prog = stationProgression(j);
      final tr = ProgressTracker(j, prog, locs);
      final onRoute = tr.update(nowSec: t(6, 12),
          gps: GpsFix(const LatLng(43.0005, 141.15), 30, DateTime.utc(2026)));
      expect(onRoute.source, ProgressSource.passengerGps);
      expect(onRoute.fraction, closeTo(0.5, 0.05));

      final tr2 = ProgressTracker(j, prog, locs);
      final off = tr2.update(nowSec: t(6, 12),
          gps: GpsFix(const LatLng(44.0, 142.0), 30, DateTime.utc(2026)));
      expect(off.source, ProgressSource.timetableEstimated);

      final done = tr2.update(nowSec: t(7, 0));
      expect(done.arrived, isTrue);
    });

    test('ticket + journey JSON round-trip', () {
      final tk = PersonalTicket.create(j, passengerName: 'Nick');
      final back = PersonalTicket.fromJson(tk.toJson());
      expect(back.reference, tk.reference);
      expect(back.journey.signature, j.signature);
      expect(back.passengerName, 'Nick');
    });

    test('stamps and statistics from completed tickets', () {
      final r = load();
      final tk = PersonalTicket.create(j)
        ..state = TicketState.completed
        ..completedAt = DateTime.utc(2026, 12, 3, 22);
      final book = StampBook.from([tk], {for (final s in r.stations) s.id: s});
      expect(book.stats.journeys, 1);
      expect(book.stamps.where((s) => s.kind == StampKind.station), isNotEmpty);
    });
  });

  group('Export (§27)', () {
    test('ICS uses UTC instants of JST times', () {
      final j = JourneyPlanner(load().timetable).network(date)
          .route(origins: [sid('KO')], destinations: [sid('TEI')], departAt: t(6, 0)).last;
      final ics = journeyToIcs(j, (s) => s);
      expect(ics, contains('BEGIN:VEVENT'));
      expect(ics, contains('DTSTART:20261202T21'));
      expect(googleCalendarUrl(j, (s) => s).host, 'calendar.google.com');
    });
  });

  group('Weather (§21-H)', () {
    test('JMA atom parsing filters warnings by prefecture', () {
      const xml = '<feed><entry><title>気象警報・注意報</title><updated>2026-12-03T00:00:00Z</updated>'
          '<content type="text">【北海道】石狩地方に大雪警報</content><link href="https://x.invalid/a.xml"/></entry>'
          '<entry><title>天気概況</title><content>晴れ</content></entry></feed>';
      final w = JmaWeatherProvider.parseAtom(xml, prefectureFilter: '北海道');
      expect(w, hasLength(1));
      expect(w.single.summary, contains('大雪警報'));
    });
  });

  group('Pack format & station merging (§22)', () {
    test('reads a pack produced by tools/build_dataset.py', () {
      final j = jsonDecode(File('test/fixtures/python_pack_fixture.json').readAsStringSync()) as Map;
      final pack = DataPack.fromJson(j.cast<String, Object?>());
      expect(pack.meta.region, Region.hokkaido);
      expect(pack.meta.sources.map((s) => s.providerId), containsAll(['n02', 'wikidata']));
      final otsu = pack.stations.firstWhere((s) => s.name.kanji == '乙');
      expect(otsu.name.kana, 'おつ');
      expect(otsu.name.kanaQuality, ReadingQuality.verified);
      expect(otsu.lineIds, hasLength(2));
      expect(pack.lines.first.geometry, isNotEmpty);
    });

    test('GTFS stations merge into N02 stations (駅 suffix ignored) and timetable is remapped', () {
      final n02 = [
        const Station(id: 'n02:ko', name: StationName(kanji: '甲'), location: LatLng(43.0, 141.0)),
        const Station(id: 'n02:hei', name: StationName(kanji: '丙'), location: LatLng(43.0, 141.2)),
      ];
      final r = load();
      final merger = StationMerger();
      final (merged, alias) = merger.merge([n02, r.stations]);
      expect(alias[sid('KO')], 'n02:ko');
      expect(alias[sid('HEI')], 'n02:hei');
      final ko = merged.firstWhere((s) => s.id == 'n02:ko');
      expect(ko.name.kana, 'こう'); // reading filled from the operator feed, 駅 part dropped
      final tt = r.timetable.remap(alias);
      final net = JourneyPlanner(tt).network(date);
      final js = net.route(origins: ['n02:ko'], destinations: [sid('BO')], departAt: t(6, 0));
      expect(js.last.arrival, t(6, 37));
      expect(normalizeStationName('大沼駅（北海道）'), '大沼');
    });
  });
}

// ---- tiny protobuf writer for the GTFS-RT test ----
class _W {
  final List<int> b = [];
  void varint(int v) {
    if (v < 0) {
      // int32 negative → 10-byte two's complement (VM only; tests run on VM).
      var u = v;
      for (var i = 0; i < 9; i++) {
        b.add((u & 0x7f) | 0x80);
        u >>= 7;
      }
      b.add(1);
      return;
    }
    while (v >= 0x80) {
      b.add((v & 0x7f) | 0x80);
      v >>= 7;
    }
    b.add(v);
  }

  void key(int n, int w) => varint((n << 3) | w);
  void str(int n, String s) {
    final u = s.codeUnits.any((c) => c > 127) ? _utf8(s) : s.codeUnits;
    key(n, 2);
    varint(u.length);
    b.addAll(u);
  }

  void msg(int n, _W m) {
    key(n, 2);
    varint(m.b.length);
    b.addAll(m.b);
  }

  void int32(int n, int v) {
    key(n, 0);
    varint(v);
  }

  void float(int n, double v) {
    key(n, 5);
    final d = ByteData(4)..setFloat32(0, v, Endian.little);
    b.addAll(d.buffer.asUint8List());
  }

  static List<int> _utf8(String s) {
    final out = <int>[];
    for (final r in s.runes) {
      if (r < 0x80) {
        out.add(r);
      } else if (r < 0x800) {
        out..add(0xC0 | (r >> 6))..add(0x80 | (r & 0x3f));
      } else {
        out..add(0xE0 | (r >> 12))..add(0x80 | ((r >> 6) & 0x3f))..add(0x80 | (r & 0x3f));
      }
    }
    return out;
  }
}

Uint8List _sampleFeed() {
  final header = _W()..str(1, '2.0')..int32(3, 1764716400);
  final trip1 = _W()..str(1, 'rapid0605');
  final arr = _W()..int32(1, 300);
  final stu = _W()..msg(2, arr)..str(4, 'HEI');
  final tu1 = _W()..msg(1, trip1)..msg(2, stu)..int32(5, -60);
  final trip2 = _W()..str(1, 'b0622')..int32(4, 3);
  final tu2 = _W()..msg(1, trip2);
  final tr = _W()..str(1, '運転見合わせ')..str(2, 'ja');
  final ts = _W()..msg(1, tr);
  final alert = _W()..int32(7, 1)..msg(10, ts);
  final pos = _W()..float(1, 43.0)..float(2, 141.1);
  final veh = _W()..msg(1, _W()..str(1, 'rapid0605'))..msg(2, pos);
  final feed = _W()
    ..msg(1, header)
    ..msg(2, _W()..str(1, 'e1')..msg(3, tu1))
    ..msg(2, _W()..str(1, 'e2')..msg(3, tu2))
    ..msg(2, _W()..str(1, 'e3')..msg(5, alert))
    ..msg(2, _W()..str(1, 'e4')..msg(4, veh));
  return Uint8List.fromList(feed.b);
}
