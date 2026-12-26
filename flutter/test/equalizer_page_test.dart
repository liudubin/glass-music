import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/features/equalizer/equalizer_page.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/equalizer/equalizer_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 固定状态的均衡器控制器（跳过设备探测与持久化到 SharedPreferences 的依赖）。
class _FakeEqualizer extends EqualizerController {
  _FakeEqualizer(this.initial);

  final EqualizerState initial;

  @override
  EqualizerState build() => initial;
}

/// GlassLoader 的声波动画无限循环，pumpAndSettle 会超时；这里只推进到过渡动画结束。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _pump(WidgetTester tester, EqualizerState state) async {
  // 页面较长：放大测试画布，让 ListView 一次性布局出全部 10 段滑杆
  tester.view.physicalSize = const Size(800, 6000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        equalizerProvider.overrideWith(() => _FakeEqualizer(state)),
      ],
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const EqualizerPage(),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('设备探测完成前显示加载态', (tester) async {
    await _pump(tester, const EqualizerState(probed: false));
    expect(find.byType(GlassLoader), findsWidgets);
    expect(find.byType(GlassSwitch), findsNothing);
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('设备不支持均衡器时显示 eqUnsupported，不渲染任何控件', (tester) async {
    await _pump(tester, const EqualizerState(supported: false, probed: true));
    expect(find.text('当前设备不支持均衡器'), findsOneWidget);
    expect(find.byType(GlassSwitch), findsNothing);
    expect(find.byType(Slider), findsNothing);
    expect(find.text('前置增益'), findsNothing);
  });

  testWidgets('支持时渲染开关 / 预设胶囊 / 自定义预设 / 前级 + 10 段滑杆', (tester) async {
    await _pump(
      tester,
      EqualizerState(
        isEnabled: true,
        supported: true,
        probed: true,
        bandGains: EqualizerPreset.bass.gains!.toList(),
        selectedPreset: EqualizerPreset.bass,
        preampGain: 3,
        deviceBandFrequencies: const [60, 230, 910, 3600, 14000],
        customPresets: const [
          EqualizerCustomPreset(
            id: 'p1',
            name: '夜听',
            gains: [1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
            preampGain: 0,
          ),
        ],
      ),
    );
    // 页面标题 + 启用开关（已开启）
    expect(find.text('均衡器'), findsWidgets);
    final toggle = tester.widget<GlassSwitch>(find.byType(GlassSwitch));
    expect(toggle.value, isTrue);

    // 前级 1 根 + 10 段 = 11 根滑杆
    expect(find.byType(Slider), findsNWidgets(11));
    expect(find.text('前置增益'), findsOneWidget);
    // 前级 +3 dB 与低音增强第 2 段 +3 dB
    expect(find.text('+3.0 dB'), findsNWidgets(2));
    // 频响预览轴标注 + 频段行
    expect(find.text('31 Hz'), findsNWidgets(2));
    expect(find.text('16 kHz'), findsNWidgets(2));
    expect(find.text('1 kHz'), findsNWidgets(2));
    // 低音增强第 0 段 +6 dB
    expect(find.text('+6.0 dB'), findsOneWidget);

    // 内置预设胶囊（中文显示名；当前选中的「低音增强」同时出现在右上角当前预设标签上）+ 自定义预设列表
    expect(find.text('低音增强'), findsNWidgets(2));
    expect(find.text('默认'), findsOneWidget);
    expect(find.text('电子'), findsOneWidget);
    expect(find.text('自定义预设'), findsOneWidget);
    expect(find.text('夜听'), findsOneWidget);
    // 自定义预设未被选中时不显示「自定义」胶囊
    expect(find.text('自定义'), findsNothing);

    expect(find.text('保存为自定义预设'), findsOneWidget);
    // 重置为纯图标按钮，仅通过语义标签暴露
    expect(find.byIcon(Icons.restart_alt_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('重置'), findsOneWidget);
  });

  testWidgets('点击「重置」恢复默认预设并清零前级', (tester) async {
    await _pump(
      tester,
      EqualizerState(
        supported: true,
        probed: true,
        bandGains: EqualizerPreset.rock.gains!.toList(),
        selectedPreset: EqualizerPreset.rock,
        preampGain: 4,
      ),
    );
    // 摇滚预设第 0 / 8 段均为 +5 dB
    expect(find.text('+5.0 dB'), findsNWidgets(2));
    await tester.tap(find.byIcon(Icons.restart_alt_rounded));
    await _settle(tester);
    expect(find.text('+5.0 dB'), findsNothing);
    expect(find.text('+4.0 dB'), findsNothing);
    // 10 段 + 前级全部归零
    expect(find.text('+0.0 dB'), findsNWidgets(11));
  });

  testWidgets('保存自定义预设：重名提示 presetNameExists，新名称保存后出现在列表', (tester) async {
    await _pump(
      tester,
      EqualizerState(
        supported: true,
        probed: true,
        bandGains: EqualizerPreset.pop.gains!.toList(),
        selectedPreset: EqualizerPreset.pop,
        customPresets: const [
          EqualizerCustomPreset(
            id: 'p1',
            name: '夜听',
            gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
            preampGain: 0,
          ),
        ],
      ),
    );
    await tester.tap(find.byIcon(Icons.save_alt_rounded));
    await _settle(tester);
    // 按钮文案 + 弹窗标题
    expect(find.text('保存为自定义预设'), findsNWidgets(2));
    expect(find.text('预设名称'), findsOneWidget);

    // 与已有自定义预设重名 → 弹窗内提示
    await tester.enterText(find.byType(TextField), '夜听');
    await tester.tap(find.text('保存'));
    await _settle(tester);
    expect(find.text('已有同名预设'), findsOneWidget);
    expect(find.text('预设名称'), findsOneWidget);

    // 新名称 → 保存并关闭弹窗，列表出现新预设并选中
    await tester.enterText(find.byType(TextField), '午后');
    await tester.tap(find.text('保存'));
    await _settle(tester);
    expect(find.text('已有同名预设'), findsNothing);
    // 列表新行 + 右上角「当前预设」标签
    expect(find.text('午后'), findsNWidgets(2));
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    // 选中的是自定义预设 → 出现「自定义」胶囊
    expect(find.text('自定义'), findsOneWidget);
  });

  testWidgets('删除自定义预设需确认', (tester) async {
    await _pump(
      tester,
      EqualizerState(
        supported: true,
        probed: true,
        selectedPreset: EqualizerPreset.custom,
        selectedCustomPresetName: '夜听',
        customPresets: const [
          EqualizerCustomPreset(
            id: 'p1',
            name: '夜听',
            gains: [2, 2, 2, 2, 2, 2, 2, 2, 2, 2],
            preampGain: 1,
          ),
        ],
      ),
    );
    // 当前预设标签 + 自定义预设行
    expect(find.text('夜听'), findsNWidgets(2));
    expect(find.text('自定义'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await _settle(tester);
    expect(find.text('删除预设'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await _settle(tester);
    expect(find.text('夜听'), findsNothing);
    expect(find.text('自定义预设'), findsNothing);
    // 删除后仍处于「自定义」调节状态：胶囊 + 当前预设标签
    expect(find.text('自定义'), findsNWidgets(2));
  });
}
