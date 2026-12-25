/// 网络 / 平台接口错误的统一异常。消息是给 UI 展示的中文文本。
class ApiException implements Exception {
  ApiException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message.isEmpty ? '网络请求失败' : message;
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
