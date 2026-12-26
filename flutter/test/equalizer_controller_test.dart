import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/services/equalizer/equalizer_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBackend implements EqualizerBackend {
  EqualizerDeviceInfo info = const EqualizerDeviceInfo(
    bandFrequencies: [60, 230, 910, 3600, 14000],
    minDecibels: -15,
    maxDecibels: 15,
    supportsPreamp: true,
  );
  final calls = <String>[];
  List<double>? lastGains;
  bool? lastEnabled;
  double? lastPreamp;

  @override
  Future<EqualizerDeviceInfo> probe() async => info;

  @override
  Future<void> setEnabled(bool enabled) async {
    lastEnabled = enabled;
    calls.add('setEnabled:$enabled');
  }

  @override
  Future<void> applyGains(List<double> modelGains) async {
    lastGains = modelGains;
    calls.add('applyGains:${modelGains.length}');
  }

  @override
  Future<void> setPreamp(double decibels) async {
    lastPreamp = decibels;
    calls.add('setPreamp:$decibels');
  }

  @override
  Future<void> reapply() async {
    calls.add('reapply');
    if (lastEnabled != null) await setEnabled(lastEnabled!);
    if (lastGains != null) await applyGains(lastGains!);
    if (lastPreamp != null) await setPreamp(lastPreamp!);
  }
}

Future<ProviderContainer> _container(
  _FakeBackend backend,
  Map<String, Object> prefs,
) async {
  SharedPreferences.setMockInitialValues(prefs);
  final instance = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(instance),
      equalizerBackendProvider.overrideWithValue(backend),
    ],
  );
  addTearDown(container.dispose);
  container.read(equalizerProvider);
  // 等待设备探测完成
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!container.read(equalizerProvider).probed &&
      DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  return container;
}

void main() {
  group('预设增益数组（与 iOS GlassEqualizerPreset 完全一致）', () {
    test('各预设增益', () {
      expect(EqualizerPreset.flat.gains, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
      expect(EqualizerPreset.bass.gains, [6, 5, 3, 1, 0, 0, -1, -1, 0, 0]);
      expect(EqualizerPreset.vocal.gains, [-2, -1, 0, 2, 4, 4, 3, 2, 0, -1]);
      expect(EqualizerPreset.pop.gains, [2, 2, 1, 0, 2, 3, 2, 1, 2, 2]);
      expect(EqualizerPreset.rock.gains, [5, 4, 2, -1, -2, 1, 3, 4, 5, 4]);
      expect(EqualizerPreset.classical.gains, [3, 2, 1, 0, 0, 1, 2, 3, 4, 4]);
      expect(EqualizerPreset.jazz.gains, [3, 2, 1, 2, -1, -1, 0, 2, 3, 3]);
      expect(EqualizerPreset.electronic.gains, [
        5,
        4,
        1,
        -2,
        -1,
        2,
        4,
        3,
        5,
        4,
      ]);
      expect(EqualizerPreset.custom.gains, isNull);
    });

    test('预设名称与 rawValue', () {
      expect(EqualizerPreset.values.map((p) => p.name).toList(), [
        'flat',
        'bass',
        'vocal',
        'pop',
        'rock',
        'classical',
        'jazz',
        'electronic',
        'custom',
      ]);
      expect(EqualizerPreset.rock.displayName, '摇滚');
      expect(EqualizerPreset.rock.displayNameEn, 'Rock');
      expect(EqualizerPreset.fromStorage('jazz'), EqualizerPreset.jazz);
      expect(EqualizerPreset.fromStorage('nope'), EqualizerPreset.flat);
    });

    test('频段 / 增益上限与 iOS 一致', () {
      expect(EqualizerState.bandFrequencies, [
        31,
        62,
        125,
        250,
        500,
        1000,
        2000,
        4000,
        8000,
        16000,
      ]);
      expect(EqualizerState.maximumGain, 12);
      expect(EqualizerState.bandCount, 10);
    });
  });

  group('规范化', () {
    test('钳制到 ±12 并按 0.5 取整', () {
      expect(EqualizerState.normalizedGain(20), 12);
      expect(EqualizerState.normalizedGain(-30), -12);
      expect(EqualizerState.normalizedGain(3.3), 3.5);
      expect(EqualizerState.normalizedGain(3.24), 3.0);
      expect(EqualizerState.normalizedGain(-0.26), -0.5);
      expect(EqualizerState.normalizedGain(double.nan), 0);
    });

    test('不足 / 超过 10 个值时补齐 / 截断', () {
      expect(EqualizerState.normalizedGains(null), List.filled(10, 0.0));
      expect(EqualizerState.normalizedGains([1, 2]), [
        1.0,
        2.0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
      ]);
      expect(
        EqualizerState.normalizedGains(List.filled(12, 1.0)),
        List.filled(10, 1.0),
      );
    });

    test('旧版 5 段布局迁移到最近的 10 段频段（索引 0/2/4/7/9）', () {
      final migrated = EqualizerState.normalizedGains([1, 2, 3, 4, 5]);
      expect(migrated, [1.0, 0, 2.0, 0, 3.0, 0, 0, 4.0, 0, 5.0]);
    });

    test('10 段模型增益映射到设备频段（对数插值 + 钳制）', () {
      final mapped = EqualizerState.mapGainsToDeviceBands(
        EqualizerPreset.bass.gains!,
        [60, 230, 910, 3600, 14000],
        minDecibels: -15,
        maxDecibels: 15,
      );
      expect(mapped, hasLength(5));
      // 60Hz 介于 31/62 之间（接近 62 → 5），230Hz 介于 125/250 之间，910Hz 接近 1kHz → 0
      expect(mapped[0], closeTo(5.05, 0.1));
      // 910Hz 位于 500Hz(0) 与 1kHz(0) 之间 → 0
      expect(mapped[2], closeTo(0, 0.01));
      expect(mapped[4], closeTo(0, 0.01));
      // 设备范围钳制
      final clamped = EqualizerState.mapGainsToDeviceBands(
        List.filled(10, 12.0),
        [1000],
        minDecibels: -10,
        maxDecibels: 10,
      );
      expect(clamped, [10.0]);
      expect(
        EqualizerState.mapGainsToDeviceBands(List.filled(10, 0), []),
        isEmpty,
      );
    });
  });

  group('持久化（与 iOS 相同的键）', () {
    test('默认关闭、默认预设 flat；启用后写入 glass.equalizer.enabled', () async {
      final backend = _FakeBackend();
      final container = await _container(backend, {});
      final prefs = await SharedPreferences.getInstance();
      final state = container.read(equalizerProvider);
      expect(state.isEnabled, isFalse);
      expect(state.selectedPreset, EqualizerPreset.flat);
      expect(state.supported, isTrue);
      expect(state.deviceBandFrequencies, [60, 230, 910, 3600, 14000]);
      expect(state.deviceMinDecibels, -15);
      expect(state.deviceMaxDecibels, 15);

      await container.read(equalizerProvider.notifier).setEnabled(true);
      expect(container.read(equalizerProvider).isEnabled, isTrue);
      expect(prefs.getBool('glass.equalizer.enabled'), isTrue);
      expect(backend.lastEnabled, isTrue);
    });

    test('应用预设写入 gains / preset，并下发到设备', () async {
      final backend = _FakeBackend();
      final container = await _container(backend, {});
      final prefs = await SharedPreferences.getInstance();
      await container
          .read(equalizerProvider.notifier)
          .applyPreset(EqualizerPreset.rock);
      final state = container.read(equalizerProvider);
      expect(
        state.bandGains,
        EqualizerPreset.rock.gains!.map((g) => g.toDouble()).toList(),
      );
      expect(state.selectedPreset, EqualizerPreset.rock);
      expect(prefs.getStringList('glass.equalizer.bandGains'), [
        '5.0',
        '4.0',
        '2.0',
        '-1.0',
        '-2.0',
        '1.0',
        '3.0',
        '4.0',
        '5.0',
        '4.0',
      ]);
      expect(prefs.getString('glass.equalizer.preset'), 'rock');
      expect(backend.lastGains, state.bandGains);
      expect(backend.lastPreamp, 0);
    });

    test('手动调单段 → 钳制 + 预设变 custom + 清除自定义预设名', () async {
      final backend = _FakeBackend();
      final container = await _container(backend, {
        'glass.equalizer.preset': 'rock',
        'glass.equalizer.bandGains': [
          '5',
          '4',
          '2',
          '-1',
          '-2',
          '1',
          '3',
          '4',
          '5',
          '4',
        ],
        'glass.equalizer.customPresetName': '我的',
      });
      final prefs = await SharedPreferences.getInstance();
      final notifier = container.read(equalizerProvider.notifier);
      await notifier.setBandGain(0, 99);
      final state = container.read(equalizerProvider);
      expect(state.bandGains[0], 12.0);
      expect(state.bandGains[1], 4.0);
      expect(state.selectedPreset, EqualizerPreset.custom);
      expect(state.selectedCustomPresetName, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(prefs.getStringList('glass.equalizer.bandGains')!.first, '12.0');
      expect(prefs.getString('glass.equalizer.preset'), 'custom');
      expect(prefs.containsKey('glass.equalizer.customPresetName'), isFalse);
      expect(backend.lastGains, state.bandGains);
    });

    test('保存 / 删除自定义预设（JSON 存入 glass.equalizer.customPresets）', () async {
      final backend = _FakeBackend();
      final container = await _container(backend, {});
      final prefs = await SharedPreferences.getInstance();
      final notifier = container.read(equalizerProvider.notifier);
      expect(await notifier.saveCustomPreset('   '), isFalse);
      // 6.3 dB 按 0.5 步进取整为 6.5（iOS normalizedGain）
      await notifier.setPreampGain(6.3);
      expect(await notifier.saveCustomPreset(' 夜听 '), isTrue);
      var state = container.read(equalizerProvider);
      expect(state.selectedCustomPresetName, '夜听');
      expect(state.selectedPreset, EqualizerPreset.custom);
      final stored =
          jsonDecode(prefs.getString('glass.equalizer.customPresets')!) as List;
      expect(stored, hasLength(1));
      expect(stored.first['name'], '夜听');
      expect(stored.first['preampGain'], 6.5);
      expect(prefs.getString('glass.equalizer.customPresetName'), '夜听');
      expect(prefs.getDouble('glass.equalizer.preampGain'), 6.5);
      // 同名覆盖
      await notifier.setBandGain(3, -4.4);
      expect(await notifier.saveCustomPreset('夜听'), isTrue);
      state = container.read(equalizerProvider);
      expect(state.customPresets, hasLength(1));
      expect(state.customPresets.single.gains[3], -4.5);
      await notifier.deleteCustomPreset(state.customPresets.single);
      state = container.read(equalizerProvider);
      expect(state.customPresets, isEmpty);
      expect(state.selectedCustomPresetName, isNull);
      expect(
        jsonDecode(prefs.getString('glass.equalizer.customPresets')!) as List,
        isEmpty,
      );
    });

    test('启动时从持久化恢复（含 5 段迁移）', () async {
      final backend = _FakeBackend();
      final container = await _container(backend, {
        'glass.equalizer.enabled': true,
        'glass.equalizer.bandGains': ['1', '2', '3', '4', '5'],
        'glass.equalizer.preset': 'custom',
        'glass.equalizer.preampGain': 3.0,
        'glass.equalizer.customPresets': jsonEncode([
          {
            'id': 'p1',
            'name': '旧',
            'gains': [1, 1, 1, 1, 1],
            'preampGain': 2,
          },
          {
            'id': 'p2',
            'name': '  ',
            'gains': [0],
            'preampGain': 0,
          },
        ]),
      });
      final state = container.read(equalizerProvider);
      expect(state.isEnabled, isTrue);
      expect(state.bandGains, [1.0, 0, 2.0, 0, 3.0, 0, 0, 4.0, 0, 5.0]);
      expect(state.selectedPreset, EqualizerPreset.custom);
      expect(state.preampGain, 3.0);
      // 空名称的自定义预设被丢弃；旧 5 段预设同样迁移
      expect(state.customPresets, hasLength(1));
      expect(state.customPresets.single.gains, [
        1.0,
        0,
        1.0,
        0,
        1.0,
        0,
        0,
        1.0,
        0,
        1.0,
      ]);
      // 启动时把持久化参数下发到设备
      expect(backend.lastEnabled, isTrue);
      expect(backend.lastGains, state.bandGains);
      expect(backend.lastPreamp, 3.0);
    });

    test('reset 恢复 flat 并清零前级', () async {
      final backend = _FakeBackend();
      final container = await _container(backend, {
        'glass.equalizer.preset': 'electronic',
      });
      final notifier = container.read(equalizerProvider.notifier);
      await notifier.setPreampGain(4);
      await notifier.reset();
      final state = container.read(equalizerProvider);
      expect(state.selectedPreset, EqualizerPreset.flat);
      expect(state.bandGains, List.filled(10, 0.0));
      expect(state.preampGain, 0);
      expect(backend.lastPreamp, 0);
    });
  });

  test('设备没有均衡器时 supported = false，设置仍持久化', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!container.read(equalizerProvider).probed &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(container.read(equalizerProvider).supported, isFalse);
    await container.read(equalizerProvider.notifier).setEnabled(true);
    expect(prefs.getBool('glass.equalizer.enabled'), isTrue);
    expect(container.read(equalizerProvider).isEnabled, isTrue);
  });
}
