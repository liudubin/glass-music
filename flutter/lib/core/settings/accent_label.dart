import '../../l10n/gen/app_localizations.dart';
import '../l10n/l10n_ext.dart';
import '../theme/glass_theme.dart';

/// 预设配色名称。
///
/// iOS 的 `GlassAccent.rawValue` 直接是中文名（圣诞 = `圣诞`）；Android 的 ARB 没有
/// `accentChristmas` 键，因此圣诞复用 `christmasTheme`（圣诞主题 / Christmas theme），
/// 其它 9 个沿用 `accentName`。
String glassAccentLabel(AppLocalizations l10n, GlassAccent accent) =>
    accent == GlassAccent.christmas
    ? l10n.christmasTheme
    : l10n.accentName(accent);
