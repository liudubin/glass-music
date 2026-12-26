import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/glass_kit.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import 'player_apple_music.dart';
import 'player_classic.dart';
import 'player_prefs.dart';
import 'player_vinyl.dart';

/// 播放页入口：监听播放状态与 `glass.coverPlayerStyle`，按皮肤分发到：
/// - [ClassicPlayer]（默认「经典封面」）
/// - [AppleMusicPlayer]（Apple Music 参考播放页）
/// - [VinylPlayer]（黑胶唱盘）
class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final stateAsync = ref.watch(playerStateProvider);
    final skin = ref.watch(playerPrefsProvider.select((prefs) => prefs.skin));
    return Scaffold(
      backgroundColor: Colors.black,
      body: stateAsync.when(
        loading: () => const Center(child: GlassLoader(color: Colors.white)),
        error: (error, stack) => _PlayerMessage(
          message: '$error',
          onBack: () => Navigator.of(context).maybePop(),
        ),
        data: (playback) {
          final song = playback.currentSong;
          if (song == null) {
            return _PlayerMessage(
              message: l10n.nothingPlaying,
              onBack: () => Navigator.of(context).maybePop(),
            );
          }
          final favorite = ref.watch(
            libraryProvider.select(
              (library) => (library.favorites[song.source] ?? const <Song>[])
                  .any((item) => item.identityKey == song.identityKey),
            ),
          );
          return CoverPaletteBuilder(
            coverUrl: song.coverUrl,
            builder: (context, palette) {
              void onBack() => Navigator.of(context).maybePop();
              switch (skin) {
                case PlayerSkin.classic:
                  return ClassicPlayer(
                    playback: playback,
                    song: song,
                    favorite: favorite,
                    palette: palette,
                    onBack: onBack,
                  );
                case PlayerSkin.appleMusic:
                  return AppleMusicPlayer(
                    playback: playback,
                    song: song,
                    favorite: favorite,
                    palette: palette,
                    onBack: onBack,
                  );
                case PlayerSkin.vinyl:
                  return VinylPlayer(
                    playback: playback,
                    song: song,
                    favorite: favorite,
                    palette: palette,
                    onBack: onBack,
                  );
              }
            },
          );
        },
      ),
    );
  }
}

class _PlayerMessage extends StatelessWidget {
  const _PlayerMessage({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return GlassBackdrop(
      immersive: true,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: GlassIconButton(
                  tooltip: AppLocalizations.of(context).close,
                  icon: Icons.keyboard_arrow_down_rounded,
                  iconSize: 22,
                  liquid: true,
                  foreground: Colors.white,
                  onPressed: onBack,
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.music_note_rounded,
                        size: 44,
                        weight: 300,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          14,
                          GlassFontWeight.regular,
                          color: Colors.white.withValues(alpha: 0.72),
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
