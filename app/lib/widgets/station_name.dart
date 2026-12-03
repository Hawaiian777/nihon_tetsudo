import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';

/// Three-layer station name: kanji (largest) / hiragana / rōmaji (§11).
/// Missing readings are shown as unavailable, never guessed.
class StationNameView extends StatelessWidget {
  final String stationId;
  final double size;
  final bool showCode;
  final bool speak;
  final CrossAxisAlignment align;
  final Color? color;
  const StationNameView(this.stationId,
      {super.key, this.size = 22, this.showCode = true, this.speak = false,
      this.align = CrossAxisAlignment.start, this.color});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.station(stationId);
    final set = app.settings;
    final n = Neon(set);
    final sc = n.scale;
    final tk = set.ticket;
    final nameColor = color ?? n.of(ColorKey.stationNames);
    if (s == null) {
      return Text(stationId.split(':').last, style: TextStyle(fontSize: size * sc, color: nameColor));
    }
    final name = s.name;
    final kanaMissing = name.kana == null;
    final children = <Widget>[
      if (set.showKanji)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(name.kanji,
                style: TextStyle(fontSize: size * sc * tk.jaSize, fontWeight: FontWeight.bold, color: nameColor, height: 1.15)),
          ),
          if (showCode && s.codes.isNotEmpty) ...[
            const SizedBox(width: 6),
            for (final c in s.codes.take(2))
              Container(
                margin: const EdgeInsets.only(right: 3),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(border: Border.all(color: n.border), borderRadius: BorderRadius.circular(4)),
                child: Text(c, style: TextStyle(fontSize: size * 0.45 * sc, color: n.border)),
              ),
          ],
          if (speak && name.kana != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: app.pick('読み上げ', 'Pronounce'),
              icon: Icon(Icons.volume_up, size: size * 0.8 * sc),
              onPressed: () => app.voice.speakJapanese(name.kana!),
            ),
        ]),
      if (set.showKana)
        Text(kanaMissing ? '（${app.t('readingUnavailable')}）' : name.kana!,
            style: TextStyle(
                fontSize: size * 0.5 * sc * tk.kanaSize,
                color: kanaMissing ? n.dim : nameColor.withAlpha(220),
                fontStyle: kanaMissing ? FontStyle.italic : null)),
      if (set.showRomaji && name.romaji != null)
        Text(
          name.romajiQuality == ReadingQuality.derived ? '${name.romaji}  ·  ${app.t('derived')}' : name.romaji!,
          style: TextStyle(fontSize: size * 0.4 * sc * tk.romajiSize, color: n.dim, letterSpacing: 0.4),
        ),
      if (set.showEnglish && name.english != null && name.english != name.romaji)
        Text(name.english!, style: TextStyle(fontSize: size * 0.4 * sc, color: n.dim)),
    ];
    return Column(crossAxisAlignment: align, mainAxisSize: MainAxisSize.min, children: children);
  }
}
