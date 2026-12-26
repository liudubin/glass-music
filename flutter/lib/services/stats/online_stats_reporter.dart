import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 匿名在线时长上报（服务端：`server/stats`，接口 `POST /glassmusic/stats/report`）。
///
/// 口径与 iOS `OnlineStatsReporter` 一致：
/// - `install_id`：首次随机生成并持久化，与账号 / 硬件 ID 无关；
/// - 每 [interval] 心跳一次，`interval_seconds = min(距上次上报, 150 s)`，
///   空档超过 150 s（进程被杀 / 长时间挂起）的部分不计入在线；
/// - 只在「活跃」时计时：前台、或正在播放；两者都不满足时跳过并重置起点，
///   避免后台闲置的进程被算成在线；
/// - 听歌时长由 `PlaybackService.onListening` 喂入 [addListening]，随下一次心跳带出；
/// - 任何网络失败都静默丢弃，不重试堆积，不影响 App 其它功能。
class OnlineStatsReporter {
  OnlineStatsReporter({
    required this._prefs,
    required this._dio,
    required this._isEnabled,
    this._endpoint = defaultEndpoint,
    DateTime Function()? now,
    this._interval = const Duration(seconds: 60),
  }) : _now = now ?? DateTime.now;

  static const String defaultEndpoint =
      'http://8.163.69.242/glassmusic/stats/report';
  static const String installIdKey = 'glass.stats.installId.v1';
  static const Duration maxGap = Duration(seconds: 150);
  static const Duration requestTimeout = Duration(seconds: 10);

  final SharedPreferences _prefs;
  final Dio _dio;
  final bool Function() _isEnabled;
  final String _endpoint;
  final DateTime Function() _now;
  final Duration _interval;

  Timer? _timer;
  DateTime? _lastSentAt;
  double _pendingListening = 0;
  bool _foreground = false;
  bool _playing = false;
  Future<void>? _inFlight;
  String? _installId;
  PackageInfo? _packageInfo;

  /// 本次安装的匿名 ID（32 位十六进制）。
  String get installId => _installId ??= _loadOrCreateInstallId();

  /// 前台或正在播放才算「活跃」。
  bool get isActive => _foreground || _playing;

  /// 待发送的听歌秒数（测试 / 调试用）。
  double get pendingListening => _pendingListening;

  /// 最近一次成功或失败的上报时间（测试 / 调试用）。
  DateTime? get lastSentAt => _lastSentAt;

  void setForeground(bool value) {
    _foreground = value;
    if (value) unawaited(tick());
  }

  void setPlaying(bool value) {
    _playing = value;
    if (value) unawaited(tick());
  }

  void addListening(double seconds) {
    if (seconds > 0) _pendingListening += seconds;
  }

  /// 启动周期心跳，并立刻上报一次（interval 0，用于「此刻在线」）。
  /// 在 `main()` 里调用时 App 正处于前台，所以先按前台算；随后由
  /// `WidgetsBindingObserver` 的生命周期回调纠正。
  void start() {
    _foreground = true;
    _timer ??= Timer.periodic(_interval, (_) => unawaited(tick()));
    unawaited(tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// 发一次心跳。不活跃或已关闭时直接返回，并重置起点（关闭期间不计入）。
  /// 已有在途请求时直接返回该请求，不重复发送。
  Future<void> tick() {
    if (!_isEnabled() || !isActive) {
      _lastSentAt = null;
      return Future.value();
    }
    final running = _inFlight;
    if (running != null) return running;
    final future = _send();
    _inFlight = future;
    return future;
  }

  Future<void> _send() async {
    final now = _now();
    var intervalSeconds = 0.0;
    final last = _lastSentAt;
    if (last != null) {
      final gap = now.difference(last);
      if (gap <= maxGap) {
        intervalSeconds = gap.inMicroseconds / 1e6;
      }
    }
    _lastSentAt = now;
    final listening = _pendingListening;
    final foreground = _foreground;
    final playing = _playing;
    try {
      final info = await _loadPackageInfo();
      await _dio.post(
        _endpoint,
        data: {
          'install_id': installId,
          'platform': 'android',
          'app_version': info?.version ?? '',
          'build': info?.buildNumber ?? '',
          'os_version': _osVersion(),
          'device_model': '',
          'interval_seconds': intervalSeconds,
          'listening_seconds': listening,
          'foreground': foreground,
          'playing': playing,
        },
        options: Options(
          sendTimeout: requestTimeout,
          receiveTimeout: requestTimeout,
        ),
      );
      // 只有服务端确认收到才扣减，失败则留到下次
      _pendingListening -= listening;
      if (_pendingListening < 0) _pendingListening = 0;
    } catch (_) {
      // 上报失败：本次覆盖的时长会随下次心跳（≤ 150 s）补报，超过部分不计
    } finally {
      _inFlight = null;
    }
  }

  Future<PackageInfo?> _loadPackageInfo() async {
    if (_packageInfo != null) return _packageInfo;
    try {
      return _packageInfo = await PackageInfo.fromPlatform();
    } catch (_) {
      return null;
    }
  }

  /// `Platform.operatingSystemVersion` 形如
  /// "Linux localhost 5.15.86 #1 SMP ... android13-..."，去掉控制字符并截断。
  static String _osVersion() {
    if (!Platform.isAndroid) return Platform.operatingSystem;
    final raw = Platform.operatingSystemVersion
        .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return raw.length > 64 ? raw.substring(0, 64) : raw;
  }

  String _loadOrCreateInstallId() {
    final saved = _prefs.getString(installIdKey);
    if (saved != null && RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(saved)) {
      return saved;
    }
    final random = Random.secure();
    final generated = List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    unawaited(_prefs.setString(installIdKey, generated));
    return generated;
  }
}
