import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/features/player/player_prefs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

ProviderContainer _container(SharedPreferences prefs) {
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('PlayerPrefs defaults', () {
    test(
      'player / skin defaults mirror iOS Theme.swift + PlayerView.swift',
      () async {
        final container = _container(await _prefs());
        final prefs = container.read(playerPrefsProvider);
        expect(prefs.skin, PlayerSkin.classic);
        expect(prefs.buttonStyle, PlayerButtonStyle.glass);
        expect(prefs.circularCover, isTrue);
        expect(prefs.circularCoverSpin, isTrue);
        expect(prefs.lyricPreview, isTrue);
        expect(prefs.controlsUseCoverColor, isTrue);
        expect(prefs.progressStyle, PlayerProgressStyle.wave);
        expect(prefs.dustMode, PlayerDustMode.off);
        expect(prefs.dustDensity, 1.0);
        expect(prefs.dustSize, 1.0);
        expect(prefs.breath, 0.6);
        expect(prefs.djGlow, isFalse);
        expect(prefs.djGlowIntensity, 0.8);
        expect(prefs.swipeToSwitch, isTrue);
        expect(prefs.preloadNext, isTrue);
        expect(prefs.autoSkipOnFailure, isTrue);
        expect(prefs.showVolumeBar, isFalse);
        expect(prefs.applePrimaryHex, '');
        expect(prefs.appleSyncWallpaper, isFalse);
        expect(prefs.appleWallpaperBlur, 14.0);
        expect(prefs.layoutMode, isFalse);
        expect(prefs.layoutPartId, '进度条');
        expect(prefs.showBottomIndicator, isTrue);
        expect(prefs.otherAudio, isFalse);
        expect(prefs.backgroundPlay, isTrue);
        expect(prefs.backgroundKeepAlive, isFalse);
        expect(prefs.showVipBadge, isTrue);
      },
    );

    test('lyric defaults mirror iOS', () async {
      final container = _container(await _prefs());
      final lyric = container.read(lyricPrefsProvider);
      expect(lyric.fontSize, 17);
      expect(lyric.lineSpacing, 24);
      expect(lyric.offset, 0.0);
      expect(lyric.alignment, LyricAlignMode.center);
      expect(lyric.translation, isTrue);
      expect(lyric.keepCustomColors, isFalse);
      expect(lyric.glowLevel, 1);
      expect(lyric.backgroundMode, LyricBackgroundMode.cover);
      expect(lyric.backgroundBlur, 12.0);
      expect(lyric.syncCoverBackground, isFalse);
      expect(lyric.offsetX, 0.0);
      expect(lyric.anchorY, 0.0);
      expect(lyric.scale, 1.0);
      expect(lyric.coverTextGradient, isFalse);
      expect(lyric.coverTextHighlight, isFalse);
      expect(lyric.coverTextHighlightIntensity, 1.0);
    });

    test('unknown / out-of-range stored values fall back safely', () async {
      final container = _container(
        await _prefs({
          'glass.coverPlayerStyle': 'hologram',
          'glass.playerButtonStyle': 42,
          'glass.progressBarStyle': 99,
          'glass.playerDustMode': 'hail',
          'glass.lyricAlignRaw': 'diagonal',
          'glass.lyricFontSize': 999,
          'glass.lyricSpacing': 1,
          'glass.lyricOffset': 99.0,
          'glass.lyricBackground.mode': 'unknown',
        }),
      );
      final prefs = container.read(playerPrefsProvider);
      expect(prefs.skin, PlayerSkin.classic);
      expect(prefs.buttonStyle, PlayerButtonStyle.glass);
      expect(prefs.progressStyle, PlayerProgressStyle.wave);
      expect(prefs.dustMode, PlayerDustMode.off);
      final lyric = container.read(lyricPrefsProvider);
      expect(lyric.alignment, LyricAlignMode.center);
      expect(lyric.fontSize, 28);
      expect(lyric.lineSpacing, 14);
      expect(lyric.offset, 10.0);
      expect(lyric.backgroundMode, LyricBackgroundMode.cover);
    });
  });

  group('PlayerPrefs persistence', () {
    test(
      'setters write iOS-compatible keys and reload in a fresh container',
      () async {
        final sharedPrefs = await _prefs();
        final container = _container(sharedPrefs);
        final notifier = container.read(playerPrefsProvider.notifier);
        notifier
          ..setSkin(PlayerSkin.vinyl)
          ..setButtonStyle(PlayerButtonStyle.appleMusic)
          ..setCircularCover(false)
          ..setCircularCoverSpin(false)
          ..setLyricPreview(false)
          ..setControlsUseCoverColor(false)
          ..setMainIconColorHex('#FFD60A')
          ..setSecondaryIconColorHex('#8E8E93')
          ..setPrimaryButtonColorHex('#FF475C')
          ..setProgressStyle(PlayerProgressStyle.aurora)
          ..setProgressAccentHex('#64D2FF')
          ..setDustMode(PlayerDustMode.snow)
          ..setDustDensity(1.8)
          ..setDustSize(2.2)
          ..setBreath(0.9)
          ..setDjGlow(true)
          ..setDjGlowIntensity(0.55)
          ..setSwipeToSwitch(false)
          ..setPreloadNext(false)
          ..setAutoSkipOnFailure(false)
          ..setShowVolumeBar(true)
          ..setApplePrimaryHex('#FFFFFF')
          ..setAppleSecondaryHex('#8E8E93')
          ..setAppleAccentHex('#FF475C')
          ..setAppleVolumeHex('#64D2FF')
          ..setAppleWallpaperBlur(22)
          ..setLayoutMode(true)
          ..setLayoutPart('封面')
          ..setShowBottomIndicator(false)
          ..setOtherAudio(true)
          ..setBackgroundPlay(false)
          ..setBackgroundKeepAlive(true)
          ..setShowVipBadge(false);

        expect(sharedPrefs.getString('glass.coverPlayerStyle'), 'vinyl');
        expect(sharedPrefs.getString('glass.playerButtonStyle'), 'appleMusic');
        expect(sharedPrefs.getBool('glass.circularCover'), isFalse);
        expect(sharedPrefs.getBool('glass.circularCoverSpin'), isFalse);
        expect(
          sharedPrefs.getBool('glass.appleMusic.showLyricPreview'),
          isFalse,
        );
        expect(
          sharedPrefs.getBool('glass.playerControlsUseCoverColor'),
          isFalse,
        );
        expect(
          sharedPrefs.getString('glass.playerMainIconColorHex'),
          '#FFD60A',
        );
        expect(
          sharedPrefs.getString('glass.playerSecondaryIconColorHex'),
          '#8E8E93',
        );
        expect(
          sharedPrefs.getString('glass.playerPrimaryButtonColorHex'),
          '#FF475C',
        );
        expect(sharedPrefs.getInt('glass.progressBarStyle'), 2);
        expect(sharedPrefs.getString('glass.progressAccentHex'), '#64D2FF');
        expect(sharedPrefs.getString('glass.playerDustMode'), 'snow');
        expect(sharedPrefs.getDouble('glass.playerDustDensity'), 1.8);
        expect(sharedPrefs.getDouble('glass.playerDustSize'), 2.2);
        expect(sharedPrefs.getDouble('glass.playerBreath'), 0.9);
        expect(sharedPrefs.getBool('glass.djVisual'), isTrue);
        expect(sharedPrefs.getDouble('glass.djVisualIntensity'), 0.55);
        expect(sharedPrefs.getBool('glass.swipeSwitchSong'), isFalse);
        expect(sharedPrefs.getBool('glass.playback.preloadNext'), isFalse);
        expect(
          sharedPrefs.getBool('glass.playback.autoSkipOnFailure'),
          isFalse,
        );
        expect(sharedPrefs.getBool('glass.appleMusic.showVolume'), isTrue);
        expect(sharedPrefs.getString('glass.appleMusic.primaryHex'), '#FFFFFF');
        expect(
          sharedPrefs.getString('glass.appleMusic.secondaryHex'),
          '#8E8E93',
        );
        expect(sharedPrefs.getString('glass.appleMusic.accentHex'), '#FF475C');
        expect(sharedPrefs.getString('glass.appleMusic.volumeHex'), '#64D2FF');
        expect(sharedPrefs.getDouble('glass.appleMusic.wallpaperBlur'), 22);
        expect(sharedPrefs.getBool('glass.playerLayoutMode'), isTrue);
        expect(sharedPrefs.getString('glass.playerLayoutSelectedPart'), '封面');
        expect(sharedPrefs.getBool('glass.deckGrabberEnabled'), isFalse);
        expect(sharedPrefs.getBool('glass.audio.mixothers.v1'), isTrue);
        expect(sharedPrefs.getBool('glass.player.backgroundPlayback'), isFalse);
        expect(sharedPrefs.getBool('glass.keepAlive'), isTrue);
        expect(sharedPrefs.getBool('glass.showSongVIPBadge'), isFalse);

        final reloaded = _container(sharedPrefs).read(playerPrefsProvider);
        expect(reloaded.skin, PlayerSkin.vinyl);
        expect(reloaded.buttonStyle, PlayerButtonStyle.appleMusic);
        expect(reloaded.circularCover, isFalse);
        expect(reloaded.lyricPreview, isFalse);
        expect(reloaded.controlsUseCoverColor, isFalse);
        expect(reloaded.progressStyle, PlayerProgressStyle.aurora);
        expect(reloaded.progressAccentHex, '#64D2FF');
        expect(reloaded.dustMode, PlayerDustMode.snow);
        expect(reloaded.dustDensity, 1.8);
        expect(reloaded.djGlow, isTrue);
        expect(reloaded.swipeToSwitch, isFalse);
        expect(reloaded.preloadNext, isFalse);
        expect(reloaded.showVolumeBar, isTrue);
        expect(reloaded.appleWallpaperBlur, 22);
        expect(reloaded.layoutMode, isTrue);
        expect(reloaded.layoutPartId, '封面');
        expect(reloaded.showBottomIndicator, isFalse);
        expect(reloaded.otherAudio, isTrue);
        expect(reloaded.backgroundPlay, isFalse);
        expect(reloaded.backgroundKeepAlive, isTrue);
        expect(reloaded.showVipBadge, isFalse);
      },
    );

    test('lyric setters write keys, clamp values and reload', () async {
      final sharedPrefs = await _prefs();
      final container = _container(sharedPrefs);
      final notifier = container.read(lyricPrefsProvider.notifier);
      notifier
        ..setFontSize(24)
        ..setLineSpacing(32)
        ..setOffset(1.5)
        ..setAlignment(LyricAlignMode.left)
        ..setTranslation(false)
        ..setCurrentColorHex('#FFD60A')
        ..setDimColorHex('#8E8E93')
        ..setGradStartHex('#FFD08A')
        ..setGradEndHex('#FF7A3D')
        ..setGlowColorHex('#64D2FF')
        ..setGlowLevel(3)
        ..setBlurStart(2)
        ..setBlurAmount(2.2)
        ..setTilt(12)
        ..setTiltY(-8)
        ..setBackgroundMode(LyricBackgroundMode.solid)
        ..setBackgroundColorHex('#101014')
        ..setBackgroundBlur(20)
        ..setSyncCoverBackground(true)
        ..setOffsetX(12)
        ..setAnchorY(-8)
        ..setScale(0.9)
        ..setCoverTitleColorHex('#FFFFFF')
        ..setCoverArtistColorHex('#8E8E93')
        ..setCoverPreviewLyricColorHex('#FFD60A')
        ..setCoverPreviewDimColorHex('#64D2FF')
        ..setCoverTextGradient(true)
        ..setCoverTextHighlight(true)
        ..setCoverTextHighlightIntensity(1.6);

      expect(sharedPrefs.getInt('glass.lyricFontSize'), 24);
      expect(sharedPrefs.getInt('glass.lyricSpacing'), 32);
      expect(sharedPrefs.getDouble('glass.lyricOffset'), 1.5);
      expect(sharedPrefs.getString('glass.lyricAlignRaw'), 'left');
      expect(sharedPrefs.getBool('glass.lyricTranslation'), isFalse);
      expect(sharedPrefs.getInt('glass.lyricGradMode'), 1);
      expect(sharedPrefs.getString('glass.lyricColor'), '#FFD60A');
      expect(sharedPrefs.getString('glass.lyricDimColor'), '#8E8E93');
      expect(sharedPrefs.getString('glass.lyricGradStart'), '#FFD08A');
      expect(sharedPrefs.getString('glass.lyricGradEnd'), '#FF7A3D');
      expect(sharedPrefs.getString('glass.lyricGlowColorRaw'), '#64D2FF');
      expect(sharedPrefs.getInt('glass.lyricGlow'), 3);
      expect(sharedPrefs.getInt('glass.lyricBlurStart'), 2);
      expect(sharedPrefs.getDouble('glass.lyricBlurAmount'), 2.2);
      expect(sharedPrefs.getInt('glass.lyricTilt'), 12);
      expect(sharedPrefs.getInt('glass.lyricTiltY'), -8);
      expect(sharedPrefs.getString('glass.lyricBackground.mode'), 'solid');
      expect(sharedPrefs.getString('glass.lyricBackground.color'), '#101014');
      expect(sharedPrefs.getDouble('glass.lyricBackground.blur'), 20);
      expect(sharedPrefs.getBool('glass.lyricBackground.syncCover'), isTrue);
      expect(sharedPrefs.getDouble('glass.lyricOffsetX'), 12);
      expect(sharedPrefs.getDouble('glass.lyricAnchorY'), -8);
      expect(sharedPrefs.getDouble('glass.lyricScale'), 0.9);
      expect(sharedPrefs.getString('glass.albumTitleColorHex'), '#FFFFFF');
      expect(sharedPrefs.getString('glass.albumArtistColorHex'), '#8E8E93');
      expect(
        sharedPrefs.getString('glass.albumPreviewLyricColorHex'),
        '#FFD60A',
      );
      expect(sharedPrefs.getString('glass.albumPreviewDimColorHex'), '#64D2FF');
      expect(sharedPrefs.getBool('glass.albumTextGradient'), isTrue);
      expect(sharedPrefs.getBool('glass.albumTextGlow'), isTrue);
      expect(sharedPrefs.getDouble('glass.albumTextGlowIntensity'), 1.6);

      final reloaded = _container(sharedPrefs).read(lyricPrefsProvider);
      expect(reloaded.fontSize, 24);
      expect(reloaded.lineSpacing, 32);
      expect(reloaded.offset, 1.5);
      expect(reloaded.alignment, LyricAlignMode.left);
      expect(reloaded.translation, isFalse);
      expect(reloaded.keepCustomColors, isTrue);
      expect(reloaded.currentColorRaw, '#FFD60A');
      expect(reloaded.dimColorRaw, '#8E8E93');
      expect(reloaded.gradStartRaw, '#FFD08A');
      expect(reloaded.gradEndRaw, '#FF7A3D');
      expect(reloaded.glowColorRaw, '#64D2FF');
      expect(reloaded.glowLevel, 3);
      expect(reloaded.backgroundMode, LyricBackgroundMode.solid);
      expect(reloaded.backgroundColorHex, '#101014');
      expect(reloaded.backgroundBlur, 20);
      expect(reloaded.syncCoverBackground, isTrue);
      expect(reloaded.offsetX, 12);
      expect(reloaded.anchorY, -8);
      expect(reloaded.scale, 0.9);
      expect(reloaded.coverTitleColorHex, '#FFFFFF');
      expect(reloaded.coverArtistColorHex, '#8E8E93');
      expect(reloaded.coverPreviewLyricColorHex, '#FFD60A');
      expect(reloaded.coverPreviewDimColorHex, '#64D2FF');
      expect(reloaded.coverTextGradient, isTrue);
      expect(reloaded.coverTextHighlight, isTrue);
      expect(reloaded.coverTextHighlightIntensity, 1.6);

      // 越界值夹紧。
      notifier
        ..setFontSize(1)
        ..setLineSpacing(999)
        ..setOffset(-99)
        ..setGlowLevel(99)
        ..setScale(4)
        ..setCoverTextHighlightIntensity(99);
      final clamped = container.read(lyricPrefsProvider);
      expect(clamped.fontSize, 12);
      expect(clamped.lineSpacing, 40);
      expect(clamped.offset, -10);
      expect(clamped.glowLevel, 5);
      expect(clamped.scale, 1.5);
      expect(clamped.coverTextHighlightIntensity, 2.0);
    });

    test('reset helpers remove customisation keys', () async {
      final sharedPrefs = await _prefs();
      final container = _container(sharedPrefs);
      final player = container.read(playerPrefsProvider.notifier);
      final lyric = container.read(lyricPrefsProvider.notifier);
      player
        ..setMainIconColorHex('#FFD60A')
        ..setSecondaryIconColorHex('#8E8E93')
        ..setPrimaryButtonColorHex('#FF475C')
        ..resetControlColors();
      expect(sharedPrefs.getString('glass.playerMainIconColorHex'), '');
      expect(sharedPrefs.getString('glass.playerSecondaryIconColorHex'), '');
      expect(sharedPrefs.getString('glass.playerPrimaryButtonColorHex'), '');
      final prefs = container.read(playerPrefsProvider);
      expect(prefs.mainIconColorHex, '');
      expect(prefs.secondaryIconColorHex, '');
      expect(prefs.primaryButtonColorHex, '');

      lyric
        ..setCurrentColorHex('#FFD60A')
        ..setDimColorHex('#8E8E93')
        ..setGlowColorHex('#64D2FF')
        ..setGradStartHex('#FFD08A')
        ..setGradEndHex('#FF7A3D')
        ..setOffsetX(20)
        ..setAnchorY(10)
        ..setScale(1.2)
        ..setCoverTitleColorHex('#FFFFFF')
        ..setCoverTextGradient(true)
        ..setCoverTextHighlight(true)
        ..setCoverTextHighlightIntensity(1.5);
      lyric
        ..resetLyricColors()
        ..resetLyricGradient();
      expect(sharedPrefs.getString('glass.lyricColor'), '');
      expect(sharedPrefs.getString('glass.lyricDimColor'), '');
      expect(sharedPrefs.getString('glass.lyricGlowColorRaw'), '');
      expect(sharedPrefs.getString('glass.lyricGradStart'), '');
      expect(sharedPrefs.getString('glass.lyricGradEnd'), '');
      expect(sharedPrefs.getInt('glass.lyricGradMode'), 0);

      lyric.resetLyricLayout();
      expect(sharedPrefs.getString('glass.lyricAlignRaw'), 'center');
      expect(sharedPrefs.getDouble('glass.lyricOffsetX'), 0);
      expect(sharedPrefs.getDouble('glass.lyricAnchorY'), 0);
      expect(sharedPrefs.getDouble('glass.lyricScale'), 1);

      lyric.resetCoverTextDefaults();
      expect(sharedPrefs.getString('glass.albumTitleColorHex'), '');
      expect(sharedPrefs.getString('glass.albumPreviewLyricColorHex'), '');
      expect(sharedPrefs.getBool('glass.albumTextGradient'), isFalse);
      expect(sharedPrefs.getBool('glass.albumTextGlow'), isFalse);
      expect(sharedPrefs.getDouble('glass.albumTextGlowIntensity'), 1.0);

      lyric.resetAllLyrics();
      final reset = container.read(lyricPrefsProvider);
      expect(reset.fontSize, 17);
      expect(reset.lineSpacing, 24);
      expect(reset.offset, 0);
      expect(reset.alignment, LyricAlignMode.center);
      expect(reset.translation, isTrue);
      expect(reset.backgroundMode, LyricBackgroundMode.cover);
      expect(reset.backgroundImagePath, '');
      expect(reset.backgroundBlur, 12);
      expect(reset.syncCoverBackground, isFalse);
    });

    test('Apple Music hidden layout parts persist and reset', () async {
      final sharedPrefs = await _prefs();
      final container = _container(sharedPrefs);
      final notifier = container.read(playerPrefsProvider.notifier);
      notifier
        ..setApplePartVisible('封面', false)
        ..setApplePartVisible('播放按钮', false);
      expect(
        sharedPrefs.getStringList('glass.appleMusic.hiddenParts'),
        containsAll(['封面', '播放按钮']),
      );
      notifier.setApplePartVisible('封面', true);
      expect(container.read(playerPrefsProvider).appleHiddenParts, {'播放按钮'});
      expect(
        _container(sharedPrefs).read(playerPrefsProvider).appleHiddenParts,
        {'播放按钮'},
      );
      notifier.resetAppleMusicSettings();
      expect(container.read(playerPrefsProvider).appleHiddenParts, isEmpty);
      expect(sharedPrefs.getStringList('glass.appleMusic.hiddenParts'), isNull);
    });

    test('Apple Music reset clears appearance prefs', () async {
      final sharedPrefs = await _prefs();
      final container = _container(sharedPrefs);
      final player = container.read(playerPrefsProvider.notifier);
      player
        ..setApplePrimaryHex('#FFFFFF')
        ..setAppleAccentHex('#FF475C')
        ..setShowVolumeBar(true)
        ..setLyricPreview(false)
        ..setAppleSyncWallpaper(true)
        ..setAppleWallpaperBlur(25)
        ..resetAppleMusicSettings();
      final prefs = container.read(playerPrefsProvider);
      expect(prefs.applePrimaryHex, '');
      expect(prefs.appleAccentHex, '');
      expect(prefs.showVolumeBar, isFalse);
      expect(prefs.lyricPreview, isTrue);
      expect(prefs.appleSyncWallpaper, isFalse);
      expect(prefs.appleWallpaperBlur, 14);
      final reloaded = _container(sharedPrefs).read(playerPrefsProvider);
      expect(reloaded.applePrimaryHex, '');
      expect(reloaded.showVolumeBar, isFalse);
      expect(reloaded.lyricPreview, isTrue);
    });
  });

  group('color helpers', () {
    test('parse and format #RRGGBB', () {
      expect(playerColorFromHex('#FFD60A'), const Color(0xFFFFD60A));
      expect(playerColorFromHex('FFD60A'), isNull);
      expect(playerColorFromHex('#GGGGGG'), isNull);
      expect(playerColorFromHex(null), isNull);
      expect(playerColorToHex(const Color(0xFFFFD60A)), '#FFD60A');
    });
  });
}
