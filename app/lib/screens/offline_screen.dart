import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/odpt_import.dart';
import '../services/pack_store.dart';
import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';

/// Offline downloads, storage management and GTFS import (§20).
class OfflineScreen extends StatefulWidget {
  const OfflineScreen({super.key});
  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  List<PackInfo>? _remote;
  String? _error;
  final Map<String, double> _progress = {};
  bool _importing = false;
  String? _odptStep;

  Future<void> _odpt(AppState app, OdptOperatorInfo op) async {
    if (!await _networkOk(app)) return;
    setState(() => _odptStep = op.nameJa);
    try {
      final client = OdptClient(httpGet, consumerKey: await Credentials.odptKey());
      final pack = await buildOdptPack(client, op, onStep: (s) {
        if (mounted) setState(() => _odptStep = '${op.nameJa} · $s');
      });
      await app.packs.installLocal(pack);
      await app.reloadData();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${op.nameJa}: $e')));
    }
    if (mounted) setState(() => _odptStep = null);
  }

  Future<void> _loadRemote(AppState app) async {
    setState(() => _error = null);
    try {
      _remote = await app.packs.remoteIndex();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() {});
  }

  Future<bool> _networkOk(AppState app) async {
    if (!app.settings.wifiOnlyDownloads) return true;
    try {
      final r = await Connectivity().checkConnectivity();
      if (r.contains(ConnectivityResult.wifi) || r.contains(ConnectivityResult.ethernet)) return true;
    } catch (_) {
      return true; // unknown platform support — don't block
    }
    if (!mounted) return false;
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        content: Text(app.pick('Wi-Fiに接続されていません。モバイル通信でダウンロードしますか？',
            'Not on Wi-Fi. Download over mobile data?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.pick('やめる', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(app.t('download'))),
        ],
      ),
    );
    return go ?? false;
  }

  Future<void> _download(AppState app, List<PackInfo> packs) async {
    if (!await _networkOk(app)) return;
    for (final p in packs) {
      setState(() => _progress[p.id] = 0);
      try {
        await app.packs.download(p, progress: (v) => setState(() => _progress[p.id] = v));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${p.id}: $e')));
      }
      setState(() => _progress.remove(p.id));
    }
    await app.reloadData();
  }

  Future<void> _importGtfs(AppState app) async {
    final picked = await pickGtfsZip();
    if (picked == null || !mounted) return;
    final meta = await showDialog<(String, String, bool)>(context: context, builder: (_) => _GtfsMetaDialog(name: picked.$1));
    if (meta == null) return;
    setState(() => _importing = true);
    try {
      final idx = app.stations;
      String? resolve(String name, LatLng? loc) {
        final key = normalizeStationName(name);
        for (final h in idx.search(key, limit: 8)) {
          if (normalizeStationName(h.station.name.kanji) != key) continue;
          if (loc == null || h.station.location == null || h.station.location!.distanceTo(loc) < 600) return h.station.id;
        }
        return null;
      }

      final feedId = 'user-${DateTime.now().millisecondsSinceEpoch}';
      final res = const GtfsImporter().import(picked.$2,
          feedId: feedId, attribution: meta.$1, licence: meta.$2, redistributable: false,
          resolver: resolve, fetchedAt: DateTime.now().toUtc());
      final (_, to) = res.timetable.calendar.coverage;
      await app.packs.installLocal(DataPack(
        meta: PackMeta(
          id: 'user:$feedId',
          titleJa: '取込: ${picked.$1}',
          titleEn: 'Imported: ${picked.$1}',
          version: JstDate.today().iso,
          builtAt: DateTime.now().toUtc(),
          validUntil: to,
          sources: [res.timetable.source],
          redistributable: false,
        ),
        operators: res.operators,
        lines: res.lines,
        stations: res.stations,
        timetable: res.timetable,
      ));
      await app.reloadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(app.pick('${res.timetable.trips.length}本の列車を取り込みました', 'Imported ${res.timetable.trips.length} trains'))));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
    if (mounted) setState(() => _importing = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final installed = app.packs.installed;
    final totalBytes = installed.fold<int>(0, (a, p) => a + p.bytes);
    String size(int b) => b > 1 << 20 ? '${(b / (1 << 20)).toStringAsFixed(1)} MB' : '${(b / 1024).ceil()} KB';

    return Scaffold(
      appBar: AppBar(title: Text(app.t('offline'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SectionTitle('導入済みデータ', 'Installed data', trailing: Text(size(totalBytes))),
        if (installed.isEmpty) Text(app.t('noData')),
        for (final p in installed)
          NeonCard(
            color: p.isExpired ? n.status(DataStatus.outdated) : null,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(app.settings.ja ? p.titleJa : p.titleEn, style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('v${p.version} · ${size(p.bytes)}'
                      '${p.validUntil != null ? ' · ${app.pick('有効期限', 'valid until')} ${p.validUntil}' : ''}'
                      '${p.installedAt != null ? ' · ${app.pick('更新', 'updated')} ${p.installedAt!.toLocal().toString().substring(0, 16)}' : ''}'),
                  const SizedBox(height: 4),
                  StatusBadge(p.isExpired ? DataStatus.outdated : DataStatus.offline, compact: true,
                      detail: p.source == 'import' ? app.pick('個人取込・再配布不可', 'personal import · not redistributable') : p.source),
                ]),
              ),
              if (p.source != 'bundled')
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await app.packs.remove(p);
                    await app.reloadData();
                  },
                ),
            ]),
          ),
        SectionTitle('ダウンロード', 'Download'),
        SwitchListTile(
          title: Text(app.pick('Wi-Fi接続時のみ', 'Wi-Fi only')),
          value: app.settings.wifiOnlyDownloads,
          onChanged: (v) => app.updateSettings(app.settings.copyWith(wifiOnlyDownloads: v)),
        ),
        SwitchListTile(
          title: Text(app.pick('期限切れデータを自動削除・自動更新', 'Remove expired data automatically')),
          value: app.settings.autoUpdateData,
          onChanged: (v) => app.updateSettings(app.settings.copyWith(autoUpdateData: v)),
        ),
        if (!app.packs.hasRemote)
          Text(app.pick('このビルドにはデータ配信URLが設定されていません（DATA_BASE_URL）。ファイルから取り込むか、README の手順でデータを生成してください。',
              'No data URL configured in this build (DATA_BASE_URL). Import from file or build the data as described in the README.'),
              style: Theme.of(context).textTheme.bodySmall)
        else ...[
          OutlinedButton.icon(
            icon: const Icon(Icons.cloud_sync),
            label: Text(app.pick('配信データ一覧を確認', 'Check available packs')),
            onPressed: () => _loadRemote(app),
          ),
          if (_error != null) Text('⚠ $_error'),
          if (_remote != null) ...[
            FilledButton.icon(
              icon: const Icon(Icons.public),
              label: Text(app.pick('全国のデータをすべてダウンロード', 'Download all nationwide data')),
              onPressed: () => _download(app, _remote!.where((p) => p.id != 'nationwide-stations').toList()),
            ),
            for (final p in _remote!)
              ListTile(
                title: Text(app.settings.ja ? p.titleJa : p.titleEn),
                subtitle: _progress.containsKey(p.id)
                    ? LinearProgressIndicator(value: _progress[p.id])
                    : Text('v${p.version} · ${size(p.bytes)}${p.validUntil != null ? ' · → ${p.validUntil}' : ''}'),
                trailing: installed.any((i) => i.id == p.id && i.version == p.version)
                    ? const Icon(Icons.check)
                    : IconButton(icon: const Icon(Icons.download), onPressed: () => _download(app, [p])),
              ),
          ],
        ],
        SectionTitle('ODPTの時刻表', 'ODPT timetables'),
        Text(app.pick('公開ライセンス（CC BY・基本ライセンス）の事業者のみ。基本ライセンスのデータはこの端末専用で14日後に更新が必要です。',
            'Only operators under CC BY or the ODPT Basic Licence. Basic-Licence data stays on this device and expires after 14 days.'),
            style: Theme.of(context).textTheme.bodySmall),
        if (_odptStep != null) ...[const SizedBox(height: 6), const LinearProgressIndicator(), Text(_odptStep!)],
        for (final op in odptAllowedOperators)
          ListTile(
            dense: true,
            title: Text(app.settings.ja ? op.nameJa : op.nameEn),
            subtitle: Text('${op.licence}${op.needsKey ? app.pick(' · APIキー必要', ' · API key required') : ''}'),
            trailing: IconButton(
              icon: const Icon(Icons.download),
              onPressed: _odptStep != null ? null : () => _odpt(app, op),
            ),
          ),
        SectionTitle('GTFSの取り込み', 'Import GTFS'),
        Text(app.pick('ライセンス上利用が認められたGTFS/GTFS-JPのZIPを端末に取り込みます。取り込んだデータは端末内のみで使用され、再配布されません。',
            'Import a GTFS/GTFS-JP zip you are licensed to use. It stays on this device and is never redistributed.'),
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        FilledButton.icon(
          icon: _importing ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload_file),
          label: Text(app.t('importGtfs')),
          onPressed: _importing ? null : () => _importGtfs(app),
        ),
        if (!app.packs.files.persistent)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(app.pick('Web版では取り込みデータはこのタブを閉じるまで保持されます。', 'On the web, imported data lasts until this tab is closed.'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
        if (app.mergeConflicts.isNotEmpty) ...[
          SectionTitle('データの不一致', 'Data conflicts'),
          for (final c in app.mergeConflicts.take(20)) Text('• $c', style: Theme.of(context).textTheme.bodySmall),
        ],
      ]),
    );
  }
}

class _GtfsMetaDialog extends StatefulWidget {
  final String name;
  const _GtfsMetaDialog({required this.name});
  @override
  State<_GtfsMetaDialog> createState() => _GtfsMetaDialogState();
}

class _GtfsMetaDialogState extends State<_GtfsMetaDialog> {
  late final _attr = TextEditingController(text: widget.name.replaceAll('.zip', ''));
  final _lic = TextEditingController(text: 'CC BY 4.0');
  bool _ok = false;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return AlertDialog(
      title: Text(app.t('importGtfs')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _attr, decoration: InputDecoration(labelText: app.pick('出典表示', 'Attribution'))),
        const SizedBox(height: 8),
        TextField(controller: _lic, decoration: InputDecoration(labelText: app.pick('ライセンス', 'Licence'))),
        CheckboxListTile(
          value: _ok,
          onChanged: (v) => setState(() => _ok = v!),
          title: Text(app.pick('このデータを利用する権利があることを確認しました', 'I confirm I am permitted to use this data')),
        ),
      ]),
      actions: [
        TextButton(
          onPressed: _ok ? () => Navigator.pop(context, (_attr.text, _lic.text, true)) : null,
          child: Text(app.t('importGtfs')),
        ),
      ],
    );
  }
}
