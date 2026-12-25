import 'package:material_ui/material_ui.dart';

import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../theme/glass_theme.dart';

extension GlassL10n on AppLocalizations {
  String platformName(SongSource source) => switch (source) {
    SongSource.netease => platformNetease,
    SongSource.qq => platformQQ,
    SongSource.kugou => platformKugou,
    SongSource.plugin => platformQQ,
  };

  String accentName(GlassAccent accent) => switch (accent) {
    GlassAccent.amber => accentAmber,
    GlassAccent.mint => accentMint,
    GlassAccent.pink => accentPink,
    GlassAccent.sky => accentSky,
    GlassAccent.violet => accentViolet,
    GlassAccent.cyber => accentCyber,
    GlassAccent.peach => accentPeach,
    GlassAccent.gold => accentGold,
    GlassAccent.emerald => accentEmerald,
    GlassAccent.christmas => accentEmerald,
  };

  String qualityName(AudioQuality quality) => switch (quality) {
    AudioQuality.standard => qualityStandard,
    AudioQuality.higher => qualityHigher,
    AudioQuality.exhigh => qualityExhigh,
    AudioQuality.lossless => qualityLossless,
    AudioQuality.hires => qualityHires,
  };

  String themeModeName(ThemeMode mode) => switch (mode) {
    ThemeMode.light => themeLight,
    ThemeMode.dark => themeDark,
    ThemeMode.system => themeSystem,
  };
}
