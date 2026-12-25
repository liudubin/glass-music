import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/settings/settings_controller.dart';
import '../api/netease_api.dart';
import '../api/qq_api.dart';
import '../api/kugou_api.dart';

final netEaseApiProvider = Provider<NetEaseApi>((ref) => NetEaseApi());

final qqMusicApiProvider = Provider<QQMusicApi>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final saved = prefs.getString('glass.qqmusic.guid.v1');
  if (saved != null && saved.isNotEmpty) {
    return QQMusicApi(guid: saved);
  }
  final api = QQMusicApi();
  prefs.setString('glass.qqmusic.guid.v1', api.guid);
  return api;
});

final kugouMusicApiProvider = Provider<KugouMusicApi>((ref) => KugouMusicApi());

final secureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

/// 仅暴露给测试 / 调试用的 Dio 覆盖入口。
final dioProvider = Provider<Dio>(
  (ref) => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 30),
    ),
  ),
);
