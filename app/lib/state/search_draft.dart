import 'package:flutter/foundation.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

/// The route-search form state shared by Home and Route Search (§6).
class SearchDraft extends ChangeNotifier {
  String? from, to;
  final List<String> via = [];
  JstDate date = JstDate.today();
  int timeSec = _nowSec();
  SearchMode mode = SearchMode.departNow;
  bool directOnly = false;
  final Set<SearchPreset> presets = {};
  int maxTransfers = 5;
  int? minTransferMin;
  int? maxFareYen;
  ServiceFilter? filterOverride;
  JourneySort sort = JourneySort.earliestArrival;

  static int _nowSec() {
    final n = nowJst();
    return n.hour * 3600 + n.minute * 60;
  }

  void swap() {
    final t = from;
    from = to;
    to = t;
    notifyListeners();
  }

  void setNow() {
    date = JstDate.today();
    timeSec = _nowSec();
    mode = SearchMode.departNow;
    notifyListeners();
  }

  void update(void Function(SearchDraft d) f) {
    f(this);
    notifyListeners();
  }

  bool get ready => from != null && to != null && from != to;

  SearchRequest request(ServiceFilter defaultFilter) {
    if (mode == SearchMode.departNow) {
      date = JstDate.today();
      timeSec = _nowSec();
    }
    return SearchRequest(
      origins: [from!],
      destinations: [to!],
      via: [for (final v in via) [v]],
      date: date,
      timeSec: timeSec,
      mode: mode,
      directOnly: directOnly,
      presets: {...presets},
      filter: filterOverride ?? defaultFilter,
      maxTransfers: maxTransfers,
      minTransferSec: minTransferMin == null ? null : minTransferMin! * 60,
      alternatives: 6,
      maxFareYen: maxFareYen,
    );
  }
}
