import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/settings/settings_controller.dart';
import '../../data/models/models.dart';
import '../playback/playback_providers.dart';

/// 均衡器预设，与 iOS `GlassEqualizerPreset` 完全一致（名称 + 增益数组，单位 dB）。
enum EqualizerPreset {
  flat('默认', 'Default', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  bass('低音增强', 'Bass Boost', [6, 5, 3, 1, 0, 0, -1, -1, 0, 0]),
  vocal('人声', 'Vocal', [-2, -1, 0, 2, 4, 4, 3, 2, 0, -1]),
  pop('流行', 'Pop', [2, 2, 1, 0, 2, 3, 2, 1, 2, 2]),
  rock('摇滚', 'Rock', [5, 4, 2, -1, -2, 1, 3, 4, 5, 4]),
  classical('古典', 'Classical', [3, 2, 1, 0, 0, 1, 2, 3, 4, 4]),
  jazz('爵士', 'Jazz', [3, 2, 1, 2, -1, -1, 0, 2, 3, 3]),
  electronic('电子', 'Electronic', [5, 4, 1, -2, -1, 2, 4, 3, 5, 4]),
  custom('自定义', 'Custom', null);

  const EqualizerPreset(this.displayName, this.displayNameEn, this.gains);

  final String displayName;
  final String displayNameEn;

  /// 10 段增益；`custom` 为 null（使用用户自定义值）。
  final List<double>? gains;

  String get id => name;

  static EqualizerPreset fromStorage(String? raw) {
    for (final preset in EqualizerPreset.values) {
      if (preset.name == raw) return preset;
    }
    return EqualizerPreset.flat;
  }
}

/// 用户自定义预设（iOS `GlassEqualizerCustomPreset`）。
class EqualizerCustomPreset {
  const EqualizerCustomPreset({
    required this.id,
    required this.name,
    required this.gains,
    required this.preampGain,
  });

  final String id;
  final String name;
  final List<double> gains;
  final double preampGain;

  EqualizerCustomPreset copyWith({
    String? name,
    List<double>? gains,
    double? preampGain,
  }) => EqualizerCustomPreset(
    id: id,
    name: name ?? this.name,
    gains: gains ?? this.gains,
    preampGain: preampGain ?? this.preampGain,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'gains': gains,
    'preampGain': preampGain,
  };

  factory EqualizerCustomPreset.fromJson(Map<String, dynamic> json) =>
      EqualizerCustomPreset(
        id: jsonText(json['id']).isEmpty
            ? EqualizerState.newPresetId()
            : jsonText(json['id']),
        name: jsonText(json['name']),
        gains: EqualizerState.normalizedGains(
          asJsonList(json['gains']).map(jsonDouble).toList(),
        ),
        preampGain: EqualizerState.normalizedGain(
          jsonDouble(json['preampGain']),
        ),
      );
}

/// 均衡器状态（持久化部分与 iOS `GlassEqualizer` 的 UserDefaults 键一一对应）。
class EqualizerState {
  const EqualizerState({
    this.isEnabled = false,
    this.bandGains = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.selectedPreset = EqualizerPreset.flat,
    this.selectedCustomPresetName,
    this.preampGain = 0,
    this.customPresets = const [],
    this.supported = false,
    this.probed = false,
    this.deviceBandFrequencies = const [],
    this.deviceMinDecibels = -maximumGain,
    this.deviceMaxDecibels = maximumGain,
    this.preampApplied = false,
  });

  /// iOS `bandFrequencies`：10 段中心频率（Hz）。
  static const List<double> bandFrequencies = [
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
  ];

  /// 增益上限（± dB，步进 0.5）。
  static const double maximumGain = 12;

  static const int bandCount = 10;

  /// 持久化键（与 iOS 相同）。
  static const enabledKey = 'glass.equalizer.enabled';
  static const gainsKey = 'glass.equalizer.bandGains';
  static const presetKey = 'glass.equalizer.preset';
  static const customPresetNameKey = 'glass.equalizer.customPresetName';
  static const customPresetsKey = 'glass.equalizer.customPresets';
  static const preampKey = 'glass.equalizer.preampGain';

  final bool isEnabled;

  /// 10 段增益（dB，已按 ±12 / 0.5 步进规范化）。
  final List<double> bandGains;
  final EqualizerPreset selectedPreset;
  final String? selectedCustomPresetName;

  /// 前级增益（dB）。Android 端正值通过 LoudnessEnhancer 近似，负值不生效。
  final double preampGain;
  final List<EqualizerCustomPreset> customPresets;

  /// 设备是否提供均衡器（Android `AndroidEqualizer` 可用）。
  final bool supported;

  /// 是否已完成设备探测（探测前 `supported` 未知，UI 应显示加载态）。
  final bool probed;

  /// 设备均衡器的各段中心频率（可能与 10 段不同，UI 按此绘制）。
  final List<double> deviceBandFrequencies;
  final double deviceMinDecibels;
  final double deviceMaxDecibels;

  /// 前级增益是否实际作用到设备。
  final bool preampApplied;

  /// 10 段模型增益映射到设备各段后的值（用于 UI 展示真实生效曲线）。
  List<double> get deviceBandGains => mapGainsToDeviceBands(
    bandGains,
    deviceBandFrequencies,
    minDecibels: deviceMinDecibels,
    maxDecibels: deviceMaxDecibels,
  );

  EqualizerState copyWith({
    bool? isEnabled,
    List<double>? bandGains,
    EqualizerPreset? selectedPreset,
    String? selectedCustomPresetName,
    bool clearCustomPresetName = false,
    double? preampGain,
    List<EqualizerCustomPreset>? customPresets,
    bool? supported,
    bool? probed,
    List<double>? deviceBandFrequencies,
    double? deviceMinDecibels,
    double? deviceMaxDecibels,
    bool? preampApplied,
  }) {
    return EqualizerState(
      isEnabled: isEnabled ?? this.isEnabled,
      bandGains: bandGains ?? this.bandGains,
      selectedPreset: selectedPreset ?? this.selectedPreset,
      selectedCustomPresetName: clearCustomPresetName
          ? null
          : (selectedCustomPresetName ?? this.selectedCustomPresetName),
      preampGain: preampGain ?? this.preampGain,
      customPresets: customPresets ?? this.customPresets,
      supported: supported ?? this.supported,
      probed: probed ?? this.probed,
      deviceBandFrequencies:
          deviceBandFrequencies ?? this.deviceBandFrequencies,
      deviceMinDecibels: deviceMinDecibels ?? this.deviceMinDecibels,
      deviceMaxDecibels: deviceMaxDecibels ?? this.deviceMaxDecibels,
      preampApplied: preampApplied ?? this.preampApplied,
    );
  }

  /// 把增益钳制到 ±maximumGain 并按 0.5 取整（iOS `normalizedGain`）。
  static double normalizedGain(double value) {
    if (value.isNaN) return 0;
    final clamped = math.min(math.max(value, -maximumGain), maximumGain);
    return (clamped * 2).round() / 2;
  }

  /// 规范化为 10 段；兼容旧版 5 段布局迁移到新布局最近的频段（iOS `normalizedGains`）。
  static List<double> normalizedGains(List<double>? values) {
    final input = values ?? const [];
    if (input.length == 5) {
      const legacyIndexes = [0, 2, 4, 7, 9];
      final migrated = List<double>.filled(bandCount, 0);
      for (var legacyIndex = 0; legacyIndex < input.length; legacyIndex++) {
        migrated[legacyIndexes[legacyIndex]] = input[legacyIndex];
      }
      return migrated.map(normalizedGain).toList();
    }
    return List<double>.generate(
      bandCount,
      (index) => normalizedGain(index < input.length ? input[index] : 0),
      growable: false,
    );
  }

  /// 10 段模型增益 → 设备频段（对数频率域线性插值，再钳制到设备范围）。
  static List<double> mapGainsToDeviceBands(
    List<double> modelGains,
    List<double> deviceFrequencies, {
    double minDecibels = -maximumGain,
    double maxDecibels = maximumGain,
  }) {
    if (deviceFrequencies.isEmpty) return const [];
    final gains = normalizedGains(modelGains);
    double modelGainAt(double frequency) {
      final f = math.max(frequency, 1.0);
      final logF = math.log(f);
      final logs = bandFrequencies
          .map((hz) => math.log(math.max(hz, 1.0)))
          .toList();
      if (logF <= logs.first) return gains.first;
      if (logF >= logs.last) return gains.last;
      for (var i = 0; i < logs.length - 1; i++) {
        if (logF >= logs[i] && logF <= logs[i + 1]) {
          final t = (logF - logs[i]) / (logs[i + 1] - logs[i]);
          return gains[i] + (gains[i + 1] - gains[i]) * t;
        }
      }
      return gains.last;
    }

    return deviceFrequencies
        .map((hz) => modelGainAt(hz).clamp(minDecibels, maxDecibels))
        .toList();
  }

  static String newPresetId() {
    final rnd = math.Random.secure();
    const hex = '0123456789abcdef';
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i++) {
      if (i == 12) {
        buffer.write('4');
      } else if (i == 16) {
        buffer.write(hex[8 + rnd.nextInt(4)]);
      } else {
        buffer.write(hex[rnd.nextInt(16)]);
      }
    }
    final raw = buffer.toString();
    return '${raw.substring(0, 8)}-${raw.substring(8, 12)}-${raw.substring(12, 16)}-'
        '${raw.substring(16, 20)}-${raw.substring(20, 32)}';
  }
}

/// 设备均衡器能力。
class EqualizerDeviceInfo {
  const EqualizerDeviceInfo({
    required this.bandFrequencies,
    required this.minDecibels,
    required this.maxDecibels,
    this.supportsPreamp = false,
  });

  final List<double> bandFrequencies;
  final double minDecibels;
  final double maxDecibels;
  final bool supportsPreamp;
}

/// 均衡器后端抽象（默认实现基于 just_audio `AndroidEqualizer`；测试可替换）。
abstract class EqualizerBackend {
  Future<EqualizerDeviceInfo> probe();
  Future<void> setEnabled(bool enabled);
  Future<void> applyGains(List<double> modelGains);
  Future<void> setPreamp(double decibels);

  /// 新音源加载后重新下发全部参数。
  Future<void> reapply();
}

/// just_audio 实现：`AndroidEqualizer`（频段 / dB 范围由设备决定）+ `AndroidLoudnessEnhancer`（正前级增益近似）。
class JustAudioEqualizerBackend implements EqualizerBackend {
  JustAudioEqualizerBackend(this._equalizer, [this._loudnessEnhancer]);

  final AndroidEqualizer _equalizer;
  final AndroidLoudnessEnhancer? _loudnessEnhancer;
  EqualizerDeviceInfo? _info;
  bool _enabled = false;
  List<double> _modelGains = const [];
  double _preamp = 0;

  @override
  Future<EqualizerDeviceInfo> probe() async {
    final parameters = await _equalizer.parameters;
    _info = EqualizerDeviceInfo(
      bandFrequencies: parameters.bands
          .map((band) => band.centerFrequency)
          .toList(),
      minDecibels: parameters.minDecibels,
      maxDecibels: parameters.maxDecibels,
      supportsPreamp: _loudnessEnhancer != null,
    );
    return _info!;
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    await _equalizer.setEnabled(enabled);
    if (_loudnessEnhancer != null) {
      await _loudnessEnhancer.setEnabled(enabled && _preamp > 0);
    }
  }

  @override
  Future<void> applyGains(List<double> modelGains) async {
    _modelGains = modelGains;
    final info = _info;
    if (info == null) return;
    final mapped = EqualizerState.mapGainsToDeviceBands(
      modelGains,
      info.bandFrequencies,
      minDecibels: info.minDecibels,
      maxDecibels: info.maxDecibels,
    );
    final parameters = await _equalizer.parameters;
    for (var i = 0; i < parameters.bands.length && i < mapped.length; i++) {
      await parameters.bands[i].setGain(mapped[i]);
    }
  }

  @override
  Future<void> setPreamp(double decibels) async {
    _preamp = decibels;
    final enhancer = _loudnessEnhancer;
    if (enhancer == null) return;
    // Android LoudnessEnhancer 只能放大：正值按 dB 下发，负值 / 零值关闭。
    final applied = decibels > 0;
    await enhancer.setTargetGain(applied ? decibels : 0);
    await enhancer.setEnabled(_enabled && applied);
  }

  @override
  Future<void> reapply() async {
    await setEnabled(_enabled);
    if (_modelGains.isNotEmpty) {
      final gains = _modelGains;
      await applyGains(gains);
    }
    await setPreamp(_preamp);
  }
}

/// 可在测试中 override 的后端 Provider（默认由 EqualizerController 从播放器探测）。
final equalizerBackendProvider = Provider<EqualizerBackend?>((ref) => null);

/// 10 段均衡器（与 iOS `GlassEqualizer` 相同的键、预设与语义）。
final equalizerProvider = NotifierProvider<EqualizerController, EqualizerState>(
  EqualizerController.new,
);

class EqualizerController extends Notifier<EqualizerState> {
  EqualizerBackend? _backend;
  Timer? _persistTimer;

  @override
  EqualizerState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final storedGains = prefs.getStringList(EqualizerState.gainsKey);
    final customPresets = _loadCustomPresets(
      prefs.getString(EqualizerState.customPresetsKey),
    );
    final state = EqualizerState(
      isEnabled: prefs.getBool(EqualizerState.enabledKey) ?? false,
      bandGains: EqualizerState.normalizedGains(
        storedGains?.map((value) => double.tryParse(value) ?? 0).toList(),
      ),
      selectedPreset: EqualizerPreset.fromStorage(
        prefs.getString(EqualizerState.presetKey),
      ),
      selectedCustomPresetName: prefs.getString(
        EqualizerState.customPresetNameKey,
      ),
      preampGain: EqualizerState.normalizedGain(
        double.tryParse(
              prefs.get(EqualizerState.preampKey)?.toString() ?? '',
            ) ??
            0,
      ),
      customPresets: customPresets,
    );
    ref.onDispose(() => _persistTimer?.cancel());
    unawaited(_attachBackend());
    return state;
  }

  static List<EqualizerCustomPreset> _loadCustomPresets(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      return asJsonList(decoded)
          .map((item) => EqualizerCustomPreset.fromJson(asJsonMap(item)))
          .where((preset) => preset.name.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 连接播放器均衡器并读取设备能力；没有设备均衡器时 `supported = false`。
  Future<void> _attachBackend() async {
    // build() 内以 unawaited 调用：先让出事件循环，避免在 state 初始化前写 state
    await Future<void>.delayed(Duration.zero);
    if (!ref.mounted) return;
    EqualizerBackend? backend;
    try {
      backend = ref.read(equalizerBackendProvider);
      if (backend == null) {
        final handler = ref.read(audioHandlerProvider);
        final equalizer = handler.androidEqualizer;
        if (equalizer != null) {
          backend = JustAudioEqualizerBackend(
            equalizer,
            handler.androidLoudnessEnhancer,
          );
        }
      }
    } catch (_) {
      backend = null;
    }
    if (backend == null) {
      state = state.copyWith(supported: false, probed: true);
      return;
    }
    _backend = backend;
    EqualizerDeviceInfo info;
    try {
      info = await backend.probe();
    } catch (_) {
      if (ref.mounted) state = state.copyWith(supported: false, probed: true);
      _backend = null;
      return;
    }
    if (!ref.mounted) return;
    state = state.copyWith(
      supported: info.bandFrequencies.isNotEmpty,
      probed: true,
      deviceBandFrequencies: info.bandFrequencies,
      deviceMinDecibels: info.minDecibels,
      deviceMaxDecibels: info.maxDecibels,
      preampApplied: info.supportsPreamp,
    );
    // 新音源加载后重新下发（just_audio 在重新激活时会恢复参数，这里兜底）
    try {
      final handler = ref.read(audioHandlerProvider);
      if (!handler.onAudioSourceAttached.contains(_reapplyAfterSourceChanged)) {
        handler.onAudioSourceAttached.add(_reapplyAfterSourceChanged);
      }
    } catch (_) {
      // 无播放器（测试）
    }
    // 把持久化的设置推送到后端（后端初始状态未知）
    try {
      await backend.setEnabled(state.isEnabled);
      await backend.applyGains(state.bandGains);
      await backend.setPreamp(state.preampGain);
    } catch (_) {
      // 播放器尚未连接到平台时忽略，下次加载音源会再次下发
    }
  }

  Future<void> _reapplyAfterSourceChanged() async {
    final backend = _backend;
    if (backend == null) return;
    try {
      await backend.reapply();
    } catch (_) {
      // 播放器尚未连接到平台时忽略，下次加载音源会再次下发
    }
  }

  // MARK: - 设置

  Future<void> setEnabled(bool enabled) async {
    if (state.isEnabled == enabled) return;
    state = state.copyWith(isEnabled: enabled);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(EqualizerState.enabledKey, enabled);
    await _backend?.setEnabled(enabled);
  }

  Future<void> setBandGain(int index, double gain) async {
    if (index < 0 || index >= EqualizerState.bandCount) return;
    final normalized = EqualizerState.normalizedGain(gain);
    final gains = List<double>.from(state.bandGains);
    if (gains[index] == normalized) return;
    gains[index] = normalized;
    state = state.copyWith(
      bandGains: gains,
      selectedPreset: EqualizerPreset.custom,
      clearCustomPresetName: true,
    );
    await _backend?.applyGains(gains);
    _schedulePersist();
  }

  Future<void> setPreampGain(double gain) async {
    final normalized = EqualizerState.normalizedGain(gain);
    if (state.preampGain == normalized) return;
    state = state.copyWith(
      preampGain: normalized,
      selectedPreset: EqualizerPreset.custom,
      clearCustomPresetName: true,
    );
    await _backend?.setPreamp(normalized);
    _schedulePersist();
  }

  Future<void> applyPreset(EqualizerPreset preset) async {
    final gains = preset.gains;
    if (gains == null) return;
    final normalized = EqualizerState.normalizedGains(gains);
    state = state.copyWith(
      bandGains: normalized,
      selectedPreset: preset,
      clearCustomPresetName: true,
      preampGain: 0,
    );
    await _backend?.applyGains(normalized);
    await _backend?.setPreamp(0);
    await _persistNow();
  }

  Future<void> applyCustomPreset(EqualizerCustomPreset preset) async {
    final normalized = EqualizerState.normalizedGains(preset.gains);
    final normalizedPreamp = EqualizerState.normalizedGain(preset.preampGain);
    state = state.copyWith(
      bandGains: normalized,
      selectedPreset: EqualizerPreset.custom,
      selectedCustomPresetName: preset.name,
      preampGain: normalizedPreamp,
    );
    await _backend?.applyGains(normalized);
    await _backend?.setPreamp(normalizedPreamp);
    await _persistNow();
  }

  /// 以当前增益保存为自定义预设（同名覆盖）；名称为空返回 false。
  Future<bool> saveCustomPreset(String name) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return false;
    final presets = List<EqualizerCustomPreset>.from(state.customPresets);
    final index = presets.indexWhere(
      (preset) => preset.name.toLowerCase() == trimmedName.toLowerCase(),
    );
    final current = EqualizerCustomPreset(
      id: index >= 0 ? presets[index].id : EqualizerState.newPresetId(),
      name: trimmedName,
      gains: List<double>.from(state.bandGains),
      preampGain: state.preampGain,
    );
    if (index >= 0) {
      presets[index] = current;
    } else {
      presets.add(current);
    }
    state = state.copyWith(
      customPresets: presets,
      selectedPreset: EqualizerPreset.custom,
      selectedCustomPresetName: trimmedName,
    );
    await _persistNow();
    return true;
  }

  Future<void> deleteCustomPreset(EqualizerCustomPreset preset) async {
    final presets = state.customPresets
        .where((item) => item.id != preset.id)
        .toList();
    state = state.copyWith(
      customPresets: presets,
      clearCustomPresetName: state.selectedCustomPresetName == preset.name,
    );
    await _persistNow();
  }

  /// 恢复默认（flat）。
  Future<void> reset() => applyPreset(EqualizerPreset.flat);

  // MARK: - 持久化

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(_persistNow()),
    );
  }

  Future<void> _persistNow() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(
      EqualizerState.gainsKey,
      state.bandGains.map((g) => g.toString()).toList(),
    );
    await prefs.setString(EqualizerState.presetKey, state.selectedPreset.name);
    final customName = state.selectedCustomPresetName;
    if (customName != null) {
      await prefs.setString(EqualizerState.customPresetNameKey, customName);
    } else {
      await prefs.remove(EqualizerState.customPresetNameKey);
    }
    await prefs.setDouble(EqualizerState.preampKey, state.preampGain);
    await prefs.setString(
      EqualizerState.customPresetsKey,
      jsonEncode(state.customPresets.map((preset) => preset.toJson()).toList()),
    );
  }
}
