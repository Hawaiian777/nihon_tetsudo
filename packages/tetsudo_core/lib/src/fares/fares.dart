/// Fare calculation (§15). Only published fares are used; sums across legs
/// are ESTIMATED; anything missing is "Fare unavailable" — never invented.
library;

import '../model/category.dart';
import '../model/status.dart';
import '../model/timetable.dart';
import '../routing/journey.dart';

enum FareComponent {
  base('運賃', 'Basic fare'),
  limitedExpress('特急料金', 'Limited Express surcharge'),
  shinkansen('新幹線特急料金', 'Shinkansen surcharge'),
  reserved('指定席料金', 'Reserved seat'),
  nonReserved('自由席', 'Non-reserved seat'),
  green('グリーン料金', 'Green Car'),
  granClass('グランクラス料金', 'Gran Class'),
  sleeper('寝台料金', 'Sleeper accommodation'),
  transfer('乗継関連', 'Transfer-related');

  final String ja, en;
  const FareComponent(this.ja, this.en);
}

enum SeatClass {
  nonReserved('自由席', 'Non-reserved'),
  reserved('指定席', 'Reserved'),
  green('グリーン車', 'Green Car'),
  granClass('グランクラス', 'Gran Class');

  final String ja, en;
  const SeatClass(this.ja, this.en);
}

class FareLine {
  final FareComponent component;
  final Sourced<int> yen;
  final String? legLabel;
  const FareLine(this.component, this.yen, [this.legLabel]);
}

class FareBreakdown {
  final List<FareLine> lines;
  final Sourced<int> total;
  const FareBreakdown(this.lines, this.total);

  static String format(Sourced<int> v, {bool japanese = false}) {
    if (!v.hasValue) return japanese ? '運賃情報なし' : 'Fare unavailable';
    final s = v.value!.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    final prefix = v.status == DataStatus.estimated ? (japanese ? '約' : '≈ ') : '';
    return '$prefix¥$s';
  }
}

/// Optional user/provider-supplied surcharge tables (e.g. a future licensed
/// JR fare provider). Empty by default — the app ships with none.
abstract class SurchargeSource {
  Sourced<int> surcharge(RideLeg leg, FareComponent c, SeatClass seat);
}

class FareCalculator {
  final FareTable table;
  final Provenance? source;
  final SurchargeSource? surcharges;
  const FareCalculator(this.table, {this.source, this.surcharges});

  FareBreakdown calculate(Journey j, {SeatClass seat = SeatClass.nonReserved}) {
    final lines = <FareLine>[];
    var sum = 0;
    var complete = true;
    var estimated = j.rides.length > 1;

    // Base fare: group consecutive rides of the same operator (fares are
    // generally computed per operator over the whole distance ridden).
    final groups = <List<RideLeg>>[];
    for (final r in j.rides) {
      if (groups.isNotEmpty && groups.last.last.trip.operatorId == r.trip.operatorId) {
        groups.last.add(r);
      } else {
        groups.add([r]);
      }
    }
    for (final g in groups) {
      final from = g.first.fromStation, to = g.last.toStation;
      final p = table.lookup(from, to, lineId: g.length == 1 ? g.first.trip.lineId : null);
      if (p == null) {
        complete = false;
        lines.add(FareLine(FareComponent.base, const Sourced.unavailable(), g.first.trip.operatorId));
      } else {
        sum += p;
        lines.add(FareLine(FareComponent.base,
            Sourced(p, g.length == 1 ? DataStatus.scheduled : DataStatus.estimated, source),
            g.first.trip.operatorId));
      }
    }

    for (final r in j.rides) {
      final needs = <FareComponent>[
        if (r.trip.tags.contains(TrainCategory.shinkansen)) FareComponent.shinkansen
        else if (r.trip.tags.contains(TrainCategory.limitedExpress)) FareComponent.limitedExpress,
        if (r.trip.tags.contains(TrainCategory.sleeper)) FareComponent.sleeper,
        if (seat == SeatClass.green) FareComponent.green,
        if (seat == SeatClass.granClass) FareComponent.granClass,
      ];
      for (final c in needs) {
        final v = surcharges?.surcharge(r, c, seat) ?? const Sourced<int>.unavailable();
        if (!v.hasValue) complete = false;
        if (v.hasValue) {
          sum += v.value!;
          if (v.status == DataStatus.estimated) estimated = true;
        }
        lines.add(FareLine(c, v, r.trip.shortName));
      }
    }

    final total = complete
        ? Sourced(sum, estimated ? DataStatus.estimated : DataStatus.scheduled, source)
        : const Sourced<int>.unavailable();
    return FareBreakdown(lines, total);
  }
}

/// IC card systems (§15). Mutual use of the ten major cards began in March
/// 2013; travel *across* two IC areas in a single trip is generally not
/// possible — passengers must exit and re-enter or buy a ticket.
enum IcCard {
  kitaca('Kitaca', 'JR北海道', true),
  suica('Suica', 'JR東日本', true),
  pasmo('PASMO', '首都圏私鉄・地下鉄', true),
  toica('TOICA', 'JR東海', true),
  manaca('manaca', '名古屋地区', true),
  icoca('ICOCA', 'JR西日本', true),
  pitapa('PiTaPa', '関西私鉄（ポストペイ）', true),
  sugoca('SUGOCA', 'JR九州', true),
  nimoca('nimoca', '西鉄ほか', true),
  hayakaken('はやかけん', '福岡市地下鉄', true),
  sapica('SAPICA', '札幌市交通局', false);

  final String label, issuerJa;
  final bool nationalMutualUse;
  const IcCard(this.label, this.issuerJa, this.nationalMutualUse);
}

class IcCompatibility {
  final bool usable;
  final bool crossesAreas;
  final List<String> notesEn;
  final List<String> notesJa;
  const IcCompatibility(this.usable, this.crossesAreas, this.notesEn, this.notesJa);

  /// [areaOfStation] returns the IC area label at each station (from operator
  /// data) or null when unknown.
  static IcCompatibility check(Journey j, String? Function(String stationId) areaOfStation) {
    final areas = <String>{};
    var unknown = false;
    for (final r in j.rides) {
      for (final s in [r.fromStation, r.toStation]) {
        final a = areaOfStation(s);
        if (a == null) {
          unknown = true;
        } else {
          areas.add(a);
        }
      }
    }
    final usesSurcharge = j.usesSurchargeService;
    final en = <String>[], ja = <String>[];
    if (unknown) {
      en.add('IC card area unknown for some stations — check at the station.');
      ja.add('一部の駅のICカード対応状況が不明です。駅でご確認ください。');
    }
    if (areas.length > 1) {
      en.add('This journey crosses IC areas (${areas.join(' → ')}). A single IC tap-in/tap-out cannot cover it.');
      ja.add('ICカードエリアをまたぐため（${areas.join('→')}）、ICカード1枚の入出場では利用できません。');
    }
    if (usesSurcharge) {
      en.add('Limited Express / Shinkansen surcharges need a separate ticket or reservation.');
      ja.add('特急・新幹線は別途特急券・指定席券が必要です。');
    }
    return IcCompatibility(!unknown && areas.length <= 1, areas.length > 1, en, ja);
  }
}
