import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Glass Music'**
  String get appTitle;

  /// No description provided for @tabDiscover.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get tabDiscover;

  /// No description provided for @tabSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get tabSearch;

  /// No description provided for @tabLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get tabLibrary;

  /// No description provided for @tabProfile.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get tabProfile;

  /// No description provided for @platformNetease.
  ///
  /// In en, this message translates to:
  /// **'NetEase Cloud Music'**
  String get platformNetease;

  /// No description provided for @platformQQ.
  ///
  /// In en, this message translates to:
  /// **'QQ Music'**
  String get platformQQ;

  /// No description provided for @platformKugou.
  ///
  /// In en, this message translates to:
  /// **'Kugou Music'**
  String get platformKugou;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @loadFailed.
  ///
  /// In en, this message translates to:
  /// **'Load failed'**
  String get loadFailed;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search songs / playlists'**
  String get searchHint;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @hotSearch.
  ///
  /// In en, this message translates to:
  /// **'Hot searches'**
  String get hotSearch;

  /// No description provided for @searchHistory.
  ///
  /// In en, this message translates to:
  /// **'Search history'**
  String get searchHistory;

  /// No description provided for @clearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearAll;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @createPlaylist.
  ///
  /// In en, this message translates to:
  /// **'New playlist'**
  String get createPlaylist;

  /// No description provided for @playlistName.
  ///
  /// In en, this message translates to:
  /// **'Playlist name'**
  String get playlistName;

  /// No description provided for @addToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add to playlist'**
  String get addToPlaylist;

  /// No description provided for @addedToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Added to playlist'**
  String get addedToPlaylist;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @playAll.
  ///
  /// In en, this message translates to:
  /// **'Play all'**
  String get playAll;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @previous.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// No description provided for @songs.
  ///
  /// In en, this message translates to:
  /// **'Songs'**
  String get songs;

  /// No description provided for @song.
  ///
  /// In en, this message translates to:
  /// **'Song'**
  String get song;

  /// No description provided for @playlists.
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get playlists;

  /// No description provided for @playlist.
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get playlist;

  /// No description provided for @charts.
  ///
  /// In en, this message translates to:
  /// **'Charts'**
  String get charts;

  /// No description provided for @dailyRecommend.
  ///
  /// In en, this message translates to:
  /// **'Daily recommendations'**
  String get dailyRecommend;

  /// No description provided for @recommendedPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Recommended playlists'**
  String get recommendedPlaylists;

  /// No description provided for @recommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get recommended;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get history;

  /// No description provided for @favorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favorites;

  /// No description provided for @favorite.
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get favorite;

  /// No description provided for @unfavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get unfavorite;

  /// No description provided for @localPlaylists.
  ///
  /// In en, this message translates to:
  /// **'My playlists'**
  String get localPlaylists;

  /// No description provided for @queue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queue;

  /// No description provided for @lyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get lyrics;

  /// No description provided for @noLyrics.
  ///
  /// In en, this message translates to:
  /// **'No lyrics'**
  String get noLyrics;

  /// No description provided for @speed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speed;

  /// No description provided for @sleepTimer.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimer;

  /// No description provided for @sleepOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get sleepOff;

  /// No description provided for @sleep15.
  ///
  /// In en, this message translates to:
  /// **'15 minutes'**
  String get sleep15;

  /// No description provided for @sleep30.
  ///
  /// In en, this message translates to:
  /// **'30 minutes'**
  String get sleep30;

  /// No description provided for @sleep60.
  ///
  /// In en, this message translates to:
  /// **'60 minutes'**
  String get sleep60;

  /// No description provided for @modeSequential.
  ///
  /// In en, this message translates to:
  /// **'Repeat list'**
  String get modeSequential;

  /// No description provided for @modeRepeatOne.
  ///
  /// In en, this message translates to:
  /// **'Repeat one'**
  String get modeRepeatOne;

  /// No description provided for @modeShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get modeShuffle;

  /// No description provided for @playNext.
  ///
  /// In en, this message translates to:
  /// **'Play next'**
  String get playNext;

  /// No description provided for @addToQueue.
  ///
  /// In en, this message translates to:
  /// **'Add to queue'**
  String get addToQueue;

  /// No description provided for @nowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get nowPlaying;

  /// No description provided for @nothingPlaying.
  ///
  /// In en, this message translates to:
  /// **'Nothing is playing'**
  String get nothingPlaying;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get login;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @accounts.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get accounts;

  /// No description provided for @switchAccount.
  ///
  /// In en, this message translates to:
  /// **'Switch account'**
  String get switchAccount;

  /// No description provided for @addAccount.
  ///
  /// In en, this message translates to:
  /// **'Add account'**
  String get addAccount;

  /// No description provided for @notLoggedIn.
  ///
  /// In en, this message translates to:
  /// **'Not logged in'**
  String get notLoggedIn;

  /// No description provided for @loggedIn.
  ///
  /// In en, this message translates to:
  /// **'Logged in'**
  String get loggedIn;

  /// No description provided for @vip.
  ///
  /// In en, this message translates to:
  /// **'VIP'**
  String get vip;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @checkUpdate.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkUpdate;

  /// No description provided for @checkingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checkingUpdate;

  /// No description provided for @alreadyLatest.
  ///
  /// In en, this message translates to:
  /// **'You\'re on the latest version'**
  String get alreadyLatest;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailable;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @install.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get install;

  /// No description provided for @downloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get downloading;

  /// No description provided for @downloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get downloadFailed;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'中文'**
  String get languageChinese;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @themeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get themeMode;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeColor.
  ///
  /// In en, this message translates to:
  /// **'Accent color'**
  String get themeColor;

  /// No description provided for @accentAmber.
  ///
  /// In en, this message translates to:
  /// **'Amber'**
  String get accentAmber;

  /// No description provided for @accentMint.
  ///
  /// In en, this message translates to:
  /// **'Mint'**
  String get accentMint;

  /// No description provided for @accentPink.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get accentPink;

  /// No description provided for @accentSky.
  ///
  /// In en, this message translates to:
  /// **'Sky'**
  String get accentSky;

  /// No description provided for @accentViolet.
  ///
  /// In en, this message translates to:
  /// **'Violet'**
  String get accentViolet;

  /// No description provided for @accentCyber.
  ///
  /// In en, this message translates to:
  /// **'Cyber'**
  String get accentCyber;

  /// No description provided for @accentPeach.
  ///
  /// In en, this message translates to:
  /// **'Peach'**
  String get accentPeach;

  /// No description provided for @accentGold.
  ///
  /// In en, this message translates to:
  /// **'Gold'**
  String get accentGold;

  /// No description provided for @accentEmerald.
  ///
  /// In en, this message translates to:
  /// **'Emerald'**
  String get accentEmerald;

  /// No description provided for @audioQuality.
  ///
  /// In en, this message translates to:
  /// **'Audio quality'**
  String get audioQuality;

  /// No description provided for @qualityStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get qualityStandard;

  /// No description provided for @qualityHigher.
  ///
  /// In en, this message translates to:
  /// **'Higher'**
  String get qualityHigher;

  /// No description provided for @qualityExhigh.
  ///
  /// In en, this message translates to:
  /// **'Very high'**
  String get qualityExhigh;

  /// No description provided for @qualityLossless.
  ///
  /// In en, this message translates to:
  /// **'Lossless'**
  String get qualityLossless;

  /// No description provided for @qualityHires.
  ///
  /// In en, this message translates to:
  /// **'Hi-Res'**
  String get qualityHires;

  /// No description provided for @autoSkipOnFailure.
  ///
  /// In en, this message translates to:
  /// **'Skip unplayable songs'**
  String get autoSkipOnFailure;

  /// No description provided for @autoSkipOnFailureDesc.
  ///
  /// In en, this message translates to:
  /// **'Automatically move on when a song cannot be resolved; stop after 3 failures in a row'**
  String get autoSkipOnFailureDesc;

  /// No description provided for @autoResumeLast.
  ///
  /// In en, this message translates to:
  /// **'Restore last playback'**
  String get autoResumeLast;

  /// No description provided for @autoResumeLastDesc.
  ///
  /// In en, this message translates to:
  /// **'Show the last queue and position when the app starts'**
  String get autoResumeLastDesc;

  /// No description provided for @clearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear cache'**
  String get clearCache;

  /// No description provided for @cacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Cache cleared'**
  String get cacheCleared;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @licenses.
  ///
  /// In en, this message translates to:
  /// **'Licenses'**
  String get licenses;

  /// No description provided for @disclaimer.
  ///
  /// In en, this message translates to:
  /// **'Disclaimer'**
  String get disclaimer;

  /// No description provided for @searchNotFound.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get searchNotFound;

  /// No description provided for @loginWithCookie.
  ///
  /// In en, this message translates to:
  /// **'Paste cookies'**
  String get loginWithCookie;

  /// No description provided for @loginWithQr.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get loginWithQr;

  /// No description provided for @loginWithWeb.
  ///
  /// In en, this message translates to:
  /// **'Web login'**
  String get loginWithWeb;

  /// No description provided for @webLoginHint.
  ///
  /// In en, this message translates to:
  /// **'Complete the login on the page above, then tap \"Sync login\" to read the cookies'**
  String get webLoginHint;

  /// No description provided for @syncLogin.
  ///
  /// In en, this message translates to:
  /// **'Sync login'**
  String get syncLogin;

  /// No description provided for @pasteCookieHint.
  ///
  /// In en, this message translates to:
  /// **'Copy the Cookie header from the platform\'s web login and paste it here'**
  String get pasteCookieHint;

  /// No description provided for @submit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get submit;

  /// No description provided for @loginSuccess.
  ///
  /// In en, this message translates to:
  /// **'Logged in'**
  String get loginSuccess;

  /// No description provided for @loginFailed.
  ///
  /// In en, this message translates to:
  /// **'Login failed'**
  String get loginFailed;

  /// No description provided for @qrHint.
  ///
  /// In en, this message translates to:
  /// **'Scan with the NetEase Cloud Music app'**
  String get qrHint;

  /// No description provided for @qrExpired.
  ///
  /// In en, this message translates to:
  /// **'QR code expired'**
  String get qrExpired;

  /// No description provided for @qrScanned.
  ///
  /// In en, this message translates to:
  /// **'Scanned, confirm on your phone'**
  String get qrScanned;

  /// No description provided for @qrWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for scan…'**
  String get qrWaiting;

  /// No description provided for @qrRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh QR code'**
  String get qrRefresh;

  /// No description provided for @emptyFavorites.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet'**
  String get emptyFavorites;

  /// No description provided for @emptyHistory.
  ///
  /// In en, this message translates to:
  /// **'No listening history yet'**
  String get emptyHistory;

  /// No description provided for @emptyPlaylists.
  ///
  /// In en, this message translates to:
  /// **'No local playlists yet'**
  String get emptyPlaylists;

  /// No description provided for @listeningTime.
  ///
  /// In en, this message translates to:
  /// **'Listening time'**
  String get listeningTime;

  /// No description provided for @myPlaylistsCount.
  ///
  /// In en, this message translates to:
  /// **'Local playlists'**
  String get myPlaylistsCount;

  /// No description provided for @favoritesCount.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favoritesCount;

  /// No description provided for @updateNotes.
  ///
  /// In en, this message translates to:
  /// **'Release notes'**
  String get updateNotes;

  /// No description provided for @openSourceNotice.
  ///
  /// In en, this message translates to:
  /// **'Based on Beans Music (MIT); songs and services belong to their platforms'**
  String get openSourceNotice;

  /// No description provided for @qrLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load QR code'**
  String get qrLoadFailed;

  /// No description provided for @cookieEmpty.
  ///
  /// In en, this message translates to:
  /// **'Paste a Cookie first'**
  String get cookieEmpty;

  /// No description provided for @tabDiscoverPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Discover charts, recommendations and daily songs'**
  String get tabDiscoverPlaceholder;

  /// No description provided for @searchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search songs and playlists'**
  String get searchPlaceholder;

  /// No description provided for @libraryPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Local playlists, favorites and history'**
  String get libraryPlaceholder;

  /// No description provided for @profilePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Accounts, listening stats and settings'**
  String get profilePlaceholder;

  /// No description provided for @webLoginComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Web login is not available yet; use QR or paste cookies'**
  String get webLoginComingSoon;

  /// No description provided for @neteaseCookieHint.
  ///
  /// In en, this message translates to:
  /// **'Paste the Cookie header after logging in on music.163.com (needs MUSIC_U, optionally __csrf)'**
  String get neteaseCookieHint;

  /// No description provided for @qqCookieHint.
  ///
  /// In en, this message translates to:
  /// **'Paste the Cookie header after logging in at y.qq.com (needs uin/p_uin or wxuin and p_skey/qqmusic_key/qm_keyst)'**
  String get qqCookieHint;

  /// No description provided for @kugouCookieHint.
  ///
  /// In en, this message translates to:
  /// **'Paste the Cookie header after logging in at kugou.com (needs userid and token; KUGOU_API_MID and dfid are optional)'**
  String get kugouCookieHint;

  /// No description provided for @disclaimerBody.
  ///
  /// In en, this message translates to:
  /// **'For personal study and use only. Playback addresses and lyrics are fetched from the platforms\' public interfaces; this app does not host any audio or provide downloads. Music, trademarks and services belong to their respective platforms. Please support the official services.'**
  String get disclaimerBody;

  /// No description provided for @platformAccount.
  ///
  /// In en, this message translates to:
  /// **'Platform account'**
  String get platformAccount;

  /// No description provided for @playbackSettings.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get playbackSettings;

  /// No description provided for @appearanceSettings.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceSettings;

  /// No description provided for @dataSettings.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get dataSettings;

  /// No description provided for @downloadedApkInstallHint.
  ///
  /// In en, this message translates to:
  /// **'Allow installing unknown apps for Glass Music, then install the downloaded APK'**
  String get downloadedApkInstallHint;

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Update check failed'**
  String get updateCheckFailed;

  /// No description provided for @homeGreetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get homeGreetingMorning;

  /// No description provided for @homeGreetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get homeGreetingAfternoon;

  /// No description provided for @homeGreetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get homeGreetingEvening;

  /// No description provided for @dailyHeroTitle.
  ///
  /// In en, this message translates to:
  /// **'Picked {count} songs'**
  String dailyHeroTitle(int count);

  /// No description provided for @dailyHeroSubtitle.
  ///
  /// In en, this message translates to:
  /// **'for right now'**
  String get dailyHeroSubtitle;

  /// No description provided for @searchTitle.
  ///
  /// In en, this message translates to:
  /// **'What do you want to hear?'**
  String get searchTitle;

  /// No description provided for @libraryEyebrow.
  ///
  /// In en, this message translates to:
  /// **'Collection & playlists'**
  String get libraryEyebrow;

  /// No description provided for @dailyMeta.
  ///
  /// In en, this message translates to:
  /// **'{count} songs · updated daily at 6:00'**
  String dailyMeta(int count);

  /// No description provided for @personalRoam.
  ///
  /// In en, this message translates to:
  /// **'Personal radio'**
  String get personalRoam;

  /// No description provided for @personalRoamSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Roam from songs you like'**
  String get personalRoamSubtitle;

  /// No description provided for @heartbeatMode.
  ///
  /// In en, this message translates to:
  /// **'Heartbeat mode'**
  String get heartbeatMode;

  /// No description provided for @heartbeatModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Liked songs and similar picks'**
  String get heartbeatModeSubtitle;

  /// No description provided for @roamEmpty.
  ///
  /// In en, this message translates to:
  /// **'Favorite or play a few songs first'**
  String get roamEmpty;

  /// No description provided for @playlistSquare.
  ///
  /// In en, this message translates to:
  /// **'Playlist square'**
  String get playlistSquare;

  /// No description provided for @hotSearchBoard.
  ///
  /// In en, this message translates to:
  /// **'Trending searches'**
  String get hotSearchBoard;

  /// No description provided for @hotPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Popular playlists'**
  String get hotPlaylists;

  /// No description provided for @recentlyPlayed.
  ///
  /// In en, this message translates to:
  /// **'Recently played'**
  String get recentlyPlayed;

  /// No description provided for @localMusicLibrary.
  ///
  /// In en, this message translates to:
  /// **'Local library'**
  String get localMusicLibrary;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// No description provided for @tapToLogin.
  ///
  /// In en, this message translates to:
  /// **'Tap to sign in'**
  String get tapToLogin;

  /// No description provided for @loginSyncHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync playlists from NetEase, QQ Music and Kugou'**
  String get loginSyncHint;

  /// No description provided for @accountsAndLogin.
  ///
  /// In en, this message translates to:
  /// **'Accounts & sign-in'**
  String get accountsAndLogin;

  /// No description provided for @loginAccountsHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in to NetEase, QQ Music and Kugou'**
  String get loginAccountsHint;

  /// No description provided for @musicFavorites.
  ///
  /// In en, this message translates to:
  /// **'Music favorites'**
  String get musicFavorites;

  /// No description provided for @themeAndAppearance.
  ///
  /// In en, this message translates to:
  /// **'Theme & appearance'**
  String get themeAndAppearance;

  /// No description provided for @paused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get paused;

  /// No description provided for @choosePlatform.
  ///
  /// In en, this message translates to:
  /// **'Choose a platform'**
  String get choosePlatform;

  /// No description provided for @songCountShort.
  ///
  /// In en, this message translates to:
  /// **'songs'**
  String get songCountShort;

  /// No description provided for @minuteUnit.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get minuteUnit;

  /// No description provided for @searchInPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Search in playlist'**
  String get searchInPlaylist;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
