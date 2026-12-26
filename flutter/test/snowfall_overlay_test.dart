import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/features/extras/snowfall_overlay.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpOverlay(
  WidgetTester tester, {
  required bool enabled,
  required bool reduceMotion,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({GlassPrefKeys.snowfall: enabled});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reduceMotion),
            child: const Scaffold(
              body: Stack(fit: StackFit.expand, children: [SnowfallOverlay()]),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Finder _snowPaint(Finder overlay) =>
    find.descendant(of: overlay, matching: find.byType(CustomPaint));

SnowfallPainter _painter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    _snowPaint(find.byType(SnowfallOverlay)),
  );
  return paint.painter! as SnowfallPainter;
}

void main() {
  testWidgets(
    'setting off renders only SizedBox.shrink (no painter, no ticker)',
    (tester) async {
      await _pumpOverlay(tester, enabled: false, reduceMotion: false);

      final overlay = find.byType(SnowfallOverlay);
      expect(overlay, findsOneWidget);
      expect(_snowPaint(overlay), findsNothing);
      expect(
        find.descendant(of: overlay, matching: find.byType(SizedBox)),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('setting on paints snow; reduced motion is static', (
    tester,
  ) async {
    await _pumpOverlay(tester, enabled: true, reduceMotion: true);

    final overlay = find.byType(SnowfallOverlay);
    expect(_snowPaint(overlay), findsOneWidget);
    var painter = _painter(tester);
    expect(painter.animate, isFalse);
    expect(painter.time, 0.0);
    // 没有启动动画控制器：没有逐帧回调。
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 1));
    painter = _painter(tester);
    expect(painter.time, 0.0);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('setting on animates when motion is allowed', (tester) async {
    await _pumpOverlay(tester, enabled: true, reduceMotion: false);

    expect(_snowPaint(find.byType(SnowfallOverlay)), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 120));
    final first = _painter(tester);
    expect(first.animate, isTrue);
    expect(first.time, greaterThan(0));
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 120));
    final second = _painter(tester);
    expect(second.time, greaterThan(first.time));

    // 卸载后控制器被释放（没有残留的逐帧回调）。
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
  });

  test('painter shouldRepaint only when its inputs change', () {
    SnowfallPainter make({double time = 0, bool animate = true}) =>
        SnowfallPainter(
          color: const Color(0xFFFFFFFF),
          animate: animate,
          time: time,
        );
    expect(make().shouldRepaint(make()), isFalse);
    expect(make(time: 1).shouldRepaint(make()), isTrue);
    expect(make(animate: false).shouldRepaint(make()), isTrue);
    expect(
      make().shouldRepaint(
        SnowfallPainter(color: const Color(0xFF000000), animate: true, time: 0),
      ),
      isTrue,
    );
  });

  group('flake generation', () {
    test('count is 40–60 and adapts to width', () {
      expect(snowflakeCountForWidth(1), 40);
      expect(snowflakeCountForWidth(400), 57);
      expect(snowflakeCountForWidth(4000), 60);
      expect(buildSnowflakesForWidth(400), hasLength(57));
      expect(buildSnowflakesForWidth(4000), hasLength(60));
    });

    test('is deterministic for the same width and seed', () {
      final a = buildSnowflakesForWidth(390);
      final b = buildSnowflakesForWidth(390);
      expect(a, hasLength(b.length));
      for (var i = 0; i < a.length; i++) {
        expect(a[i].layer, b[i].layer);
        expect(a[i].x0, b[i].x0);
        expect(a[i].y0, b[i].y0);
        expect(a[i].radius, b[i].radius);
        expect(a[i].speed, b[i].speed);
        expect(a[i].sway, b[i].sway);
        expect(a[i].phase, b[i].phase);
        expect(a[i].frequency, b[i].frequency);
        expect(a[i].opacity, b[i].opacity);
        expect(a[i].spin, b[i].spin);
        expect(a[i].flatten, b[i].flatten);
      }
      // 参数都在合理范围内。
      for (final flake in a) {
        expect(flake.x0, inInclusiveRange(0, 1));
        expect(flake.y0, inInclusiveRange(0, 1));
        expect(flake.radius, inInclusiveRange(1.0, 4.2));
        expect(flake.opacity, inInclusiveRange(0.35, 1.0));
        expect(flake.speed, inInclusiveRange(0.025, 0.121));
      }
    });

    test('uses three layers and only near/mid layers rotate', () {
      final flakes = buildSnowflakesForWidth(400);
      final layers = flakes.map((flake) => flake.layer).toSet();
      expect(layers, {0, 1, 2});
      for (final flake in flakes) {
        if (flake.layer == 0) {
          expect(flake.spin, 0);
          expect(flake.flatten, inInclusiveRange(0.85, 1.0));
        } else {
          expect(flake.spin.abs(), greaterThan(0));
          expect(flake.flatten, lessThan(0.9));
        }
      }
    });
  });
}
