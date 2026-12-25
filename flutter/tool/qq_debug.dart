import 'dart:convert';

import 'package:dio/dio.dart';

Future<void> main() async {
  final dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
  ));
  final payload = {
    'comm': {'ct': 19, 'cv': 1859, 'uin': '0', 'format': 'json'},
    'req_1': {
      'module': 'music.search.SearchCgiService',
      'method': 'DoSearchForQQMusicDesktop',
      'param': {
        'query': '周杰伦',
        'num_per_page': 3,
        'page_num': 1,
        'search_type': 0,
        'grp': 1,
      },
    },
  };
  for (final entry in <String, Future<Response<dynamic>> Function()>{
    'musicu POST': () => dio.post(
          'https://u.y.qq.com/cgi-bin/musicu.fcg',
          data: jsonEncode(payload),
          options: Options(
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0 (compatible; MSIE 9.0; Windows NT 6.1; WOW64; Trident/5.0)',
              'Referer': 'https://y.qq.com/',
            },
            responseType: ResponseType.plain,
            validateStatus: (_) => true,
          ),
        ),
    'client search': () => dio.get(
          'https://c.y.qq.com/soso/fcgi-bin/search_for_qq_cp',
          queryParameters: {
            'format': 'json',
            'w': '周杰伦',
            'n': '3',
            'p': '1',
            't': '0',
          },
          options: Options(
            headers: {
              'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 QQMusic/9.0.5',
              'Referer': 'https://y.qq.com/portal/player.html',
              'Cookie': 'uin=0; qqmusic_fromtag=66',
            },
            responseType: ResponseType.plain,
            validateStatus: (_) => true,
          ),
        ),
  }.entries) {
    try {
      final response = await entry.value();
      print('${entry.key}: status=${response.statusCode} body=${response.data.toString().substring(0, response.data.toString().length.clamp(0, 300))}');
    } catch (e) {
      print('${entry.key} error: $e');
    }
  }
}
