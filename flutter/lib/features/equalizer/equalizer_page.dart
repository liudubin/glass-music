import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/equalizer/equalizer_controller.dart';

/// 均衡器页（iOS `EqualizerSettingsView`）：频响预览卡 + 启用开关 / 前级增益卡 +
/// 预设卡（内置预设 3 列胶囊 + 自定义预设列表 + 保存 / 重置）+ 10 段调节卡。
///
/// 设备探测完成前显示加载态；设备没有均衡器（`supported == false`）时显示 `eqUnsupported`。
class EqualizerPage extends StatelessWidget {
  const EqualizerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GlassPageScaffold(
      title: l10n.equalizer,
      body: Consumer(
        builder: (context, ref, _) {
          final state = ref.watch(equalizerProvider);
          if (!state.probed) {
            return Center(child: GlassLoadingState(label: l10n.loading));
          }
          if (!state.supported) {
            return Center(
              child: GlassEmptyState(
                icon: Icons.graphic_eq_rounded,
                text: l10n.eqUnsupported,
              ),
            );
          }
          return _EqualizerBody(state: state);
        },
      ),
    );
  }
}

Future<void> showEqualizerPage(BuildContext context, WidgetRef ref) {
  return Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const EqualizerPage()));
}

/// 预设显示名：中文环境用 `displayName`，其余用 `displayNameEn`（iOS `glassLocalized`）。
String equalizerPresetLabel(BuildContext context, EqualizerPreset preset) {
  final language = Localizations.localeOf(context).languageCode;
  return language == 'zh' ? preset.displayName : preset.displayNameEn;
}

String _gainText(double gain) =>
    '${gain >= 0 ? '+' : ''}${gain.toStringAsFixed(1)} dB';

String _frequencyLabel(double frequency) {
  if (frequency >= 1000) {
    final value = frequency / 1000;
    return value.roundToDouble() == value
        ? '${value.toInt()} kHz'
        : '${value.toStringAsFixed(1)} kHz';
  }
  return '${frequency.toInt()} Hz';
}

TextStyle _scaleStyle(GlassThemeColors tokens) => GlassFont.style(
  10,
  GlassFontWeight.regular,
  color: tokens.secondary.withValues(alpha: 0.75),
  letterSpacing: 0,
);

class _EqualizerBody extends StatelessWidget {
  const _EqualizerBody({required this.state});

  final EqualizerState state;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _ResponsePreview(gains: state.bandGains, preampGain: state.preampGain),
        const SizedBox(height: 14),
        _ControlCard(state: state),
        const SizedBox(height: 14),
        _PresetCard(state: state),
        const SizedBox(height: 14),
        _BandsCard(state: state),
      ],
    );
  }
}

/// iOS `EqualizerResponseView`：10 段增益（叠加 35% 前级）连成的频响曲线 + 网格线，
/// 下方标注 31 Hz / 1 kHz / 16 kHz。
class _ResponsePreview extends StatelessWidget {
  const _ResponsePreview({required this.gains, required this.preampGain});

  final List<double> gains;
  final double preampGain;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.query_stats_rounded,
                size: 18,
                weight: 600,
                color: tokens.accent,
              ),
              const Spacer(),
              Icon(
                Icons.waves_rounded,
                size: 16,
                weight: 500,
                color: tokens.secondary.withValues(alpha: 0.6),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 108,
              width: double.infinity,
              child: CustomPaint(
                painter: _ResponsePainter(
                  values: gains.isEmpty
                      ? [preampGain]
                      : gains
                            .map(
                              (g) => (g + preampGain * 0.35).clamp(-12.0, 12.0),
                            )
                            .toList(),
                  accent: tokens.accent,
                  highlight: tokens.highlight,
                  hairline: tokens.hairline,
                  fill: tokens.label.withValues(alpha: 0.035),
                  stroke: tokens.label.withValues(alpha: 0.07),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('31 Hz', style: _scaleStyle(tokens)),
              const Spacer(),
              Text('1 kHz', style: _scaleStyle(tokens)),
              const Spacer(),
              Text('16 kHz', style: _scaleStyle(tokens)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResponsePainter extends CustomPainter {
  const _ResponsePainter({
    required this.values,
    required this.accent,
    required this.highlight,
    required this.hairline,
    required this.fill,
    required this.stroke,
  });

  final List<double> values;
  final Color accent;
  final Color highlight;
  final Color hairline;
  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    canvas.drawRRect(rrect, Paint()..color = fill);
    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = hairline;
    for (var i = 1; i < 5; i++) {
      final y = size.height * i / 5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (values.isEmpty) return;
    final points = <Offset>[];
    final denominator = values.length > 1 ? values.length - 1 : 1;
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / denominator;
      final normalized = (values[i] + 12) / 24;
      points.add(Offset(x, size.height * (1 - normalized)));
    }
    if (points.length == 1) {
      points.add(Offset(size.width, points.first.dy));
    }
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      line.lineTo(point.dx, point.dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: 0.22),
            accent.withValues(alpha: 0.02),
          ],
        ).createShader(rect),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = LinearGradient(
          colors: [accent.withValues(alpha: 0.65), accent, highlight],
        ).createShader(rect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.35), const Radius.circular(12)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ResponsePainter old) =>
      old.values != values ||
      old.accent != accent ||
      old.highlight != highlight ||
      old.hairline != hairline ||
      old.fill != fill ||
      old.stroke != stroke;
}

/// 启用开关 + 前级增益滑杆（iOS `controlCard`）。
class _ControlCard extends ConsumerWidget {
  const _ControlCard({required this.state});

  final EqualizerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final notifier = ref.read(equalizerProvider.notifier);
    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 24,
                child: Icon(
                  Icons.monitor_heart_outlined,
                  size: 16,
                  weight: 600,
                  color: tokens.accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.equalizer,
                      style: GlassFont.of(
                        context,
                        15,
                        GlassFontWeight.semibold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.enable,
                      style: GlassFont.of(
                        context,
                        11,
                        GlassFontWeight.regular,
                        color: tokens.secondary,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              GlassSwitch(
                value: state.isEnabled,
                onChanged: notifier.setEnabled,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 0.7, color: tokens.hairline),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                l10n.preamp,
                style: GlassFont.of(context, 13, GlassFontWeight.medium),
              ),
              const Spacer(),
              Text(
                _gainText(state.preampGain),
                style: GlassFont.of(
                  context,
                  12,
                  GlassFontWeight.semibold,
                  color: state.preampGain.abs() > 0.01
                      ? tokens.accent
                      : tokens.secondary,
                  letterSpacing: 0,
                  tabular: true,
                ),
              ),
            ],
          ),
          _GlassSlider(
            value: state.preampGain,
            onChanged: notifier.setPreampGain,
          ),
          const _ScaleLabels(),
        ],
      ),
    );
  }
}

/// 预设卡：3 列内置预设胶囊（自定义被选中时追加「自定义」）+ 自定义预设列表 + 保存 / 重置。
class _PresetCard extends ConsumerWidget {
  const _PresetCard({required this.state});

  final EqualizerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final notifier = ref.read(equalizerProvider.notifier);
    final chips = EqualizerPreset.values
        .where((preset) => preset != EqualizerPreset.custom)
        .toList();
    if (state.selectedPreset == EqualizerPreset.custom) {
      chips.add(EqualizerPreset.custom);
    }
    final customName = state.selectedCustomPresetName;
    final selectedName =
        state.selectedPreset == EqualizerPreset.custom && customName != null
        ? customName
        : equalizerPresetLabel(context, state.selectedPreset);
    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              height: 31,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: tokens.chipFill,
                border: Border.all(color: tokens.paneStroke, width: 0.8),
              ),
              child: Text(
                selectedName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlassFont.of(
                  context,
                  13,
                  GlassFontWeight.medium,
                  color: tokens.accent,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 8.0;
              final width = (constraints.maxWidth - spacing * 2) / 3;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final preset in chips)
                    SizedBox(
                      width: width,
                      child: _PresetChip(
                        label: equalizerPresetLabel(context, preset),
                        selected: state.selectedPreset == preset,
                        onTap: () => _applyPreset(notifier, preset),
                      ),
                    ),
                ],
              );
            },
          ),
          if (state.customPresets.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              l10n.customPresets,
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.semibold,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 2),
            for (final preset in state.customPresets)
              _CustomPresetRow(preset: preset, state: state),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _SurfaceButton(
                  icon: Icons.save_alt_rounded,
                  label: l10n.saveCustomPreset,
                  accent: true,
                  onTap: () => _savePreset(context, notifier, state),
                ),
              ),
              const SizedBox(width: 8),
              // iOS：重置为 42pt 宽的纯图标按钮（无文字时不使用 Flexible，避免无界宽度下布局报错）
              _SurfaceButton(
                icon: Icons.restart_alt_rounded,
                label: '',
                semanticsLabel: l10n.resetEq,
                width: 42,
                accent: false,
                onTap: notifier.reset,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _applyPreset(EqualizerController notifier, EqualizerPreset preset) {
    if (preset != EqualizerPreset.custom) {
      notifier.applyPreset(preset);
      return;
    }
    // 「自定义」胶囊：恢复当前选中的自定义预设；没有对应预设时保持现状
    final name = state.selectedCustomPresetName;
    if (name == null) return;
    for (final custom in state.customPresets) {
      if (custom.name == name) {
        notifier.applyCustomPreset(custom);
        return;
      }
    }
  }

  Future<void> _savePreset(
    BuildContext context,
    EqualizerController notifier,
    EqualizerState state,
  ) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _PresetNameDialog(
        initialName: state.selectedCustomPresetName ?? '',
        existingNames: state.customPresets
            .map((preset) => preset.name)
            .toList(growable: false),
      ),
    );
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return;
    await notifier.saveCustomPreset(trimmed);
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected
              ? tokens.accent.withValues(alpha: 0.14)
              : tokens.label.withValues(alpha: 0.035),
          border: Border.all(
            color: selected
                ? tokens.accent.withValues(alpha: 0.42)
                : tokens.label.withValues(alpha: 0.06),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GlassFont.of(
            context,
            11.5,
            selected ? GlassFontWeight.semibold : GlassFontWeight.regular,
            color: selected ? tokens.accent : tokens.label,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

/// 自定义预设行：选中圆圈图标 + 名称 + 删除（确认后删除）。
class _CustomPresetRow extends ConsumerWidget {
  const _CustomPresetRow({required this.preset, required this.state});

  final EqualizerCustomPreset preset;
  final EqualizerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final selected = state.selectedCustomPresetName == preset.name;
    return Row(
      children: [
        Expanded(
          child: GlassPressable(
            scale: 0.985,
            onTap: () =>
                ref.read(equalizerProvider.notifier).applyCustomPreset(preset),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: selected ? tokens.accent : tokens.secondary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      preset.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        12.5,
                        GlassFontWeight.medium,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        GlassIconButton(
          tooltip: l10n.deletePreset,
          icon: Icons.delete_outline_rounded,
          size: 30,
          iconSize: 15,
          foreground: tokens.secondary,
          onPressed: () async {
            final confirmed = await showGlassConfirm(
              context,
              title: l10n.deletePreset,
              message: preset.name,
              confirmLabel: l10n.delete,
              destructive: true,
            );
            if (!confirmed || !context.mounted) return;
            await ref
                .read(equalizerProvider.notifier)
                .deleteCustomPreset(preset);
          },
        ),
      ],
    );
  }
}

/// iOS `GlassSurface` 圆角 10 的 34pt 高按钮（保存 / 重置）；`label` 为空时为定宽纯图标按钮。
class _SurfaceButton extends StatelessWidget {
  const _SurfaceButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
    this.width,
    this.semanticsLabel,
  });

  final IconData icon;
  final String label;
  final bool accent;
  final VoidCallback onTap;
  final double? width;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final color = accent ? tokens.accent : tokens.secondary;
    final text = label.isNotEmpty;
    return GlassPressable(
      scale: 0.97,
      semanticsLabel: semanticsLabel,
      onTap: onTap,
      child: GlassPane(
        width: width,
        borderRadius: BorderRadius.circular(10),
        fill: tokens.chipFill,
        stroke: tokens.paneStroke,
        strokeWidth: 0.6,
        shadows: const [],
        padding: EdgeInsets.symmetric(horizontal: text ? 10 : 0, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, weight: 600, color: color),
            if (text) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    context,
                    12.5,
                    GlassFontWeight.medium,
                    color: color,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 10 段调节卡：每行「频率 + 增益值」+ 滑杆 + 刻度（iOS `bandsCard` / `equalizerBandRow`）。
class _BandsCard extends ConsumerWidget {
  const _BandsCard({required this.state});

  final EqualizerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.glass;
    final notifier = ref.read(equalizerProvider.notifier);
    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          for (var index = 0; index < EqualizerState.bandCount; index++) ...[
            if (index > 0) ...[
              const SizedBox(height: 12),
              Container(height: 0.7, color: tokens.hairline),
              const SizedBox(height: 12),
            ],
            _BandRow(
              frequency: EqualizerState.bandFrequencies[index],
              gain: index < state.bandGains.length ? state.bandGains[index] : 0,
              onChanged: (value) => notifier.setBandGain(index, value),
            ),
          ],
        ],
      ),
    );
  }
}

class _BandRow extends StatelessWidget {
  const _BandRow({
    required this.frequency,
    required this.gain,
    required this.onChanged,
  });

  final double frequency;
  final double gain;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Column(
      children: [
        Row(
          children: [
            Text(
              _frequencyLabel(frequency),
              style: GlassFont.of(context, 13, GlassFontWeight.medium),
            ),
            const Spacer(),
            Text(
              _gainText(gain),
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.semibold,
                color: gain.abs() > 0.01 ? tokens.accent : tokens.secondary,
                letterSpacing: 0,
                tabular: true,
              ),
            ),
          ],
        ),
        _GlassSlider(value: gain, onChanged: onChanged),
        const _ScaleLabels(),
      ],
    );
  }
}

/// ±12 dB、0.5 步进的强调色滑杆（iOS `Slider(... step: 0.5).tint(glassAmber)`）。
class _GlassSlider extends StatelessWidget {
  const _GlassSlider({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        year2023: true,
        trackHeight: 4,
        activeTrackColor: tokens.accent,
        inactiveTrackColor: tokens.label.withValues(alpha: 0.14),
        thumbColor: tokens.accent,
        overlayColor: tokens.accent.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 9,
          elevation: 2,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        showValueIndicator: ShowValueIndicator.never,
        padding: EdgeInsets.zero,
      ),
      child: Slider(
        value: value
            .clamp(-EqualizerState.maximumGain, EqualizerState.maximumGain)
            .toDouble(),
        min: -EqualizerState.maximumGain,
        max: EqualizerState.maximumGain,
        divisions: (EqualizerState.maximumGain * 4).round(),
        onChanged: onChanged,
      ),
    );
  }
}

class _ScaleLabels extends StatelessWidget {
  const _ScaleLabels();

  @override
  Widget build(BuildContext context) {
    final style = _scaleStyle(context.glass);
    return Row(
      children: [
        Text('-12 dB', style: style),
        const Spacer(),
        Text('0', style: style),
        const Spacer(),
        Text('+12 dB', style: style),
      ],
    );
  }
}

/// iOS alert 风格的预设名称弹窗：空名称不可提交；与其它自定义预设重名时提示 `presetNameExists`。
class _PresetNameDialog extends StatefulWidget {
  const _PresetNameDialog({
    required this.initialName,
    required this.existingNames,
  });

  final String initialName;
  final List<String> existingNames;

  @override
  State<_PresetNameDialog> createState() => _PresetNameDialogState();
}

class _PresetNameDialogState extends State<_PresetNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context);
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    final duplicate = widget.existingNames.any(
      (existing) =>
          existing.toLowerCase() == name.toLowerCase() &&
          existing != widget.initialName,
    );
    if (duplicate) {
      setState(() => _error = l10n.presetNameExists);
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.saveCustomPreset,
              textAlign: TextAlign.center,
              style: GlassFont.of(context, 17, GlassFontWeight.semibold),
            ),
            const SizedBox(height: 14),
            GlassPane(
              borderRadius: BorderRadius.circular(14),
              fill: tokens.chipFill,
              stroke: Colors.transparent,
              shadows: const [],
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                controller: _controller,
                autofocus: true,
                cursorColor: tokens.accent,
                style: GlassFont.of(
                  context,
                  15,
                  GlassFontWeight.regular,
                  letterSpacing: 0,
                ),
                decoration: InputDecoration(
                  hintText: l10n.presetName,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onSubmitted: (_) => _submit(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: GlassFont.of(
                  context,
                  12,
                  GlassFontWeight.regular,
                  color: tokens.danger,
                  letterSpacing: 0,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                ),
                Container(width: 1, height: 28, color: tokens.hairline),
                Expanded(
                  child: TextButton(
                    onPressed: _submit,
                    style: TextButton.styleFrom(foregroundColor: tokens.accent),
                    child: Text(
                      l10n.save,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
