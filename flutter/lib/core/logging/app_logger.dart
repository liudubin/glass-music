import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 日志级别（对应 iOS `GlassLogLevel`）。
enum AppLogLevel {
  debug('DEBUG'),
  info('INFO'),
  warn('WARN'),
  error('ERROR');

  const AppLogLevel(this.label);

  /// 落盘 / 拷贝文本里使用的级别标签（与 iOS 一致：`DEBUG` / `INFO` / `WARN` / `ERROR`）。
  final String label;
}

String _two(int value, [int width = 2]) => value.toString().padLeft(width, '0');

/// 日志时间戳：`yyyy-MM-dd HH:mm:ss.SSS`（对应 iOS `GlassLogger.dateString`）。
String formatAppLogTimestamp(DateTime time) {
  return '${time.year.toString().padLeft(4, '0')}-${_two(time.month)}-${_two(time.day)} '
      '${_two(time.hour)}:${_two(time.minute)}:${_two(time.second)}.'
      '${_two(time.millisecond, 3)}';
}

/// 导出文件名用的时间戳：`yyyyMMdd-HHmmss`。
String formatAppLogFileStamp(DateTime time) {
  return '${time.year.toString().padLeft(4, '0')}${_two(time.month)}${_two(time.day)}'
      '-${_two(time.hour)}${_two(time.minute)}${_two(time.second)}';
}

String _joinPath(String directory, String name) =>
    '$directory${Platform.pathSeparator}$name';

/// 单条日志（对应 iOS `GlassLogEntry`）。
@immutable
class AppLogEntry {
  const AppLogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
  });

  final DateTime timestamp;
  final AppLogLevel level;

  /// 来源标签（页面 / 模块名），可为空。
  final String tag;
  final String message;

  String get timestampText => formatAppLogTimestamp(timestamp);

  /// 一行文本：`[yyyy-MM-dd HH:mm:ss.SSS] [LEVEL] [tag] message`。
  String get line {
    final buffer = StringBuffer()
      ..write('[')
      ..write(timestampText)
      ..write('] [')
      ..write(level.label)
      ..write(']');
    if (tag.isNotEmpty) {
      buffer
        ..write(' [')
        ..write(tag)
        ..write(']');
    }
    buffer
      ..write(' ')
      ..write(message);
    return buffer.toString();
  }
}

/// 日志中心（移植 iOS `GlassLogger`）：
///
/// - 内存环形缓存（默认 1500 条，日志页读取，最新在末尾）；
/// - 批量追加写入 `<应用支持目录>/logs/app.log`，超过 [maxFileBytes]（默认 512 KB）
///   后轮转到 `app.log.1`；
/// - 默认只记录 `info` 及以上，`debug` 在入口处直接丢弃（分配成本最低）；
/// - 写盘异步合批（microtask 级批次，不创建定时器），文件 IO 失败不影响调用方；
/// - 仅面向单 isolate：内存追加同步完成，`ChangeNotifier` 通知监听者（日志页）。
class AppLogger extends ChangeNotifier {
  AppLogger({
    Directory? logDirectory,
    this.maxEntries = 1500,
    this.maxFileBytes = 512 * 1024,
    this.minimumLevel = AppLogLevel.info,
    DateTime Function()? now,
  }) : _injectedDirectory = logDirectory,
       _now = now ?? DateTime.now;

  static AppLogger _instance = AppLogger();

  /// 全局单例（[AppLog] 静态入口使用它）。
  static AppLogger get instance => _instance;

  /// 仅测试：替换全局实例（例如注入临时目录，避免 widget 测试里等待 path_provider）。
  @visibleForTesting
  static set instance(AppLogger logger) => _instance = logger;

  static const String fileName = 'app.log';
  static const String rotatedFileName = 'app.log.1';
  static const String directoryName = 'logs';

  /// 环缓上限。
  final int maxEntries;

  /// 单个日志文件的大小上限，超过后轮转到 `app.log.1`。
  final int maxFileBytes;

  final Directory? _injectedDirectory;
  final DateTime Function() _now;

  /// 低于该级别的日志不会进入缓存，也不会写盘。`debug` 默认关闭。
  AppLogLevel minimumLevel;

  final ListQueue<AppLogEntry> _entries = ListQueue<AppLogEntry>();

  /// 当前日志（时间正序的快照）。
  List<AppLogEntry> get entries => List<AppLogEntry>.unmodifiable(_entries);

  /// 全部日志文本（按时间正序，行间 `\n`），复制 / 导出用。
  String get fullText => _entries.map((entry) => entry.line).join('\n');

  // MARK: - 记录

  /// 记录一条日志。低于 [minimumLevel] 的级别直接返回，不分配对象。
  void log(AppLogLevel level, String tag, String message) {
    if (level.index < minimumLevel.index) return;
    final entry = AppLogEntry(
      timestamp: _now(),
      level: level,
      tag: tag,
      message: message,
    );
    _entries.addLast(entry);
    while (_entries.length > maxEntries) {
      _entries.removeFirst();
    }
    _pending
      ..write(entry.line)
      ..write('\n');
    _scheduleDrain();
    notifyListeners();
  }

  void d(String tag, String message) => log(AppLogLevel.debug, tag, message);

  void i(String tag, String message) => log(AppLogLevel.info, tag, message);

  void w(String tag, String message) => log(AppLogLevel.warn, tag, message);

  /// 错误日志；[error] / [stackTrace] 会另起一行附在消息后。
  void e(String tag, String message, {Object? error, StackTrace? stackTrace}) {
    final buffer = StringBuffer(message);
    if (error != null) {
      buffer
        ..write('\n')
        ..write(error);
    }
    if (stackTrace != null) {
      buffer
        ..write('\n')
        ..write(stackTrace);
    }
    log(AppLogLevel.error, tag, buffer.toString());
  }

  // MARK: - 清空 / 导出

  /// 清空内存日志与日志文件（`app.log` / `app.log.1`）。与写盘串行，清空后不会
  /// 被正在进行的旧写入重新生成。
  Future<void> clear() async {
    _pending.clear();
    _entries.clear();
    notifyListeners();
    final directory = _directory();
    _writeQueue = _writeQueue.then((_) async {
      final dir = await directory;
      if (dir == null) return;
      for (final name in const [fileName, rotatedFileName]) {
        try {
          final file = File(_joinPath(dir.path, name));
          if (await file.exists()) await file.delete();
        } catch (_) {
          // 删除失败不影响清空内存日志
        }
      }
    });
    await _writeQueue;
  }

  /// 把当前内存日志写入 [directory]，文件名为
  /// `glass-music-log-<yyyyMMdd-HHmmss>.log`；返回写出的文件。
  Future<File> exportTo(Directory directory, {DateTime? now}) async {
    await flush();
    final stamp = formatAppLogFileStamp(now ?? _now());
    final file = File(_joinPath(directory.path, 'glass-music-log-$stamp.log'));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    // 写入失败时把异常交给调用方处理（导出页会退回复制文本）
    await file.writeAsString(fullText, flush: true);
    return file;
  }

  // MARK: - 文件持久化

  Future<Directory?>? _directoryFuture;
  final StringBuffer _pending = StringBuffer();
  bool _drainScheduled = false;
  Future<void> _writeQueue = Future<void>.value();

  /// 解析 `<应用支持目录>/logs`；失败（例如插件尚未就绪 / 测试环境）时返回 null，
  /// 下次写盘会重试。
  Future<Directory?> _directory() async {
    if (_injectedDirectory != null) return _injectedDirectory;
    final existing = _directoryFuture;
    if (existing != null) return existing;
    final future = _lookupDirectory();
    _directoryFuture = future;
    final resolved = await future;
    if (resolved == null && identical(_directoryFuture, future)) {
      _directoryFuture = null;
    }
    return resolved;
  }

  Future<Directory?> _lookupDirectory() async {
    try {
      final support = await getApplicationSupportDirectory();
      return Directory(_joinPath(support.path, directoryName));
    } catch (_) {
      return null;
    }
  }

  void _scheduleDrain() {
    if (_drainScheduled) return;
    _drainScheduled = true;
    scheduleMicrotask(_drain);
  }

  /// 把当前批量文本交给串行写盘队列（同步取走待写内容）。
  void _drain() {
    _drainScheduled = false;
    if (_pending.isEmpty) return;
    final payload = _pending.toString();
    _pending.clear();
    _writeQueue = _writeQueue.then((_) => _append(payload));
  }

  Future<void> _append(String payload) async {
    final dir = await _directory();
    if (dir == null) return;
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final file = File(_joinPath(dir.path, fileName));
      if (await file.exists() && await file.length() > maxFileBytes) {
        final rotated = File(_joinPath(dir.path, rotatedFileName));
        if (await rotated.exists()) await rotated.delete();
        await file.rename(rotated.path);
      }
      await file.writeAsString(payload, mode: FileMode.append);
    } catch (_) {
      // 日志写盘失败不应影响业务
    }
  }

  /// 立即把内存里待写的日志刷到磁盘（导出 / 退出前用）。
  Future<void> flush() async {
    _drain();
    await _writeQueue;
  }
}

/// 全局日志入口：`AppLog.i('Tag', 'message')`、`AppLog.e('Tag', 'message', error: e, stackTrace: s)`。
///
/// 静态门面而不是顶层变量，避免非 lowerCamelCase 的全局变量命名。
abstract final class AppLog {
  const AppLog._();

  /// 全局日志实例（需要监听 / 注入时使用）。
  static AppLogger get logger => AppLogger.instance;

  static AppLogLevel get minimumLevel => logger.minimumLevel;

  static set minimumLevel(AppLogLevel level) => logger.minimumLevel = level;

  static List<AppLogEntry> get entries => logger.entries;

  static String get fullText => logger.fullText;

  static void d(String tag, String message) => logger.d(tag, message);

  static void i(String tag, String message) => logger.i(tag, message);

  static void w(String tag, String message) => logger.w(tag, message);

  static void e(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) => logger.e(tag, message, error: error, stackTrace: stackTrace);

  static Future<void> flush() => logger.flush();

  static Future<void> clear() => logger.clear();

  static Future<File> exportTo(Directory directory, {DateTime? now}) =>
      logger.exportTo(directory, now: now);
}

bool _globalErrorHandlersInstalled = false;

/// 安装全局错误捕获：`FlutterError.onError` 与 `PlatformDispatcher.onError` 写入 [AppLog]。
///
/// 在 `main()`（`runApp` 之前或之后）调用一次即可。只记录、不吞掉 Flutter 原有处理：
/// Flutter 错误照常交给之前的处理器（debug 红屏 / release 上报逻辑保持原样）；
/// 平台未捕获异常若之前没有处理器则返回 `true`（标记为已处理，避免崩溃）。
/// 重复调用会被忽略。
void installGlobalErrorHandlers({AppLogger? logger}) {
  if (_globalErrorHandlersInstalled) return;
  _globalErrorHandlersInstalled = true;
  final log = logger ?? AppLogger.instance;

  final previousFlutterOnError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    try {
      log.e(
        'FlutterError',
        details.exceptionAsString(),
        error: details.exception,
        stackTrace: details.stack,
      );
    } catch (_) {
      // 日志本身失败不能影响错误上报
    }
    previousFlutterOnError?.call(details);
  };

  final previousPlatformOnError = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    try {
      log.e('PlatformDispatcher', '$error', error: error, stackTrace: stack);
    } catch (_) {
      // 同上
    }
    if (previousPlatformOnError != null) {
      return previousPlatformOnError(error, stack);
    }
    return true;
  };
}
