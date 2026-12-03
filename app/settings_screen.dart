import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../l10n/strings.dart';
import '../main.dart' show menuIcon;
import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import '../widgets/station_name.dart';
import '../widgets/station_picker.dart';

const appVersion = '1.0.0';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    void up(Settings v) => app.updateSettings(v);
    Widget slider(String ja, String en, double v, double min, double max, ValueChanged<double> f) => Row(children: [
          SizedBox(width: 130, child: Text(app.pick(ja, en))),
          Expanded(child: Slider(value: v.clamp(min, max), min: min, max: max, onChanged: f)),
        ]);
    Widget nav(IconData i, String ja, String en, Widget page) => ListTile(
          leading: Icon(i),
          title: Text(app.pick(ja, en)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        );

    return Scaffold(
      appBar: AppBar(title: Text(app.t('settings'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SectionTitle('言語 · Language', 'Language · 言語'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in supportedLanguages.entries)
            ChoiceChip(label: Text(e.value), selected: s.language == e.key, onSelected: (_) => up(s.copyWith(language: e.key))),
        ]),
        if (s.language != 'en' && s.language != 'ja')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Some screens are shown in English for this language for now.',
                style: Theme.of(context).textTheme.bodySmall),
          ),
        SectionTitle('表示', 'Appearance'),
        Wrap(spacing: 6, children: [
          for (final u in UiSize.values)
            ChoiceChip(label: Text(s.ja ? u.ja : u.en), selected: s.size == u, onSelected: (_) => up(s.copyWith(size: u))),
        ]),
        nav(Icons.palette_outlined, 'ネオンカラー', 'Neon colours', const ColorSettingsScreen()),
        slider('光の強さ', 'Glow', s.glow, 0, 1, (v) => up(s.copyWith(glow: v))),
        slider('枠線の太さ', 'Border width', s.borderWidth, 0.5, 4, (v) => up(s.copyWith(borderWidth: v))),
        slider('明るさ', 'Brightness', s.brightness, 0.4, 1, (v) => up(s.copyWith(brightness: v))),
        slider('アニメーション', 'Animation', s.animation, 0, 1, (v) => up(s.copyWith(animation: v))),
        SwitchListTile(title: Text(app.pick('レインボー', 'Rainbow theme')), value: s.rainbow, onChanged: (v) => up(s.copyWith(rainbow: v))),
        SwitchListTile(
            title: Text(app.pick('公式の路線色を使う', 'Use official line colours')),
            value: s.officialLineColors,
            onChanged: (v) => up(s.copyWith(officialLineColors: v))),
        ListTile(
          title: Text(app.pick('ステータスバー', 'Status bar')),
          trailing: DropdownButton<StatusBarMode>(
            value: s.statusBar,
            items: [for (final m in StatusBarMode.values) DropdownMenuItem(value: m, child: Text(m.name))],
            onChanged: (m) => up(s.copyWith(statusBar: m)),
          ),
        ),
        SwitchListTile(
            title: Text(app.pick('サイドメニュー（大画面）', 'Side navigation (large screens)')),
            value: s.sideNav,
            onChanged: (v) => up(s.copyWith(sideNav: v))),
        nav(Icons.menu, 'メニューの並べ替え・非表示', 'Rearrange / hide menu', const MenuSettingsScreen()),
        SectionTitle('駅名表示', 'Station names'),
        SwitchListTile(title: const Text('漢字 Kanji'), value: s.showKanji, onChanged: (v) => up(s.copyWith(showKanji: v))),
        SwitchListTile(title: const Text('ひらがな Hiragana'), value: s.showKana, onChanged: (v) => up(s.copyWith(showKana: v))),
        SwitchListTile(title: const Text('ローマ字 Rōmaji'), value: s.showRomaji, onChanged: (v) => up(s.copyWith(showRomaji: v))),
        SwitchListTile(title: const Text('英語 English'), value: s.showEnglish, onChanged: (v) => up(s.copyWith(showEnglish: v))),
        SectionTitle('経路検索', 'Routing'),
        _IntRow(app.pick('最低乗換時間（分）', 'Minimum transfer (min)'), s.minTransferMin, 0, 30, (v) => up(s.copyWith(minTransferMin: v))),
        _IntRow(app.pick('大きな駅の追加時間（分）', 'Extra at large stations (min)'), s.bigStationExtraMin, 0, 20,
            (v) => up(s.copyWith(bigStationExtraMin: v))),
        _IntRow(app.pick('徒歩の上限（分）', 'Max walking (min)'), s.maxWalkMin, 0, 40, (v) => up(s.copyWith(maxWalkMin: v))),
        ListTile(
          leading: const Icon(Icons.home_outlined),
          title: Text(app.pick('自宅の駅', 'Home station')),
          subtitle: s.homeStationId == null ? const Text('—') : StationNameView(s.homeStationId!, size: 15),
          onTap: () async {
            final id = await pickStation(context);
            if (id != null) up(app.settings.copyWith(homeStationId: id));
          },
        ),
        SectionTitle('通知', 'Notifications'),
        if (!app.notifier.supported)
          Text(app.pick('この端末では通知はアプリ内表示のみです', 'On this platform alerts are shown in-app only'),
              style: Theme.of(context).textTheme.bodySmall),
        for (final k in NotificationKind.values)
          SwitchListTile(
            dense: true,
            title: Text(k.name),
            value: s.notifications.enabled.contains(k.name),
            onChanged: (v) => up(s.copyWith(
                notifications: NotificationPrefs(
              enabled: v ? {...s.notifications.enabled, k.name} : ({...s.notifications.enabled}..remove(k.name)),
              reminderMinutes: s.notifications.reminderMinutes,
              sound: s.notifications.sound,
              vibration: s.notifications.vibration,
            ))),
          ),
        Wrap(spacing: 6, children: [
          Text(app.pick('出発前リマインダー', 'Reminders before departure')),
          for (final m in [5, 10, 15, 30, 60])
            FilterChip(
              label: Text('$m${app.pick('分', 'm')}'),
              selected: s.notifications.reminderMinutes.contains(m),
              onSelected: (v) => up(s.copyWith(
                  notifications: NotificationPrefs(
                enabled: s.notifications.enabled,
                reminderMinutes: v
                    ? [...s.notifications.reminderMinutes, m]
                    : ([...s.notifications.reminderMinutes]..remove(m)),
                sound: s.notifications.sound,
                vibration: s.notifications.vibration,
              ))),
            ),
        ]),
        SwitchListTile(
          title: Text(app.pick('音', 'Sound')),
          value: s.notifications.sound,
          onChanged: (v) => up(s.copyWith(
              notifications: NotificationPrefs(
                  enabled: s.notifications.enabled, reminderMinutes: s.notifications.reminderMinutes, sound: v, vibration: s.notifications.vibration))),
        ),
        SwitchListTile(
          title: Text(app.pick('バイブレーション', 'Vibration')),
          value: s.notifications.vibration,
          onChanged: (v) => up(s.copyWith(
              notifications: NotificationPrefs(
                  enabled: s.notifications.enabled, reminderMinutes: s.notifications.reminderMinutes, sound: s.notifications.sound, vibration: v))),
        ),
        SectionTitle('きっぷ', 'Tickets'),
        nav(Icons.confirmation_number_outlined, 'きっぷの表示設定', 'Ticket customisation', const TicketSettingsScreen()),
        SectionTitle('データとプライバシー', 'Data & privacy'),
        SwitchListTile(
            title: Text(app.pick('ライブ運行情報を取得', 'Fetch live railway information')),
            value: s.liveData,
            onChanged: (v) => up(s.copyWith(liveData: v))),
        SwitchListTile(
            title: Text(app.pick('履歴を保存', 'Keep journey history')),
            value: s.keepHistory,
            onChanged: (v) => up(s.copyWith(keepHistory: v))),
        ListTile(
          leading: const Icon(Icons.key_outlined),
          title: Text(app.pick('ODPT APIキー（任意・無料）', 'ODPT API key (optional, free)')),
          subtitle: Text(app.pick('端末のセキュアストレージに保存されます', 'Stored in the device secure storage')),
          onTap: () => _editKey(context, app),
        ),
        ListTile(
          leading: const Icon(Icons.layers_outlined),
          title: Text(app.pick('背景地図タイルURL（任意）', 'Basemap tile URL (optional)')),
          subtitle: Text(s.basemapUrl.isEmpty ? app.pick('オフ（路線のみ表示）', 'Off (railways only)') : s.basemapUrl),
          onTap: () => _editBasemap(context, app),
        ),
        nav(Icons.grid_on, 'データ対応状況', 'Provider coverage matrix', const CoverageScreen()),
        nav(Icons.privacy_tip_outlined, 'プライバシーとライセンス', 'Privacy & licences', const PrivacyScreen()),
        SectionTitle('バックアップ', 'Backup'),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.upload),
            label: Text(app.pick('書き出し', 'Export')),
            onPressed: () async {
              await app.autoBackup();
              final data = utf8.encode(const JsonEncoder.withIndent(' ').convert(app.exportBackup()));
              await Share.shareXFiles([XFile.fromData(data, mimeType: 'application/json', name: 'nihon_tetsudo_backup.json')]);
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.download),
            label: Text(app.t('restore')),
            onPressed: () async {
              final b = await pickFileBytes(['json']);
              if (b == null) return;
              try {
                await app.importBackup((jsonDecode(utf8.decode(b)) as Map).cast<String, Object?>());
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(app.pick('復元しました', 'Restored'))));
                }
              } catch (e) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
              }
            },
          ),
        ]),
        SectionTitle('このアプリについて', 'About'),
        ListTile(
          title: const Text('日本鉄道 にほんてつどう Nihon Tetsudō'),
          subtitle: Text('Version $appVersion'),
          onTap: () => showLicensePage(context: context, applicationName: '日本鉄道', applicationVersion: appVersion),
        ),
      ]),
    );
  }

  Future<void> _editKey(BuildContext context, AppState app) async {
    final c = TextEditingController(text: await Credentials.odptKey() ?? '');
    if (!context.mounted) return;
    final v = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ODPT consumerKey'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c, obscureText: true),
          TextButton(onPressed: () => openUrl('https://developer.odpt.org/'), child: const Text('developer.odpt.org')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context, c.text), child: Text(app.t('save')))],
      ),
    );
    if (v == null) return;
    await Credentials.setOdptKey(v);
    await app.configureLive();
  }

  Future<void> _editBasemap(BuildContext context, AppState app) async {
    final c = TextEditingController(text: app.settings.basemapUrl);
    final v = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(app.pick('ラスタタイルURL', 'Raster tile URL')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c, decoration: const InputDecoration(hintText: 'https://…/{z}/{x}/{y}.png')),
          const SizedBox(height: 8),
          Text(app.pick('利用規約で許可されたタイルのみ設定してください。tile.openstreetmap.org の大量利用は禁止されています。',
              'Only use tiles whose terms allow app use. Heavy use of tile.openstreetmap.org is prohibited.'),
              style: Theme.of(context).textTheme.bodySmall),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: Text(app.t('save')))],
      ),
    );
    if (v == null) return;
    if (v.contains('tile.openstreetmap.org')) return; // policy (§21-E)
    await app.updateSettings(app.settings.copyWith(basemapUrl: v));
  }
}

class _IntRow extends StatelessWidget {
  final String label;
  final int value, min, max;
  final ValueChanged<int> onChanged;
  const _IntRow(this.label, this.value, this.min, this.max, this.onChanged);
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(label)),
        IconButton(icon: const Icon(Icons.remove), onPressed: value > min ? () => onChanged(value - 1) : null),
        Text('$value'),
        IconButton(icon: const Icon(Icons.add), onPressed: value < max ? () => onChanged(value + 1) : null),
      ]);
}

/// Independent colour per element + status colours, HEX/RGB custom (§3, §23).
class ColorSettingsScreen extends StatelessWidget {
  const ColorSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    Future<void> pickFor(int current, void Function(int) set) async {
      final v = await showDialog<int>(context: context, builder: (_) => _ColorDialog(current));
      if (v != null) set(v);
    }

    return Scaffold(
      appBar: AppBar(title: Text(app.pick('ネオンカラー', 'Neon colours'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in neonPresets.entries)
            ActionChip(
              avatar: CircleAvatar(backgroundColor: Color(e.value)),
              label: Text(e.key),
              onPressed: () => app.updateSettings(s.copyWith(colors: {
                ...s.colors,
                for (final k in const [ColorKey.borders, ColorKey.menuIcons, ColorKey.railwayLines,
                    ColorKey.departureTimes, ColorKey.clocks, ColorKey.statusBar, ColorKey.buttons])
                  k: e.value,
              })),
            ),
          TextButton(onPressed: () => app.updateSettings(s.copyWith(colors: {}, statusColors: {})), child: Text(app.pick('初期化', 'Reset'))),
        ]),
        const Divider(),
        for (final k in ColorKey.values)
          ListTile(
            leading: CircleAvatar(backgroundColor: Color(s.color(k))),
            title: Text(s.ja ? k.ja : k.en),
            onTap: () => pickFor(s.color(k), (v) => app.updateSettings(app.settings.copyWith(colors: {...app.settings.colors, k: v}))),
          ),
        SectionTitle('状態の色', 'Status colours'),
        for (final st in DataStatus.values)
          ListTile(
            leading: CircleAvatar(backgroundColor: Color(s.statusColor(st))),
            title: StatusBadge(st),
            onTap: () => pickFor(s.statusColor(st),
                (v) => app.updateSettings(app.settings.copyWith(statusColors: {...app.settings.statusColors, st: v}))),
          ),
      ]),
    );
  }
}

class _ColorDialog extends StatefulWidget {
  final int initial;
  const _ColorDialog(this.initial);
  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late int r = (widget.initial >> 16) & 0xFF, g = (widget.initial >> 8) & 0xFF, b = widget.initial & 0xFF;
  late final _hex = TextEditingController(text: _hexOf());
  String _hexOf() => '#${((r << 16) | (g << 8) | b).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  int get argb => 0xFF000000 | (r << 16) | (g << 8) | b;

  @override
  Widget build(BuildContext context) {
    Widget s(String l, int v, ValueChanged<int> f) => Row(children: [
          SizedBox(width: 18, child: Text(l)),
          Expanded(child: Slider(value: v.toDouble(), min: 0, max: 255, onChanged: (x) => setState(() {
            f(x.round());
            _hex.text = _hexOf();
          }))),
          SizedBox(width: 32, child: Text('$v')),
        ]);
    return AlertDialog(
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(height: 40, decoration: BoxDecoration(color: Color(argb), borderRadius: BorderRadius.circular(8))),
        Wrap(spacing: 4, children: [
          for (final v in neonPresets.values)
            GestureDetector(
              onTap: () => setState(() {
                r = (v >> 16) & 0xFF;
                g = (v >> 8) & 0xFF;
                b = v & 0xFF;
                _hex.text = _hexOf();
              }),
              child: Padding(padding: const EdgeInsets.all(3), child: CircleAvatar(radius: 12, backgroundColor: Color(v))),
            ),
        ]),
        s('R', r, (v) => r = v),
        s('G', g, (v) => g = v),
        s('B', b, (v) => b = v),
        TextField(
          controller: _hex,
          decoration: const InputDecoration(labelText: 'HEX'),
          onSubmitted: (t) {
            final v = int.tryParse(t.replaceAll('#', ''), radix: 16);
            if (v != null) {
              setState(() {
                r = (v >> 16) & 0xFF;
                g = (v >> 8) & 0xFF;
                b = v & 0xFF;
              });
            }
          },
        ),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context, argb), child: const Text('OK'))],
    );
  }
}

class MenuSettingsScreen extends StatelessWidget {
  const MenuSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    return Scaffold(
      appBar: AppBar(title: Text(app.pick('メニュー', 'Menu'))),
      body: ReorderableListView(
        onReorder: (a, b) {
          final l = [...s.menuOrder];
          final x = l.removeAt(a);
          l.insert(b > a ? b - 1 : b, x);
          app.updateSettings(s.copyWith(menuOrder: l));
        },
        children: [
          for (final m in s.menuOrder)
            ListTile(
              key: ValueKey(m),
              leading: Icon(menuIcon(m)),
              title: Text(s.ja ? m.ja : m.en),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  tooltip: app.pick('ホームのショートカット', 'Home shortcut'),
                  icon: Icon(s.shortcuts.contains(m) ? Icons.bolt : Icons.bolt_outlined),
                  onPressed: () => app.updateSettings(s.copyWith(
                      shortcuts: s.shortcuts.contains(m) ? ([...s.shortcuts]..remove(m)) : [...s.shortcuts, m])),
                ),
                Switch(
                  value: !s.hiddenMenu.contains(m),
                  onChanged: m == MenuItem.settings
                      ? null
                      : (v) => app.updateSettings(
                          s.copyWith(hiddenMenu: v ? ({...s.hiddenMenu}..remove(m)) : {...s.hiddenMenu, m})),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}

class TicketSettingsScreen extends StatelessWidget {
  const TicketSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.settings.ticket;
    void up(TicketPrefs p) => app.updateSettings(app.settings.copyWith(ticket: p));
    Widget sl(String ja, String en, double v, double min, double max, ValueChanged<double> f) => Row(children: [
          SizedBox(width: 140, child: Text(app.pick(ja, en))),
          Expanded(child: Slider(value: v.clamp(min, max), min: min, max: max, onChanged: f)),
        ]);
    return Scaffold(
      appBar: AppBar(title: Text(app.pick('きっぷの表示', 'Ticket customisation'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        TextFormField(
          initialValue: app.settings.passengerName ?? '',
          decoration: InputDecoration(labelText: app.pick('お名前・ニックネーム（任意）', 'Passenger name / nickname (optional)')),
          onChanged: (v) => app.updateSettings(app.settings.copyWith(passengerName: v)),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<TicketStyle?>(
          value: t.forcedStyle,
          decoration: InputDecoration(labelText: app.pick('デザイン', 'Style')),
          items: [
            DropdownMenuItem(value: null, child: Text(app.pick('自動（列車に合わせる）', 'Automatic (match the train)'))),
            for (final s in TicketStyle.values) DropdownMenuItem(value: s, child: Text('${s.ja} ${s.en}')),
          ],
          onChanged: (v) => up(v == null ? t.copyWith(clearStyle: true) : t.copyWith(forcedStyle: v)),
        ),
        SwitchListTile(title: Text(app.pick('アニメーション', 'Animations')), value: t.animations, onChanged: (v) => up(t.copyWith(animations: v))),
        SwitchListTile(title: Text(app.pick('装飾', 'Decorations')), value: t.decorations, onChanged: (v) => up(t.copyWith(decorations: v))),
        SwitchListTile(title: Text(app.pick('横向きレイアウト', 'Landscape layout')), value: t.landscape, onChanged: (v) => up(t.copyWith(landscape: v))),
        SwitchListTile(
            title: Text(app.pick('きっぷを旅程画面として使う', 'Use ticket as the main journey screen')),
            value: t.useAsJourneyScreen,
            onChanged: (v) => up(t.copyWith(useAsJourneyScreen: v))),
        SwitchListTile(title: Text(app.pick('乗車中は画面を消さない', 'Keep screen awake in Passenger Mode')), value: t.keepAwake, onChanged: (v) => up(t.copyWith(keepAwake: v))),
        sl('アニメ速度', 'Animation speed', t.animationSpeed, 0.25, 2, (v) => up(t.copyWith(animationSpeed: v))),
        sl('漢字の大きさ', 'Japanese size', t.jaSize, 0.7, 1.8, (v) => up(t.copyWith(jaSize: v))),
        sl('かなの大きさ', 'Hiragana size', t.kanaSize, 0.7, 1.8, (v) => up(t.copyWith(kanaSize: v))),
        sl('ローマ字の大きさ', 'Rōmaji size', t.romajiSize, 0.7, 1.8, (v) => up(t.copyWith(romajiSize: v))),
        ListTile(
          title: Text(app.pick('通過済みの印', 'Completion indicator')),
          trailing: DropdownButton<String>(
            value: t.completionIcon,
            items: const [
              DropdownMenuItem(value: 'check', child: Text('✓')),
              DropdownMenuItem(value: 'stamp', child: Text('印')),
              DropdownMenuItem(value: 'star', child: Text('★')),
              DropdownMenuItem(value: 'sakura', child: Text('🌸')),
            ],
            onChanged: (v) => up(t.copyWith(completionIcon: v)),
          ),
        ),
        ListTile(
          title: Text(app.pick('情報量', 'Information density')),
          trailing: DropdownButton<String>(
            value: t.density,
            items: const [
              DropdownMenuItem(value: 'compact', child: Text('Compact')),
              DropdownMenuItem(value: 'normal', child: Text('Normal')),
              DropdownMenuItem(value: 'detailed', child: Text('Detailed')),
            ],
            onChanged: (v) => up(t.copyWith(density: v)),
          ),
        ),
      ]),
    );
  }
}

/// Internal provider coverage matrix (§22).
class CoverageScreen extends StatelessWidget {
  const CoverageScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    return Scaffold(
      appBar: AppBar(title: Text(app.t('coverage'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        NeonCard(
          child: Text(app.pick(
              '導入済み：駅 ${app.stations.stations.length} / 路線 ${app.lines.length} / 時刻表のある駅 ${app.planner?.coveredStations.length ?? 0}',
              'Installed: ${app.stations.stations.length} stations / ${app.lines.length} lines / '
                  '${app.planner?.coveredStations.length ?? 0} stations with timetables')),
        ),
        for (final p in providerCatalog)
          NeonCard(
            color: p.state == ProviderState.excluded ? n.status(DataStatus.unavailable) : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(app.settings.ja ? p.nameJa : p.nameEn, style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('${p.licence}\n${app.pick('キャッシュ', 'Cache')}: ${app.settings.ja ? p.cache.ja : p.cache.en}'
                  '${p.requiresKey ? ' · ${app.pick('キー必要（無料）', 'free key required')}' : ''}'
                  '${p.stateReason != null ? '\n${p.stateReason}' : ''}',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Wrap(spacing: 4, runSpacing: 4, children: [
                for (final c in p.coverage)
                  Chip(
                    avatar: Icon(c.available ? Icons.check : Icons.close, size: 14,
                        color: c.available ? n.status(DataStatus.live) : n.status(DataStatus.cancelled)),
                    label: Text('${c.scope} · ${app.settings.ja ? c.capability.ja : c.capability.en}${c.note != null ? ' (${c.note})' : ''}',
                        style: const TextStyle(fontSize: 11)),
                  ),
              ]),
            ]),
          ),
      ]),
    );
  }
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final attributions = {
      for (final p in app.loadedPacks)
        for (final s in p.meta.sources) '${s.attribution}${s.licence != null ? ' — ${s.licence}' : ''}'
    };
    return Scaffold(
      appBar: AppBar(title: Text(app.t('privacy'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(app.pick('プライバシー', 'Privacy'), style: Theme.of(context).textTheme.titleLarge),
        Text(app.pick(
            '・アカウント登録は不要です。\n・お気に入り、履歴、きっぷは端末内にのみ保存されます。\n・位置情報は端末内で使用し、外部へ送信しません。\n'
                '・分析（アナリティクス）や広告の仕組みはありません。\n・ネットワーク通信は、運行情報・気象情報・データのダウンロードを有効にした場合のみ行います。',
            '• No account required.\n• Favourites, history and tickets are stored on this device only.\n'
                '• Location is used on-device and never transmitted.\n• No analytics or advertising.\n'
                '• Network requests happen only for live status, weather and data downloads you enable.')),
        const SizedBox(height: 16),
        Text(app.pick('データの出典', 'Data attribution'), style: Theme.of(context).textTheme.titleLarge),
        for (final a in attributions) Text('• $a'),
        const Text('• 公共交通オープンデータセンター (ODPT) — per-dataset licences'),
        const Text('• 出典：気象庁ホームページ'),
        const Text('• © OpenStreetMap contributors (only if a basemap is enabled)'),
        const SizedBox(height: 16),
        Text(app.pick('時刻・運賃・運行情報は参考情報です。必ず鉄道会社の公式情報をご確認ください。',
            'Times, fares and status are for reference. Always confirm with the official railway operator.')),
      ]),
    );
  }
}
