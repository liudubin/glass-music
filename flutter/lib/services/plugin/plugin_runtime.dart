import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'plugin_isolate.dart';
import 'plugin_models.dart';

/// 脚本宿主元信息（LX `currentScriptInfo` / 版本号）。
class PluginRuntimeMeta {
  const PluginRuntimeMeta({
    required this.name,
    this.version = '',
    this.appVersion = '1.0.0',
  });

  final String name;
  final String version;
  final String appVersion;
}

/// 单个脚本的 JS 宿主（主 isolate 侧）：一个脚本对应一个工作 isolate + 一个 QuickJS 运行时。
///
/// 与 iOS `JSPluginHost` 相同的语义：
/// - 每次调用带超时（默认 8s），超时即 `markStuck`，宿主被丢弃并在下次调用时重建；
/// - isolate 崩溃 / 退出时未完成的调用立即以 [PluginException.isolateCrash] 失败；
/// - 所有结果用 JSON 字符串跨 isolate 传递。
class PluginRuntime {
  PluginRuntime({
    required this.id,
    required this.kind,
    required this.script,
    required this.meta,
    this.builtinModules = const {},
    this.evaluationTimeout = const Duration(seconds: 8),
    this.connectTimeout = const Duration(seconds: 8),
    this.receiveTimeout = const Duration(seconds: 12),
    this.onLog,
  });

  /// 求值超时（脚本顶层代码 / 每次方法调用）。
  static const evaluationTimeoutDefault = Duration(seconds: 8);

  /// 全局统计：无法被 kill 的卡死 isolate 数量（QuickJS 原生中断未接通时的僵尸线程）。
  static int zombieIsolateCount = 0;

  final String id;
  final PluginKind kind;
  final String script;
  final PluginRuntimeMeta meta;
  final Map<String, String> builtinModules;
  final Duration evaluationTimeout;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final void Function(String level, String message)? onLog;

  Isolate? _isolate;
  SendPort? _worker;
  ReceivePort? _control;
  ReceivePort? _exit;
  ReceivePort? _error;
  final Map<int, Completer<dynamic>> _pending = {};
  int _seq = 0;
  bool _stuck = false;
  bool _dead = false;
  bool _disposed = false;
  Future<void>? _booting;
  String? _lastError;
  Timer? _zombieCheck;

  bool get isStuck => _stuck;
  bool get isDead => _dead || _disposed;
  bool get isReady => _worker != null;
  String? get lastError => _lastError;

  /// 脚本启动时返回的元数据（MusicFree：platform / version / srcUrl / supportedSearchType / methods）。
  Map<String, dynamic> get readyMeta => _readyMeta ?? const {};
  Map<String, dynamic>? _readyMeta;

  /// 已加载完成（isolate 启动 + 脚本顶层求值）。
  Future<void> get ready => _booting ??= _boot();

  Future<void> _boot() async {
    if (_dead || _disposed) {
      throw const PluginException(PluginErrorKind.unavailable, '脚本宿主已释放');
    }
    final control = ReceivePort();
    final exit = ReceivePort();
    final error = ReceivePort();
    _control = control;
    _exit = exit;
    _error = error;
    final readyCompleter = Completer<SendPort>();
    control.listen((message) => _onControlMessage(message, readyCompleter));
    exit.listen((_) => _onExit());
    error.listen((message) => _onIsolateError(message));
    try {
      _isolate = await Isolate.spawn(
        pluginIsolateMain,
        [
          control.sendPort,
          {
            'kind': kind.storageValue,
            'script': script,
            'name': meta.name,
            'version': meta.version,
            'appVersion': meta.appVersion,
            'connectTimeoutMs': connectTimeout.inMilliseconds,
            'receiveTimeoutMs': receiveTimeout.inMilliseconds,
            'builtinModules': builtinModules,
          },
        ],
        errorsAreFatal: true,
        onExit: exit.sendPort,
        onError: error.sendPort,
        debugName: 'glass.plugin.$id',
      );
    } catch (errorText) {
      _markDead();
      throw PluginException(PluginErrorKind.isolateCrash, '$errorText');
    }
    final worker = await readyCompleter.future.timeout(
      const Duration(seconds: 25),
      onTimeout: () {
        _markStuck();
        throw const PluginException(PluginErrorKind.timeout);
      },
    );
    _worker = worker;
  }

  void _onControlMessage(dynamic message, Completer<SendPort> readyCompleter) {
    if (message is! List || message.isEmpty) return;
    switch (message[0]) {
      case kMsgReady:
        if (message.length > 2 && message[2] is Map) {
          _readyMeta = Map<String, dynamic>.from(message[2] as Map);
        }
        if (!readyCompleter.isCompleted) {
          readyCompleter.complete(message[1] as SendPort);
        }
      case kMsgFatal:
        _lastError = '${message[1]}';
        if (!readyCompleter.isCompleted) {
          readyCompleter.completeError(
            PluginException(PluginErrorKind.isolateCrash, '${message[1]}'),
          );
        }
        _markDead();
      case kMsgLog:
        if (!_dead && !_disposed) onLog?.call('${message[1]}', '${message[2]}');
      case kMsgResult:
        final completer = _pending.remove(message[1] as int);
        if (completer == null || completer.isCompleted) return;
        if (message[2] == true) {
          try {
            completer.complete(jsonDecode('${message[3]}'));
          } catch (errorText) {
            completer.completeError(
              PluginException(PluginErrorKind.script, '返回格式不正确：$errorText'),
            );
          }
          return;
        }
        final kind = PluginErrorKind.values.firstWhere(
          (value) => value.name == '${message[3]}',
          orElse: () => PluginErrorKind.script,
        );
        completer.completeError(PluginException(kind, '${message[4] ?? ''}'));
    }
  }

  void _onIsolateError(dynamic message) {
    final text = message is List && message.isNotEmpty
        ? '${message.first}'
        : '$message';
    _lastError = text;
    _failPending(PluginException(PluginErrorKind.isolateCrash, text));
    _markDead();
  }

  void _onExit() {
    _failPending(
      const PluginException(PluginErrorKind.isolateCrash, '脚本进程已退出'),
    );
    _markDead();
  }

  void _failPending(PluginException error) {
    final pending = Map<int, Completer<dynamic>>.from(_pending);
    _pending.clear();
    for (final completer in pending.values) {
      if (!completer.isCompleted) completer.completeError(error);
    }
  }

  /// 调用一个返回 Promise 的 JS 表达式，等待 resolve / reject（返回 JSON 解码后的值）。
  Future<dynamic> callJson(String expression, {Duration? timeout}) async {
    final budget = timeout ?? evaluationTimeout;
    await ready;
    if (_dead || _disposed) {
      throw const PluginException(PluginErrorKind.unavailable, '脚本宿主已释放');
    }
    if (_stuck) {
      throw const PluginException(PluginErrorKind.timeout);
    }
    final worker = _worker;
    if (worker == null) {
      throw const PluginException(PluginErrorKind.unavailable, '脚本宿主未就绪');
    }
    final requestId = ++_seq;
    final completer = Completer<dynamic>();
    _pending[requestId] = completer;
    // 工作侧先超时（可干净退出），主侧多留 1.5s 兜底后再强制丢弃
    worker.send([kMsgEval, requestId, expression, budget.inMilliseconds]);
    return completer.future.timeout(
      budget + const Duration(milliseconds: 1500),
      onTimeout: () {
        _pending.remove(requestId);
        _markStuck();
        throw const PluginException(PluginErrorKind.timeout);
      },
    );
  }

  /// 宿主超时：标记丢弃、尝试结束 isolate；下次调用时由管理器重建。
  void _markStuck() {
    if (_dead) return;
    _stuck = true;
    _lastError ??= '脚本执行超时';
    _failPending(const PluginException(PluginErrorKind.timeout));
    _isolate?.kill(priority: Isolate.immediate);
    _zombieCheck?.cancel();
    _zombieCheck = Timer(const Duration(seconds: 3), () {
      // 原生 QuickJS 求值是同步 FFI 调用，若脚本死循环则 kill 无法生效
      if (!_dead) {
        PluginRuntime.zombieIsolateCount += 1;
      }
    });
  }

  void _markDead() {
    if (_dead) return;
    _dead = true;
    _zombieCheck?.cancel();
    _failPending(
      const PluginException(PluginErrorKind.isolateCrash, '脚本宿主已退出'),
    );
    _control?.close();
    _exit?.close();
    _error?.close();
    _control = null;
    _exit = null;
    _error = null;
    _worker = null;
    _isolate = null;
  }

  /// 释放宿主（正常路径）。
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final worker = _worker;
    if (worker != null && !_dead) {
      try {
        worker.send([kMsgDispose]);
      } catch (_) {
        // 通道已关闭
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!_dead) {
      _isolate?.kill(priority: Isolate.immediate);
    }
    _markDead();
  }
}
