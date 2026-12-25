// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Glass Music';

  @override
  String get tabDiscover => 'Home';

  @override
  String get tabSearch => 'Search';

  @override
  String get tabLibrary => 'Library';

  @override
  String get tabProfile => 'Me';

  @override
  String get mvpWip => 'This page is under construction in the Android MVP.';

  @override
  String get discoverPlaceholder =>
      'Discover · platform charts, recommendations and daily songs';

  @override
  String get searchPlaceholder =>
      'Search songs and playlists across NetEase, QQ Music and Kugou';

  @override
  String get libraryPlaceholder =>
      'Library · local playlists, favorites and history';

  @override
  String get profilePlaceholder =>
      'Me · accounts, listening stats and settings';
}
