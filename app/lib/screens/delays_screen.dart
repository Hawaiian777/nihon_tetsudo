import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/official_links.dart';
import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';

/// Live delays & disruptions (§13). Original Japanese text kept; weather shown
/// separately and never treated as a cancellation (§21-H).
class DelaysScreen extends StatefulWidget {
  final bool embedded;
  const DelaysScreen({super.key, this.embedded = false});
  @override
  State<DelaysScreen> createState() => _DelaysScreenState();
}

class _DelaysScreenState extends State<DelaysScreen> {
  bool _onlyProblems = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.embedded) AppScope.read(context).liveWanted = true;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final now = DateTime.now().toUtc();
    final list = app.lineStatuses
        .where((s) => !_onlyProblems || (s.condition != LineCondition.normal && s.condition != LineCondition.unknown))
        .toList()
      ..sort((a, b) => (a.condition == LineCondition.normal ? 1 : 0)
          .compareTo(b.condition == LineCondition.normal ? 1 : 0));

    final body = RefreshIndicator(
      onRefresh: app.refreshLive,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        Row(children: [
          Expanded(
            child: Text(app.lastLiveFetch == null
                ? app.pick('未取得 — 下に引いて更新', 'Not fetched — pull to refresh')
                : '${app.pick('最終更新', 'Last update')} ${app.lastLiveFetch!.hour.toString().padLeft(2, '0')}:${app.lastLiveFetch!.minute.toString().padLeft(2, '0')}'),
          ),
          FilterChip(
            label: Text(app.pick('問題のみ', 'Problems only')),
            selected: _onlyProblems,
            onSelected: (v) => setState(() => _onlyProblems = v),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: app.refreshLive),
        ]),
        if (!app.settings.liveData)
          NeonCard(child: Text(app.pick('ライブ情報は設定でオフになっています', 'Live data is turned off in Settings'))),
        for (final e in app.registry.lastErrors)
          Text('⚠ ${e.providerId}: ${e.message}', style: TextStyle(color: n.status(DataStatus.delayed), fontSize: 12)),
        if (app.settings.liveData && app.lastLiveFetch != null && list.isEmpty)
          Text(app.pick('対応事業者の情報はありません', 'No reports from supported operators')),
        for (final s in list)
          NeonCard(
            color: n.status(s.effectiveStatus(now)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                StatusBadge(s.effectiveStatus(now)),
                const SizedBox(width: 8),
                Expanded(child: Text(app.lineName(s.lineId), style: const TextStyle(fontWeight: FontWeight.bold))),
              ]),
              const SizedBox(height: 6),
              Text(s.textJa),
              if (s.textEn != null && !app.settings.ja) ...[
                const SizedBox(height: 4),
                Text(s.textEn!, style: Theme.of(context).textTheme.bodySmall),
              ],
              if (s.cause != null)
                Text('${app.pick('原因', 'Cause')}: ${app.settings.ja ? s.cause!.ja : s.cause!.en}',
                    style: Theme.of(context).textTheme.bodySmall),
              SourceLine(s.source),
            ]),
          ),
        SectionTitle('対応範囲', 'Coverage'),
        Text(app.pick(
            'ライブ運行情報は、無料で公開ライセンスのある事業者（都営・東京メトロ等）のみ取得します。その他の事業者は公式サイトをご確認ください。'
                'ODPTのAPIキーを設定するとTokyo Metro等が有効になります。',
            'Live status is fetched only from operators with free open licences (Toei, Tokyo Metro, …). '
                'Other operators: use the official sites. Add an ODPT key in Settings to enable Basic-Licence operators.'),
            style: Theme.of(context).textTheme.bodySmall),
        for (final k in ['jr-hokkaido', 'jr-east', 'sapporo-subway'])
          ListTile(
            dense: true,
            leading: const Icon(Icons.open_in_new),
            title: Text('${officialLinks[k]!.nameJa} ${app.pick('運行情報', 'service status')}'),
            onTap: () => openUrl(officialLinks[k]!.status ?? officialLinks[k]!.home),
          ),
        SectionTitle('気象情報（運行情報とは別）', 'Weather (separate from railway status)'),
        Text(app.pick('悪天候でも運休とは限りません。必ず鉄道会社の発表をご確認ください。',
            'Severe weather does not automatically mean trains are cancelled.'),
            style: Theme.of(context).textTheme.bodySmall),
        for (final w in app.weatherNotices.take(10))
          NeonCard(
            color: n.status(DataStatus.estimated),
            onTap: w.link == null ? null : () => openUrl(w.link!),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w.title, style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(w.summary, maxLines: 5, overflow: TextOverflow.ellipsis),
              Text('出典：気象庁ホームページ', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
      ]),
    );
    if (widget.embedded) return body;
    return Scaffold(appBar: AppBar(title: Text(app.t('delays'))), body: body);
  }
}
