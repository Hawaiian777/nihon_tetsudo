/// Official operator pages (§21-I). Linked only — never scraped.
/// Top-level domains only where deep links could not be confirmed.
class OfficialLinks {
  final String nameJa, nameEn;
  final String home;
  final String? status, timetable, reservation, ic;
  const OfficialLinks(this.nameJa, this.nameEn, this.home,
      {this.status, this.timetable, this.reservation, this.ic});
}

const Map<String, OfficialLinks> officialLinks = {
  'jr-hokkaido': OfficialLinks('JR北海道', 'JR Hokkaidō', 'https://www.jrhokkaido.co.jp/',
      status: 'https://www.jrhokkaido.co.jp/', timetable: 'https://www.jrhokkaido.co.jp/network/',
      reservation: 'https://www.eki-net.com/', ic: 'https://www.jrhokkaido.co.jp/global/'),
  'jr-east': OfficialLinks('JR東日本', 'JR East', 'https://www.jreast.co.jp/',
      status: 'https://traininfo.jreast.co.jp/train_info/', reservation: 'https://www.eki-net.com/'),
  'jr-central': OfficialLinks('JR東海', 'JR Central', 'https://jr-central.co.jp/',
      reservation: 'https://expy.jp/'),
  'jr-west': OfficialLinks('JR西日本', 'JR West', 'https://www.westjr.co.jp/',
      reservation: 'https://e5489.jr-odekake.net/'),
  'jr-shikoku': OfficialLinks('JR四国', 'JR Shikoku', 'https://www.jr-shikoku.co.jp/'),
  'jr-kyushu': OfficialLinks('JR九州', 'JR Kyūshū', 'https://www.jrkyushu.co.jp/'),
  'tokyo-metro': OfficialLinks('東京メトロ', 'Tokyo Metro', 'https://www.tokyometro.jp/'),
  'toei': OfficialLinks('都営交通', 'Toei', 'https://www.kotsu.metro.tokyo.jp/'),
  'osaka-metro': OfficialLinks('Osaka Metro', 'Osaka Metro', 'https://subway.osakametro.co.jp/'),
  'sapporo-subway': OfficialLinks('札幌市営地下鉄', 'Sapporo Subway', 'https://www.city.sapporo.jp/st/'),
  'jma': OfficialLinks('気象庁', 'Japan Meteorological Agency', 'https://www.jma.go.jp/'),
};

/// Best-effort mapping from an operator's Japanese name to the link table.
OfficialLinks? linksForOperatorName(String nameJa) {
  if (nameJa.contains('北海道旅客鉄道') || nameJa.contains('JR北海道')) return officialLinks['jr-hokkaido'];
  if (nameJa.contains('東日本旅客鉄道') || nameJa.contains('JR東日本')) return officialLinks['jr-east'];
  if (nameJa.contains('東海旅客鉄道') || nameJa.contains('JR東海')) return officialLinks['jr-central'];
  if (nameJa.contains('西日本旅客鉄道') || nameJa.contains('JR西日本')) return officialLinks['jr-west'];
  if (nameJa.contains('四国旅客鉄道') || nameJa.contains('JR四国')) return officialLinks['jr-shikoku'];
  if (nameJa.contains('九州旅客鉄道') || nameJa.contains('JR九州')) return officialLinks['jr-kyushu'];
  if (nameJa.contains('東京地下鉄') || nameJa.contains('東京メトロ')) return officialLinks['tokyo-metro'];
  if (nameJa.contains('東京都')) return officialLinks['toei'];
  if (nameJa.contains('大阪市高速電気軌道')) return officialLinks['osaka-metro'];
  if (nameJa.contains('札幌市')) return officialLinks['sapporo-subway'];
  return null;
}

/// IC area per operator name (reference information; verify locally).
String? icAreaForOperatorName(String nameJa) {
  if (nameJa.contains('北海道旅客鉄道')) return 'Kitaca';
  if (nameJa.contains('札幌市')) return 'SAPICA/Kitaca';
  if (nameJa.contains('東日本旅客鉄道')) return 'Suica';
  if (nameJa.contains('東海旅客鉄道')) return 'TOICA';
  if (nameJa.contains('西日本旅客鉄道')) return 'ICOCA';
  if (nameJa.contains('九州旅客鉄道')) return 'SUGOCA';
  if (nameJa.contains('東京地下鉄') || nameJa.contains('東京都')) return 'Suica';
  return null;
}
