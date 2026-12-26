import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_js/flutter_js.dart';
import 'package:pointycastle/export.dart';

import '../../data/models/models.dart';
import 'js_bootstrap.dart';
import 'plugin_models.dart';

/// 工作协议：主 isolate → worker
const String kMsgEval = 'eval';
const String kMsgDispose = 'dispose';

/// 工作协议：worker → 主 isolate
const String kMsgReady = 'ready';
const String kMsgResult = 'result';
const String kMsgFatal = 'fatal';
const String kMsgLog = 'log';

/// QuickJS 宿主的工作 isolate 入口（必须为顶层函数）。
///
/// 每个 isolate 持有一个 `QuickJsRuntime2`：所有 JS 求值与桥接回调都在本 isolate 串行执行；
/// Promise 任务由 20ms 泵驱动；HTTP 走 dio（8s 连接 / 12s 读取，同 iOS）。
///
/// spawn 参数：`[SendPort, Map(kind, script, name, version, appVersion,
/// connectTimeoutMs, receiveTimeoutMs, builtinModules)]`。
Future<void> pluginIsolateMain(List init) async {
  final SendPort parent = init[0] as SendPort;
  final Map params = init[1] as Map;
  final receive = ReceivePort();
  final worker = _PluginWorker(
    parent: parent,
    kind: params['kind'] as String,
    script: params['script'] as String,
    name: (params['name'] as String?) ?? '',
    version: (params['version'] as String?) ?? '',
    appVersion: (params['appVersion'] as String?) ?? '1.0.0',
    connectTimeoutMs: (params['connectTimeoutMs'] as int?) ?? 8000,
    receiveTimeoutMs: (params['receiveTimeoutMs'] as int?) ?? 12000,
    builtinModules: Map<String, String>.from(
      params['builtinModules'] as Map? ?? const {},
    ),
  );
  Map<String, dynamic>? meta;
  try {
    meta = await worker.boot();
  } catch (error, stack) {
    parent.send([kMsgFatal, describePluginError(error), '$stack']);
    receive.close();
    return;
  }
  parent.send([kMsgReady, receive.sendPort, meta]);
  await for (final message in receive) {
    final list = message as List;
    switch (list[0]) {
      case kMsgEval:
        unawaited(
          worker.handleEval(
            list[1] as int,
            list[2] as String,
            (list[3] as int?) ?? 8000,
          ),
        );
      case kMsgDispose:
        await worker.dispose();
        receive.close();
        return;
    }
  }
}

/// 统一的错误文案（去掉 `Exception:` 前缀）。
String describePluginError(Object? error) {
  if (error is PluginException) return error.message;
  final text = error.toString();
  return text.replaceFirst(RegExp(r'^(Exception|Error):\s*'), '');
}

class _PluginWorker {
  _PluginWorker({
    required this.parent,
    required this.kind,
    required this.script,
    required this.name,
    required this.version,
    required this.appVersion,
    required this.connectTimeoutMs,
    required this.receiveTimeoutMs,
    required this.builtinModules,
  });

  final SendPort parent;
  final String kind;
  final String script;
  final String name;
  final String version;
  final String appVersion;
  final int connectTimeoutMs;
  final int receiveTimeoutMs;
  final Map<String, String> builtinModules;

  late final QuickJsRuntime2 _rt;
  late final Dio _dio;
  final Map<String, Timer> _timers = {};
  final Map<String, Timer> _intervals = {};
  Timer? _pumpTimer;
  bool _disposed = false;

  /// 启动运行时并求值脚本；MusicFree 插件返回编译元数据，其它返回 null。
  Future<Map<String, dynamic>?> boot() async {
    _dio = Dio(
      BaseOptions(
        connectTimeout: Duration(milliseconds: connectTimeoutMs),
        receiveTimeout: Duration(milliseconds: receiveTimeoutMs),
        sendTimeout: const Duration(seconds: 12),
        followRedirects: true,
        maxRedirects: 5,
        responseType: ResponseType.bytes,
        validateStatus: (status) =>
            status != null && status >= 200 && status < 400,
      ),
    );
    _rt = QuickJsRuntime2();
    _installChannels();
    _installNativeFunctions();

    // 求值顺序与 iOS 一致：全局补齐 → 兼容层 → lx 对象 → 脚本（MusicFree 先装 require 库再编译）
    _evaluateOrThrow(lxRuntimePreludeJs);
    _evaluateOrThrow(hostCompatJs);
    _evaluateOrThrow(
      hostObjectJs
          .replaceFirst(
            '__EVENT_NAMES__',
            jsonEncode(const {
              'request': 'request',
              'inited': 'inited',
              'updateAlert': 'updateAlert',
            }),
          )
          .replaceFirst('__VERSION__', jsonEncode(appVersion))
          .replaceFirst(
            '__SCRIPT_INFO__',
            jsonEncode({'name': name, 'version': version, 'rawScript': script}),
          ),
    );
    if (kind == PluginKind.musicfree.storageValue) {
      _evaluateOrThrow(musicFreeBootstrapJs);
      _installBuiltinModules();
      final meta = await callJson(
        musicFreeCompileExpression(jsonEncode(script)),
        const Duration(seconds: 20),
      );
      if (meta is! Map || jsonText(meta['platform']).isEmpty) {
        throw const PluginException(
          PluginErrorKind.invalidPlugin,
          'MusicFree 插件没有有效的 platform',
        );
      }
      return Map<String, dynamic>.from(meta);
    }
    _evaluateOrThrow(script);
    _evaluateOrThrow(lxRuntimePostludeJs);
    return null;
  }

  void _evaluateOrThrow(String code) {
    final result = _rt.evaluate(code);
    if (result.isError) {
      throw PluginException(
        PluginErrorKind.script,
        _jsErrorText(result.rawResult),
      );
    }
  }

  /// 定时器回调里的求值异常不能抛出（否则 isolate 会被判定崩溃），只记录。
  void _evaluateQuietly(String code) {
    final result = _rt.evaluate(code);
    if (result.isError) {
      parent.send([
        kMsgLog,
        'debug',
        '定时器回调异常：${_jsErrorText(result.rawResult)}',
      ]);
    }
  }

  void _installBuiltinModules() {
    final installed = <String>[];
    final loadedGlobals = <String>{};
    for (final module in kJsBuiltinModules) {
      if (loadedGlobals.contains(module.globalName)) continue;
      final source = builtinModules[module.name];
      if (source == null || source.isEmpty) continue;
      loadedGlobals.add(module.globalName);
      _evaluateOrThrow(jsBuiltinModuleWrapper(module, source));
      installed.add(module.name);
    }
    // 常见别名也计入 require 白名单
    for (final alias in kJsBuiltinModuleNames) {
      if (!installed.contains(alias)) installed.add(alias);
    }
    _evaluateOrThrow('globalThis.__builtinModules = ${jsonEncode(installed)};');
  }

  /// 替换 flutter_js 默认的 console / setTimeout 通道实现，并注册定时器与事件通道。
  void _installChannels() {
    final channels =
        JavascriptRuntime.channelFunctionsRegistered[_rt.getEngineInstanceId()];
    if (channels == null) return;
    channels['ConsoleLog'] = (dynamic args) {
      try {
        final list = (args is List) ? List<dynamic>.from(args) : const [];
        if (list.isEmpty) return null;
        final level = list.removeAt(0).toString();
        final text = list
            .map(
              (item) =>
                  (item is Map || item is List) ? jsonEncode(item) : '$item',
            )
            .join(' ');
        if (level == 'error' || level == 'warn' || level == 'info') {
          parent.send([
            kMsgLog,
            level,
            text.length > 300 ? '${text.substring(0, 300)}…' : text,
          ]);
        }
      } catch (_) {
        // 日志格式异常忽略
      }
      return null;
    };
    channels['SetTimeout'] = (dynamic args) {
      final map = args is Map ? args : const {};
      final idx = map['timeoutIndex']?.toString() ?? '';
      final timeout = (map['timeout'] as num?)?.toInt() ?? 0;
      if (idx.isEmpty) return null;
      _timers.remove(idx)?.cancel();
      _timers[idx] = Timer(Duration(milliseconds: timeout.clamp(0, 60000)), () {
        _timers.remove(idx);
        if (_disposed) return;
        final key = jsonEncode(idx);
        _evaluateQuietly(
          'if (__NATIVE_FLUTTER_JS__setTimeoutCallbacks[$key]) { '
          '__NATIVE_FLUTTER_JS__setTimeoutCallbacks[$key].call(); '
          'delete __NATIVE_FLUTTER_JS__setTimeoutCallbacks[$key]; } 1',
        );
        _pump();
      });
      return null;
    };
    channels['SetInterval'] = (dynamic args) {
      final map = args is Map ? args : const {};
      final idx = map['timeoutIndex']?.toString() ?? '';
      final interval = (map['timeout'] as num?)?.toInt() ?? 0;
      if (idx.isEmpty) return null;
      _intervals.remove(idx)?.cancel();
      final key = jsonEncode(idx);
      _intervals[idx] = Timer.periodic(
        Duration(milliseconds: interval.clamp(50, 60000)),
        (_) {
          if (_disposed) return;
          final result = _rt.evaluate(
            '(function(){ var fn = __glassIntervals[$key]; if (typeof fn !== "function") return false; fn(); return true; })()',
          );
          if (result.isError || result.stringResult != 'true') {
            _intervals.remove(idx)?.cancel();
          }
          _pump();
        },
      );
      return null;
    };
    channels['GlassEvent'] = (dynamic args) {
      final map = args is Map ? args : const {};
      final sources = map['sources'];
      final names = sources is List ? sources.map((e) => '$e').join(',') : '';
      parent.send([
        kMsgLog,
        'debug',
        '第三方脚本初始化：${map['event'] ?? ''}${names.isEmpty ? '' : ' sources=$names'}',
      ]);
      return null;
    };
  }

  /// 把 Dart 原生函数挂到 JS 全局（flutter_js：Dart 函数返回 Future 会被转成 Promise）。
  void _installNativeFunctions() {
    final setToGlobalObject = _rt.localContext.remove('setToGlobalObject');
    if (setToGlobalObject is! JSInvokable) {
      throw const PluginException(
        PluginErrorKind.isolateCrash,
        'QuickJS 初始化失败',
      );
    }
    setToGlobalObject.invoke([
      kGlassHttp,
      (String url, String optionsJson) => _http(url, optionsJson),
    ]);
    setToGlobalObject.invoke([kGlassMd5, (String text) => _md5(text)]);
    setToGlobalObject.invoke([
      kGlassAesEncrypt,
      (String data, String mode, String key, String iv) =>
          _aesEncrypt(data, mode, key, iv),
    ]);
    setToGlobalObject.invoke([
      kGlassBufferFrom,
      (String text, String encoding) => _bufferFrom(text, encoding),
    ]);
    setToGlobalObject.invoke([
      kGlassBufferToString,
      (String bufferJson, String encoding) =>
          _bufferToString(bufferJson, encoding),
    ]);
    setToGlobalObject.free();
  }

  // MARK: - 调用

  Future<void> handleEval(
    int requestId,
    String expression,
    int timeoutMs,
  ) async {
    try {
      final value = await callJson(
        expression,
        Duration(milliseconds: timeoutMs),
      );
      parent.send([kMsgResult, requestId, true, jsonEncode(value)]);
    } on PluginException catch (error) {
      parent.send([
        kMsgResult,
        requestId,
        false,
        error.kind.name,
        error.detail,
      ]);
    } catch (error, stack) {
      parent.send([
        kMsgResult,
        requestId,
        false,
        PluginErrorKind.script.name,
        describePluginError(error),
      ]);
      parent.send([kMsgLog, 'debug', '$stack']);
    }
  }

  /// 对表达式求值（Promise 结果会等待），返回 JSON 可表达的值。
  Future<dynamic> callJson(String expression, Duration timeout) async {
    final result = _rt.evaluate(callJsonExpression(expression));
    if (result.isError) {
      throw PluginException(
        PluginErrorKind.script,
        _jsErrorText(result.rawResult),
      );
    }
    dynamic raw = result.rawResult;
    if (raw is Future) {
      _startPump();
      try {
        raw = await raw.timeout(timeout);
      } on TimeoutException {
        throw const PluginException(PluginErrorKind.timeout);
      } finally {
        _stopPump();
      }
    }
    if (raw is JSError) {
      throw PluginException(PluginErrorKind.script, raw.message);
    }
    if (raw is String) return jsonDecode(raw);
    return raw;
  }

  void _startPump() {
    _pumpTimer ??= Timer.periodic(
      const Duration(milliseconds: 20),
      (_) => _pump(),
    );
  }

  void _stopPump() {
    _pumpTimer?.cancel();
    _pumpTimer = null;
  }

  void _pump() {
    if (_disposed) return;
    try {
      _rt.executePendingJob();
    } catch (_) {
      // 单个 pending job 异常由 QuickJS 内部记录，不影响宿主
    }
  }

  // MARK: - 原生桥

  Future<String> _http(String url, String optionsJson) async {
    Map options = const {};
    try {
      final decoded = jsonDecode(optionsJson);
      if (decoded is Map) options = decoded;
    } catch (_) {}
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) {
      return jsonEncode({'__error': true, 'message': 'Invalid URL'});
    }
    final method = (options['method']?.toString() ?? 'GET').toUpperCase();
    final rawHeaders = options['headers'];
    final headers = <String, String>{};
    if (rawHeaders is Map) {
      rawHeaders.forEach((key, value) {
        if (value == null) return;
        headers['$key'] = (value is Map || value is List)
            ? jsonEncode(value)
            : '$value';
      });
    }
    headers.putIfAbsent('User-Agent', () => 'lx-music');
    final timeout = (options['timeout'] as num?)?.toDouble() ?? 0;
    final perRequest = timeout > 0
        ? Duration(milliseconds: timeout.round())
        : null;
    final bodyText = options['body'] as String?;
    final bodyEncoding = options['bodyEncoding'] as String?;
    final responseType = (options['responseType'] ?? '')
        .toString()
        .toLowerCase();
    dynamic data;
    if (bodyText != null) {
      if (bodyEncoding == 'base64') {
        data = _bytesFrom(bodyText, 'base64');
        headers.putIfAbsent('Content-Type', () => 'application/octet-stream');
      } else if (bodyEncoding == 'json') {
        data = bodyText;
        headers.putIfAbsent('Content-Type', () => 'application/json');
      } else {
        data = bodyText;
      }
    }
    try {
      final response = await _dio.requestUri<Uint8List>(
        uri,
        data: data,
        options: Options(
          method: method,
          headers: headers,
          sendTimeout: perRequest ?? const Duration(seconds: 12),
          receiveTimeout:
              perRequest ?? Duration(milliseconds: receiveTimeoutMs),
          responseType: ResponseType.bytes,
          followRedirects: options['followRedirects'] != false,
        ),
      );
      final bytes = response.data ?? Uint8List(0);
      final text = _decodeText(bytes);
      dynamic body = text;
      if (responseType != 'text') {
        try {
          body = jsonDecode(text);
        } catch (_) {
          body = text;
        }
      }
      final responseHeaders = <String, String>{};
      response.headers.forEach(
        (key, value) => responseHeaders[key] = value.join(', '),
      );
      return jsonEncode({
        'statusCode': response.statusCode ?? 0,
        'headers': responseHeaders,
        'body': body,
        'bodyText': text,
        'ok':
            (response.statusCode ?? 0) >= 200 &&
            (response.statusCode ?? 0) < 300,
      });
    } on DioException catch (error) {
      return jsonEncode({
        '__error': true,
        'message': _dioMessage(error),
        'statusCode': error.response?.statusCode ?? 0,
      });
    } catch (error) {
      return jsonEncode({
        '__error': true,
        'message': describePluginError(error),
      });
    }
  }

  static String _decodeText(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return latin1.decode(bytes);
    }
  }

  static String _dioMessage(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return '连接超时';
      case DioExceptionType.sendTimeout:
        return '请求超时';
      case DioExceptionType.receiveTimeout:
        return '响应超时';
      case DioExceptionType.badResponse:
        return 'HTTP ${error.response?.statusCode ?? -1}';
      case DioExceptionType.cancel:
        return '请求已取消';
      case DioExceptionType.connectionError:
        return '网络连接失败';
      case DioExceptionType.badCertificate:
        return '证书校验失败';
      case DioExceptionType.transformTimeout:
        return '转换超时';
      case DioExceptionType.unknown:
        break;
    }
    return describePluginError(error.error ?? error);
  }

  static String _md5(String text) {
    final digest = MD5Digest().process(Uint8List.fromList(utf8.encode(text)));
    return digest.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  static Map<String, dynamic> _bufferDictionary(Uint8List data) => {
    '__glassBuffer': true,
    'base64': base64Encode(data),
    'hex': data.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(),
    'text': _decodeText(data),
  };

  static Uint8List _bytesFrom(String text, String encoding) {
    switch (encoding.trim().toLowerCase()) {
      case 'base64':
        return _base64DecodeLenient(text);
      case 'hex':
        var value = text
            .replaceAll('0x', '')
            .replaceAll(' ', '')
            .replaceAll('\n', '')
            .replaceAll('\r', '');
        if (value.length.isOdd) value = '0$value';
        final result = BytesBuilder();
        for (var i = 0; i + 1 < value.length; i += 2) {
          final byte = int.tryParse(value.substring(i, i + 2), radix: 16);
          if (byte != null) result.addByte(byte);
        }
        return result.toBytes();
      default:
        return Uint8List.fromList(utf8.encode(text));
    }
  }

  static Uint8List _base64DecodeLenient(String text) {
    var value = text.replaceAll(RegExp(r'\s+'), '');
    final remainder = value.length % 4;
    if (remainder == 2) {
      value += '==';
    } else if (remainder == 3) {
      value += '=';
    } else if (remainder == 1) {
      value = value.substring(0, value.length - 1);
    }
    try {
      return base64Decode(value);
    } catch (_) {
      return Uint8List(0);
    }
  }

  static Map<String, dynamic> _bufferFrom(String text, String encoding) =>
      _bufferDictionary(_bytesFrom(text, encoding));

  static Uint8List _bytesFromBufferJson(String bufferJson) {
    final decoded = jsonDecodeOrNull(bufferJson);
    if (decoded is Map) {
      final base64 = decoded['base64'];
      if (base64 is String && base64.isNotEmpty) {
        return _bytesFrom(base64, 'base64');
      }
      final hex = decoded['hex'];
      if (hex is String && hex.isNotEmpty) return _bytesFrom(hex, 'hex');
      final text = decoded['text'];
      if (text is String) return Uint8List.fromList(utf8.encode(text));
      return Uint8List(0);
    }
    if (decoded is String) return Uint8List.fromList(utf8.encode(decoded));
    return Uint8List.fromList(utf8.encode(bufferJson));
  }

  static String _bufferToString(String bufferJson, String encoding) {
    final data = _bytesFromBufferJson(bufferJson);
    switch (encoding.trim().toLowerCase()) {
      case 'base64':
        return base64Encode(data);
      case 'hex':
        return data
            .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
            .join();
      default:
        return _decodeText(data);
    }
  }

  /// AES-128 加密（PKCS7），key / iv 按 iOS 规范化到 16 字节（截断或补 0）。
  static Map<String, dynamic> _aesEncrypt(
    String data,
    String mode,
    String key,
    String iv,
  ) {
    try {
      final input = Uint8List.fromList(utf8.encode(data));
      final keyData = _normalizeAesKey(utf8.encode(key));
      final ivData = _normalizeAesKey(utf8.encode(iv));
      final usesEcb = mode.toLowerCase().contains('ecb');
      final cipher = PaddedBlockCipherImpl(
        PKCS7Padding(),
        usesEcb ? ECBBlockCipher(AESEngine()) : CBCBlockCipher(AESEngine()),
      );
      cipher.init(
        true,
        PaddedBlockCipherParameters(
          usesEcb
              ? KeyParameter(keyData)
              : ParametersWithIV<KeyParameter>(KeyParameter(keyData), ivData),
          null,
        ),
      );
      return _bufferDictionary(cipher.process(input));
    } catch (_) {
      return _bufferDictionary(Uint8List(0));
    }
  }

  static Uint8List _normalizeAesKey(List<int> bytes) {
    const size = 16;
    if (bytes.length == size) return Uint8List.fromList(bytes);
    if (bytes.length > size) return Uint8List.fromList(bytes.sublist(0, size));
    return Uint8List.fromList([
      ...bytes,
      ...List.filled(size - bytes.length, 0),
    ]);
  }

  static String _jsErrorText(dynamic raw) {
    if (raw is JSError) return raw.message;
    return raw?.toString() ?? 'unknown error';
  }

  Future<void> dispose() async {
    _disposed = true;
    _stopPump();
    for (final timer in _timers.values) {
      timer.cancel();
    }
    for (final timer in _intervals.values) {
      timer.cancel();
    }
    _timers.clear();
    _intervals.clear();
    _dio.close(force: true);
    try {
      _rt.dispose();
    } catch (_) {
      // 引用泄漏异常不影响关闭
    }
  }
}
