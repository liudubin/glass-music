import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/features/player/player_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

ProviderContainer _container(SharedPreferences prefs) {
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('PlayerLayout defaults', () {
    test('mirror iOS PlayerLayoutStore.defaultEntry', () {
      expect(
        PlayerLayoutDefaults.forPart(PlayerLayoutPart.cover),
        const PlayerLayoutEntry(),
      );
      expect(
        PlayerLayoutDefaults.forPart(PlayerLayoutPart.progress),
        const PlayerLayoutEntry(x: 0, y: 17, scale: 1),
      );
      expect(
        PlayerLayoutDefaults.forPart(PlayerLayoutPart.controls),
        const PlayerLayoutEntry(x: 0, y: 14, scale: 1.05),
      );
      expect(
        PlayerLayoutDefaults.forPart(PlayerLayoutPart.loop),
        const PlayerLayoutEntry(x: -5, y: 0, scale: 1.15),
      );
      expect(
        PlayerLayoutDefaults.forPart(PlayerLayoutPart.queue),
        const PlayerLayoutEntry(x: 5, y: 0, scale: 1.15),
      );
      expect(
        PlayerLayoutDefaults.forPart(PlayerLayoutPart.grabber),
        const PlayerLayoutEntry(x: 0, y: 27, scale: 0.7),
      );
      expect(
        PlayerLayoutDefaults.forPart(PlayerLayoutPart.playPause),
        const PlayerLayoutEntry(),
      );
      expect(
        PlayerLayoutDefaults.forApple(AppleMusicLayoutPart.top),
        const PlayerLayoutEntry(y: -63),
      );
      expect(
        PlayerLayoutDefaults.forApple(AppleMusicLayoutPart.cover),
        const PlayerLayoutEntry(),
      );
    });

    test('editable classic parts exclude vinyl internals but keep lyric', () {
      expect(PlayerLayoutPart.editableCases, contains(PlayerLayoutPart.lyric));
      expect(
        PlayerLayoutPart.editableCases,
        isNot(contains(PlayerLayoutPart.vinylAlbum)),
      );
      expect(
        PlayerLayoutPart.editableCases,
        isNot(contains(PlayerLayoutPart.vinylLyricsHeader)),
      );
      expect(PlayerLayoutPart.editableCases.length, 15);
    });
  });

  group('classic layout persistence', () {
    test('setEntry / moveBy / reset write glass.playerLayoutData', () async {
      final sharedPrefs = await _prefs();
      final container = _container(sharedPrefs);
      final notifier = container.read(playerLayoutProvider.notifier);

      notifier.setEntry(
        PlayerLayoutPart.cover,
        const PlayerLayoutEntry(x: 12, y: -24, scale: 1.2),
      );
      final stored = jsonDecode(
        sharedPrefs.getString('glass.playerLayoutData')!,
      ) as Map<String, dynamic>;
      expect(stored['封面'], {'x': 12.0, 'y': -24.0, 'scale': 1.2});
      expect(
        container.read(playerLayoutProvider)[PlayerLayoutPart.cover.rawValue],
        const PlayerLayoutEntry(x: 12, y: -24, scale: 1.2),
      );

      // 2pt 网格吸附：从 (12,-24) 拖 (3.2, 4.9) → (16,-20)。
      notifier.moveBy(PlayerLayoutPart.cover, const Offset(3.2, 4.9));
      expect(
        container.read(playerLayoutProvider)[PlayerLayoutPart.cover.rawValue],
        const PlayerLayoutEntry(x: 16, y: -20, scale: 1.2),
      );

      final reloaded = _container(sharedPrefs).read(playerLayoutProvider);
      expect(
        reloaded[PlayerLayoutPart.cover.rawValue],
        const PlayerLayoutEntry(x: 16, y: -20, scale: 1.2),
      );
      expect(
        reloaded[PlayerLayoutPart.progress.rawValue],
        isNull,
        reason: '未自定义的组件不应写入存储，读取时回退默认值',
      );

      notifier.reset(PlayerLayoutPart.cover);
      expect(
        container.read(playerLayoutProvider)[PlayerLayoutPart.cover.rawValue],
        isNull,
      );
      expect(
        jsonDecode(sharedPrefs.getString('glass.playerLayoutData')!)
            as Map<String, dynamic>,
        isNot(contains('封面')),
      );
    });

    test('loads a saved JSON map (iOS-compatible format)', () async {
      final sharedPrefs = await _prefs({
        'glass.playerLayoutData': jsonEncode({
          '封面': {'x': 10, 'y': -8, 'scale': 0.9},
          '进度条': {'y': 4},
          '指示线': {'scale': 1.2},
        }),
      });
      final container = _container(sharedPrefs);
      final notifier = container.read(playerLayoutProvider.notifier);
      expect(
        notifier.entry(PlayerLayoutPart.cover),
        const PlayerLayoutEntry(x: 10, y: -8, scale: 0.9),
      );
      // 缺少字段的老存档补默认值（scale 1 / x,y 0）。
      expect(
        notifier.entry(PlayerLayoutPart.progress),
        const PlayerLayoutEntry(y: 4, scale: 1),
      );
      expect(
        notifier.entry(PlayerLayoutPart.grabber),
        const PlayerLayoutEntry(scale: 1.2),
      );
      expect(notifier.isCustomized(PlayerLayoutPart.cover), isTrue);
      expect(notifier.isCustomized(PlayerLayoutPart.queue), isFalse);
    });

    test('resetAll clears stored entries', () async {
      final sharedPrefs = await _prefs();
      final container = _container(sharedPrefs);
      final notifier = container.read(playerLayoutProvider.notifier);
      notifier
        ..setEntry(PlayerLayoutPart.cover, const PlayerLayoutEntry(x: 4))
        ..setEntry(PlayerLayoutPart.title, const PlayerLayoutEntry(y: 6))
        ..resetAll();
      expect(container.read(playerLayoutProvider), isEmpty);
      expect(sharedPrefs.getString('glass.playerLayoutData'), '{}');
    });
  });

  group('Apple Music layout persistence', () {
    test(
      'setEntry / reset / resetAll use glass.appleMusic.layoutData',
      () async {
        final sharedPrefs = await _prefs();
        final container = _container(sharedPrefs);
        final notifier = container.read(appleMusicLayoutProvider.notifier);
        notifier.setEntry(
          AppleMusicLayoutPart.cover,
          const PlayerLayoutEntry(x: 6, y: 12, scale: 1.25),
        );
        notifier.setEntry(
          AppleMusicLayoutPart.actions,
          const PlayerLayoutEntry(y: -10),
        );
        final stored = jsonDecode(
          sharedPrefs.getString('glass.appleMusic.layoutData')!,
        ) as Map<String, dynamic>;
        expect(stored['封面'], {'x': 6.0, 'y': 12.0, 'scale': 1.25});
        expect(stored['底部按钮'], {'x': 0.0, 'y': -10.0, 'scale': 1.0});

        final reloaded = _container(sharedPrefs).read(appleMusicLayoutProvider);
        expect(
          reloaded['封面'],
          const PlayerLayoutEntry(x: 6, y: 12, scale: 1.25),
        );
        expect(notifier.entry(AppleMusicLayoutPart.top).y, -63);

        notifier.reset(AppleMusicLayoutPart.cover);
        expect(notifier.entry(AppleMusicLayoutPart.cover).scale, 1);
        notifier.resetAll();
        expect(container.read(appleMusicLayoutProvider), isEmpty);
        expect(sharedPrefs.getString('glass.appleMusic.layoutData'), '{}');
      },
    );

    test('migrates legacy scalar keys when no layout JSON exists', () async {
      final sharedPrefs = await _prefs({
        'glass.appleMusic.coverScale': 1.15,
        'glass.appleMusic.topY': -40.0,
        'glass.appleMusic.controlsY': 8.0,
        'glass.appleMusic.actionsY': -12.0,
      });
      final container = _container(sharedPrefs);
      final notifier = container.read(appleMusicLayoutProvider.notifier);
      expect(notifier.entry(AppleMusicLayoutPart.cover).scale, 1.15);
      expect(notifier.entry(AppleMusicLayoutPart.top).y, -40);
      expect(notifier.entry(AppleMusicLayoutPart.play).y, 8);
      expect(notifier.entry(AppleMusicLayoutPart.previous).y, 8);
      expect(notifier.entry(AppleMusicLayoutPart.actions).y, -12);
      // 迁移结果写回新的 JSON 键。
      expect(sharedPrefs.getString('glass.appleMusic.layoutData'), isNotNull);
    });

    test('moveBy snaps to the 2pt grid', () async {
      final container = _container(await _prefs());
      final notifier = container.read(appleMusicLayoutProvider.notifier);
      notifier
        ..setEntry(AppleMusicLayoutPart.title, const PlayerLayoutEntry())
        ..moveBy(AppleMusicLayoutPart.title, const Offset(4.4, -3.1));
      expect(
        notifier.entry(AppleMusicLayoutPart.title),
        const PlayerLayoutEntry(x: 4, y: -4, scale: 1),
      );
    });
  });
}
