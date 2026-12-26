// 网络 / 平台接口错误的统一异常。消息是给 UI 展示的中文文本。
import '../models/models.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.code});

  /// 需要登录（平台返回未登录 / Cookie 失效）时使用的 code；与 HTTP 401 对齐。
  static const int unauthorizedCode = 401;

  final String message;
  final int? code;

  /// 需要登录：UI 应引导登录而不是展示原始错误。
  bool get isUnauthorized => code == unauthorizedCode;

  @override
  String toString() => message.isEmpty ? '网络请求失败' : message;

  /// 未登录 / 登录态失效。云歌单等需要登录的接口在未登录时抛出。
  factory ApiException.unauthorized([String? message]) {
    return ApiException(message ?? '请先登录后再操作', code: unauthorizedCode);
  }
}

ApiException apiErrorFromStatus(int status, [String? detail]) {
  final snippet = (detail ?? '').trim();
  if (status == 401 || status == 403) {
    return ApiException(
      '登录状态可能已失效，请重新登录${snippet.isEmpty ? '' : '（$status）'}',
      code: status,
    );
  }
  return ApiException('服务器响应异常（$status）', code: status);
}

ApiException apiErrorFromDecode([String? snippet]) {
  final text = (snippet ?? '').trim();
  if (text.isEmpty) return ApiException('数据解析失败');
  return ApiException(
    '数据解析失败：${text.length > 80 ? text.substring(0, 80) : text}',
  );
}

/// 从平台接口 JSON（HTTP 200 但业务失败）提取可展示的错误信息：message / msg / code。
String apiMessage(Map<String, dynamic> json, [String fallback = '操作失败']) {
  final message = jsonText(json['message'] ?? json['msg'] ?? json['error']);
  if (message.isNotEmpty) return message;
  final code = jsonInt(json['code'], -1);
  if (code > 0 && code != 200) return '$fallback（$code）';
  return fallback;
}
