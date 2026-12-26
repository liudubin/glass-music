import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/logging/app_logger.dart';

void main() {
  late Directory dir;
  late DateTime now;
  final stamp = DateTime(2026, 12, 26, 19, 4, 29, 123);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('glass_logger_test');
    now = stamp;
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  AppLogger makeLogger({
    int maxEntries = 100,
    int maxFileBytes = 4096,
    AppLogLevel minimumLevel = AppLogLevel.debug,
  }) {
    return AppLogger(
      logDirectory: dir,
      maxEntries: maxEntries,
      maxFileBytes: maxFileBytes,
      minimumLevel: minimumLevel,
      now: () => now,
    );
  }

  String logPath([String name = AppLogger.fileName]) =>
      '${dir.path}${Platform.pathSeparator}$name';

  group('log line formatting', () {
    test('timestamp / file stamp helpers follow iOS formats', () {
      expect(
        formatAppLogTimestamp(DateTime(2026, 1, 2, 3, 4, 5, 6)),
        '2026-01-02 03:04:05.006',
      );
      expect(formatAppLogTimestamp(stamp), '2026-12-26 19:04:29.123');
      expect(formatAppLogFileStamp(stamp), '20261226-190429');
    });

    test('entry line has timestamp, level, tag and message', () {
      final entry = AppLogEntry(
        timestamp: stamp,
        level: AppLogLevel.info,
        tag: '搜索',
        message: '搜索完成',
      );
      expect(entry.line, '[2026-12-26 19:04:29.123] [INFO] [搜索] 搜索完成');
    });

    test('entry line omits the tag bracket when the tag is empty', () {
      final entry = AppLogEntry(
        timestamp: stamp,
        level: AppLogLevel.warn,
        tag: '',
        message: 'bare',
      );
      expect(entry.line, '[2026-12-26 19:04:29.123] [WARN] bare');
    });

    test('level labels match iOS raw values', () {
      expect(AppLogLevel.debug.label, 'DEBUG');
      expect(AppLogLevel.info.label, 'INFO');
      expect(AppLogLevel.warn.label, 'WARN');
      expect(AppLogLevel.error.label, 'ERROR');
    });
  });

  group('ring buffer and level filter', () {
    test('keeps only the newest maxEntries entries', () {
      final logger = makeLogger(maxEntries: 3);
      logger
        ..i('T', 'one')
        ..i('T', 'two')
        ..w('T', 'three')
        ..e('T', 'four');

      expect(logger.entries.map((entry) => entry.message).toList(), [
        'two',
        'three',
        'four',
      ]);
      expect(logger.entries.first.level, AppLogLevel.info);
      expect(logger.entries.last.level, AppLogLevel.error);
      expect(logger.fullText, contains('four'));
      expect(logger.fullText, isNot(contains(' one')));
    });

    test('default minimum level is info: debug is dropped, info+ recorded', () {
      final logger = makeLogger(minimumLevel: AppLogLevel.info);
      logger
        ..d('T', 'debug dropped')
        ..i('T', 'info kept')
        ..w('T', 'warn kept')
        ..e('T', 'error kept');

      expect(logger.entries.map((entry) => entry.message).toList(), [
        'info kept',
        'warn kept',
        'error kept',
      ]);
      expect(logger.minimumLevel, AppLogLevel.info);
    });

    test('raising/lowering minimumLevel takes effect immediately', () {
      final logger = makeLogger();
      logger.minimumLevel = AppLogLevel.warn;
      logger
        ..d('T', 'd')
        ..i('T', 'i')
        ..w('T', 'w');
      expect(logger.entries.map((entry) => entry.message), ['w']);

      logger.minimumLevel = AppLogLevel.debug;
      logger.d('T', 'd2');
      expect(logger.entries.last.message, 'd2');
    });

    test('e() appends error and stack trace on following lines', () {
      final logger = makeLogger();
      logger.e(
        'T',
        'boom',
        error: StateError('bad state'),
        stackTrace: StackTrace.current,
      );
      final message = logger.entries.single.message;
      expect(message.split('\n').first, 'boom');
      expect(message, contains('Bad state: bad state'));
    });

    test('notifies listeners on log and clear', () async {
      final logger = makeLogger();
      var notifications = 0;
      logger.addListener(() => notifications++);
      logger.i('T', 'one');
      expect(notifications, 1);
      await logger.clear();
      expect(notifications, 2);
      expect(logger.entries, isEmpty);
    });
  });

  group('persistence', () {
    test('flush appends entries to <dir>/app.log', () async {
      final logger = makeLogger();
      logger
        ..i('T', 'one')
        ..i('T', 'two');
      await logger.flush();

      final file = File(logPath());
      expect(file.existsSync(), isTrue);
      final lines = file
          .readAsStringSync()
          .split('\n')
          .where((line) => line.isNotEmpty)
          .toList();
      expect(lines, hasLength(2));
      expect(lines[0], '[2026-12-26 19:04:29.123] [INFO] [T] one');
      expect(lines[1], '[2026-12-26 19:04:29.123] [INFO] [T] two');
    });

    test('appends to an existing file instead of truncating', () async {
      final first = makeLogger();
      first.i('T', 'first');
      await first.flush();

      final second = makeLogger();
      second.i('T', 'second');
      await second.flush();

      final text = File(logPath()).readAsStringSync();
      expect(text, contains('first'));
      expect(text, contains('second'));
    });

    test(
      'rotates app.log to app.log.1 once the file exceeds the cap',
      () async {
        final logger = makeLogger(maxFileBytes: 64);
        final oversized = 'x' * 100;
        File(logPath()).writeAsStringSync(oversized);

        logger.i('T', 'after rotation');
        await logger.flush();

        final rotated = File(logPath(AppLogger.rotatedFileName));
        expect(rotated.existsSync(), isTrue);
        expect(rotated.readAsStringSync(), oversized);
        final current = File(logPath()).readAsStringSync();
        expect(current, contains('after rotation'));
        expect(current.length, lessThan(64));
      },
    );

    test('clear empties the buffer and removes both log files', () async {
      final logger = makeLogger();
      logger.i('T', 'one');
      await logger.flush();
      File(logPath(AppLogger.rotatedFileName)).writeAsStringSync('old');

      await logger.clear();

      expect(logger.entries, isEmpty);
      expect(logger.fullText, isEmpty);
      expect(File(logPath()).existsSync(), isFalse);
      expect(File(logPath(AppLogger.rotatedFileName)).existsSync(), isFalse);
    });

    test('clear wins over a queued write (no log file left behind)', () async {
      final logger = makeLogger();
      logger.i('T', 'one');
      // 不等待 flush：直接清空，写盘队列里可能已有待写内容。
      await logger.clear();
      await logger.flush();
      expect(logger.entries, isEmpty);
      final file = File(logPath());
      expect(!file.existsSync() || file.readAsStringSync().isEmpty, isTrue);
    });

    test(
      'exportTo writes glass-music-log-<stamp>.log with full text',
      () async {
        final logger = makeLogger();
        logger
          ..i('T', 'one')
          ..w('T', 'two');
        final exportDir = Directory.systemTemp.createTempSync(
          'glass_log_export',
        );
        addTearDown(() {
          if (exportDir.existsSync()) exportDir.deleteSync(recursive: true);
        });

        final file = await logger.exportTo(
          exportDir,
          now: DateTime(2026, 12, 26, 19, 4, 29),
        );

        expect(file.path, endsWith('glass-music-log-20261226-190429.log'));
        expect(file.readAsStringSync(), logger.fullText);
        expect(file.readAsStringSync(), contains('[WARN] [T] two'));
      },
    );
  });
}
