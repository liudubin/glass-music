// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Glass Music';

  @override
  String get tabDiscover => '主页';

  @override
  String get tabSearch => '搜索';

  @override
  String get tabLibrary => '音乐库';

  @override
  String get tabProfile => '我的';

  @override
  String get mvpWip => '该页面正在 Android MVP 建设中。';

  @override
  String get discoverPlaceholder => '主页 · 平台榜单、推荐歌单与每日推荐';

  @override
  String get searchPlaceholder => '搜索网易云 / QQ 音乐 / 酷狗的歌曲与歌单';

  @override
  String get libraryPlaceholder => '音乐库 · 本地歌单、收藏与播放历史';

  @override
  String get profilePlaceholder => '我的 · 账号、听歌统计与设置';
}
