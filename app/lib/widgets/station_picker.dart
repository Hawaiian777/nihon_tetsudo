import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'station_name.dart';

/// Full-screen station search: kanji / kana / katakana / rōmaji / English /
/// station code / voice (§6). Homonyms show line + prefecture to disambiguate.
Future<String?> pickStation(BuildContext context, {String? title}) =>
    Navigator.of(context).push<String>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _StationPicker(title: title),
    ));

class _StationPicker extends StatefulWidget {
  final String? title;
  const _StationPicker({this.title});
  @override
  State<_StationPicker> createState() => _StationPickerState();
}

class _StationPickerState extends State<_StationPicker> {
  final _c = TextEditingController();
  List<StationHit> _hits = const [];
  bool _listening = false;

  void _run(AppState app, String q) {
    setState(() => _hits = app.stations.search(q, near: app.location.last?.position));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final favs = [for (final id in app.settings.favouriteStations) if (app.station(id) != null) id];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? app.t('search'))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _c,
            autofocus: true,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: app.t('searchStations'),
              suffixIcon: IconButton(
                tooltip: app.pick('音声入力', 'Voice input'),
                icon: Icon(_listening ? Icons.mic : Icons.mic_none),
                onPressed: () async {
                  setState(() => _listening = true);
                  await app.voice.listen(
                    localeId: speechLocales[app.settings.language] ?? 'en_US',
                    onResult: (w, done) {
                      _c.text = w;
                      _run(app, w);
                      if (done) setState(() => _listening = false);
                    },
                  );
                },
              ),
            ),
            onChanged: (q) => _run(app, q),
          ),
        ),
        if (!app.hasStations)
          Expanded(child: EmptyState(Icons.cloud_download_outlined, app.t('noData'), app.t('noDataDetail')))
        else
          Expanded(
            child: ListView(children: [
              if (_c.text.isEmpty) ...[
                if (app.location.last != null)
                  ListTile(
                    leading: const Icon(Icons.my_location),
                    title: Text(app.t('nearestStation')),
                    onTap: () {
                      final n = app.stations.nearest(app.location.last!.position, limit: 1);
                      if (n.isNotEmpty) Navigator.pop(context, n.first.station.id);
                    },
                  ),
                for (final id in favs)
                  ListTile(
                    leading: const Icon(Icons.star),
                    title: StationNameView(id, size: 17, showCode: true),
                    onTap: () => Navigator.pop(context, id),
                  ),
              ],
              for (final h in _hits) _HitTile(h),
            ]),
          ),
      ]),
    );
  }
}

class _HitTile extends StatelessWidget {
  final StationHit hit;
  const _HitTile(this.hit);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = hit.station;
    final homonyms = app.stations.homonyms(s);
    final lineNames = s.lineIds.take(3).map(app.lineName).join('・');
    final pref = s.prefecture != null ? prefectureNamesJa[s.prefecture!] : '';
    return ListTile(
      title: StationNameView(s.id, size: 18),
      subtitle: Text([
        if (lineNames.isNotEmpty) lineNames,
        if (homonyms.isNotEmpty || pref.isNotEmpty) pref,
        if (hit.distanceM != null) '${(hit.distanceM! / 1000).toStringAsFixed(1)} km',
        if (!app.hasTimetableFor(s.id)) app.pick('時刻表なし', 'no timetable'),
      ].join('  ·  ')),
      trailing: IconButton(
        icon: Icon(app.settings.favouriteStations.contains(s.id) ? Icons.star : Icons.star_border),
        onPressed: () => app.toggleFavouriteStation(s.id),
      ),
      onTap: () => Navigator.pop(context, s.id),
    );
  }
}
