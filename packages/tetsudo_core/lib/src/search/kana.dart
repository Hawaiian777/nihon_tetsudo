/// Kana utilities: katakana⇄hiragana, Hepburn rōmaji transliteration of
/// *verified* kana (never of kanji — we do not guess kanji readings, §11),
/// and search-key normalisation.
library;

class Kana {
  Kana._();

  static String toHiragana(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      // Katakana ァ(30A1)–ヶ(30F6) → hiragana ぁ(3041)–ゖ(3096)
      if (r >= 0x30A1 && r <= 0x30F6) {
        b.writeCharCode(r - 0x60);
      } else {
        b.writeCharCode(r);
      }
    }
    return b.toString();
  }

  static String toKatakana(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      if (r >= 0x3041 && r <= 0x3096) {
        b.writeCharCode(r + 0x60);
      } else {
        b.writeCharCode(r);
      }
    }
    return b.toString();
  }

  /// Full-width ASCII (ＡＢＣ１２３) → half-width; ideographic space → space.
  static String toHalfWidth(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      if (r >= 0xFF01 && r <= 0xFF5E) {
        b.writeCharCode(r - 0xFEE0);
      } else if (r == 0x3000) {
        b.write(' ');
      } else {
        b.writeCharCode(r);
      }
    }
    return b.toString();
  }

  static bool isKanaOnly(String s) => s.runes.every((r) =>
      (r >= 0x3041 && r <= 0x309F) || (r >= 0x30A0 && r <= 0x30FF) || r == 0x30FC);

  static const Map<String, String> _digraphs = {
    'きゃ': 'kya', 'きゅ': 'kyu', 'きょ': 'kyo', 'しゃ': 'sha', 'しゅ': 'shu', 'しょ': 'sho',
    'ちゃ': 'cha', 'ちゅ': 'chu', 'ちょ': 'cho', 'にゃ': 'nya', 'にゅ': 'nyu', 'にょ': 'nyo',
    'ひゃ': 'hya', 'ひゅ': 'hyu', 'ひょ': 'hyo', 'みゃ': 'mya', 'みゅ': 'myu', 'みょ': 'myo',
    'りゃ': 'rya', 'りゅ': 'ryu', 'りょ': 'ryo', 'ぎゃ': 'gya', 'ぎゅ': 'gyu', 'ぎょ': 'gyo',
    'じゃ': 'ja', 'じゅ': 'ju', 'じょ': 'jo', 'びゃ': 'bya', 'びゅ': 'byu', 'びょ': 'byo',
    'ぴゃ': 'pya', 'ぴゅ': 'pyu', 'ぴょ': 'pyo', 'ぢゃ': 'ja', 'ぢゅ': 'ju', 'ぢょ': 'jo',
    'てぃ': 'ti', 'でぃ': 'di', 'ふぁ': 'fa', 'ふぃ': 'fi', 'ふぇ': 'fe', 'ふぉ': 'fo',
    'うぃ': 'wi', 'うぇ': 'we', 'うぉ': 'wo', 'しぇ': 'she', 'じぇ': 'je', 'ちぇ': 'che',
    'ゔぁ': 'va', 'ゔぃ': 'vi', 'ゔぇ': 've', 'ゔぉ': 'vo',
  };

  static const Map<String, String> _mono = {
    'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
    'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
    'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
    'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
    'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
    'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
    'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
    'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
    'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
    'わ': 'wa', 'ゐ': 'i', 'ゑ': 'e', 'を': 'o', 'ん': 'n',
    'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
    'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
    'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
    'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
    'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',
    'ぁ': 'a', 'ぃ': 'i', 'ぅ': 'u', 'ぇ': 'e', 'ぉ': 'o', 'ゔ': 'vu',
    'ゃ': 'ya', 'ゅ': 'yu', 'ょ': 'yo', 'ゎ': 'wa',
  };

  /// Modified Hepburn with macrons (おう/おお→ō, うう→ū). Word boundaries are
  /// unknown from kana alone, so callers must mark results as *derived*.
  static String toRomaji(String kana, {bool macrons = true}) {
    final s = toHiragana(kana);
    final out = StringBuffer();
    var i = 0;
    var geminate = false;
    String last = '';
    while (i < s.length) {
      final ch = s[i];
      if (ch == 'っ') {
        geminate = true;
        i++;
        continue;
      }
      if (ch == 'ー') {
        if (last.isNotEmpty) {
          final v = last[last.length - 1];
          if (macrons) {
            _replaceLastVowel(out, v);
          } else {
            out.write(v);
          }
        }
        i++;
        continue;
      }
      String? syl;
      if (i + 1 < s.length) syl = _digraphs[s.substring(i, i + 2)];
      final width = syl != null ? 2 : 1;
      syl ??= _mono[ch];
      if (syl == null) {
        out.write(ch); // punctuation, kanji (should not occur), Latin
        last = ch;
        i++;
        continue;
      }
      if (ch == 'ん' && i + 1 < s.length) {
        final next = _mono[s[i + 1]] ?? '';
        if (next.isNotEmpty && ('aiueo'.contains(next[0]) || next[0] == 'y')) {
          syl = "n'";
        }
      }
      if (geminate) {
        out.write(syl.startsWith('ch') ? 't' : syl[0]);
        geminate = false;
      }
      // Long vowels: おう / おお → ō ; うう → ū
      if (macrons && last.isNotEmpty) {
        final lv = last[last.length - 1];
        if ((lv == 'o' && (syl == 'u' || syl == 'o')) || (lv == 'u' && syl == 'u')) {
          // Only merge when the second kana is a bare vowel kana.
          if (width == 1 && (ch == 'う' || ch == 'お')) {
            _replaceLastVowel(out, lv);
            last = '${last.substring(0, last.length - 1)}${lv == 'o' ? 'ō' : 'ū'}';
            i += width;
            continue;
          }
        }
      }
      out.write(syl);
      last = syl;
      i += width;
    }
    return out.toString();
  }

  static void _replaceLastVowel(StringBuffer out, String v) {
    final cur = out.toString();
    if (cur.isEmpty) return;
    const mac = {'a': 'ā', 'i': 'ī', 'u': 'ū', 'e': 'ē', 'o': 'ō'};
    final m = mac[v];
    if (m == null || !cur.endsWith(v)) return;
    out.clear();
    out.write(cur.substring(0, cur.length - 1));
    out.write(m);
  }

  /// Normalised key for fuzzy matching across scripts.
  static String searchKey(String s) {
    var t = toHalfWidth(s).toLowerCase().trim();
    t = toHiragana(t);
    const strip = {'ā': 'a', 'ī': 'i', 'ū': 'u', 'ē': 'e', 'ō': 'o', 'â': 'a', 'ô': 'o', 'û': 'u'};
    final b = StringBuffer();
    for (final ch in t.split('')) {
      if (' -‐・·\'’.()（）「」_'.contains(ch)) continue;
      b.write(strip[ch] ?? ch);
    }
    var k = b.toString();
    // Collapse long-vowel spellings so "toukyou", "tokyo", "tōkyō" all match.
    k = k.replaceAll('ou', 'o').replaceAll('oo', 'o').replaceAll('uu', 'u');
    return k;
  }

  /// Rōmaji search key from kana, matching [searchKey] of typed rōmaji.
  static String romajiKey(String kana) => searchKey(toRomaji(kana, macrons: false));
}
