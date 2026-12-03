import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihon_tetsudo/main.dart';
import 'package:nihon_tetsudo/screens/settings_screen.dart';
import 'package:nihon_tetsudo/state/app_state.dart';
import 'package:nihon_tetsudo/state/settings.dart';
import 'package:nihon_tetsudo/theme/neon_theme.dart';
import 'package:nihon_tetsudo/widgets/common.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

void main() {
  group('Settings', () {
    test('JSON round-trip keeps colours, sizes, filters and menu', () {
      const s = Settings(
        language: 'en',
        size: UiSize.gigantic,
        colors: {ColorKey.borders: 0xFFFF00FF},
        statusColors: {DataStatus.delayed: 0xFF123456},
        rainbow: true,
        filter: ServiceFilter(mode: FilterMode.exclude, categories: {TrainCategory.shinkansen}),
        hiddenMenu: {MenuItem.sleeper},
        homeStationId: 'n02:abc',
      );
      final back = Settings.fromJson(s.toJson());
      expect(back.language, 'en');
      expect(back.size, UiSize.gigantic);
      expect(back.color(ColorKey.borders), 0xFFFF00FF);
      expect(back.color(ColorKey.clocks), ColorKey.clocks.defaultArgb);
      expect(back.statusColor(DataStatus.delayed), 0xFF123456);
      expect(back.filter.mode, FilterMode.exclude);
      expect(back.filter.categories, {TrainCategory.shinkansen});
      expect(back.hiddenMenu, {MenuItem.sleeper});
      expect(back.homeStationId, 'n02:abc');
      expect(back.menuOrder, containsAll(MenuItem.values));
    });

    test('background stays absolute black whatever the neon colour', () {
      for (final c in neonPresets.values) {
        final theme = buildTheme(Neon(Settings(colors: {ColorKey.borders: c})));
        expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      }
    });

    test('older backups without new menu items migrate safely', () {
      final s = Settings.fromJson({'menu': ['home', 'settings']});
      expect(s.menuOrder.first, MenuItem.home);
      expect(s.menuOrder, containsAll(MenuItem.values));
    });
  });

  testWidgets('shell renders with no data installed', (tester) async {
    final state = AppState()..loading = false;
    await tester.pumpWidget(AppScope(state: state, child: const NihonTetsudoApp()));
    await tester.pump();
    expect(find.text('日本鉄道'), findsWidgets);
    expect(find.text('にほんてつどう'), findsWidgets);
    expect(find.byType(NavigationBar), findsOneWidget);
    // Tear down so periodic timers (clock, status bar) are cancelled.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('status badges always show text, not colour alone', (tester) async {
    final state = AppState()..settings = const Settings(language: 'en');
    await tester.pumpWidget(AppScope(
      state: state,
      child: const MaterialApp(home: Scaffold(body: Column(children: [
        StatusBadge(DataStatus.live),
        StatusBadge(DataStatus.estimated),
        StatusBadge(DataStatus.unavailable),
      ]))),
    ));
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('ESTIMATED'), findsOneWidget);
    expect(find.text('UNAVAILABLE'), findsOneWidget);
  });

  test('app version constant matches 1.0.0', () => expect(appVersion, '1.0.0'));
}
