import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/features/diagnostics/environment_page.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('renders app, device, runtime and storage info from providers', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appBuildInfoProvider.overrideWith(
            (ref) async => const AppBuildInfo(
              appName: 'Glass Music',
              version: '0.1.10',
              buildNumber: '42',
            ),
          ),
          deviceEnvironmentProvider.overrideWith(
            (ref) async => const DeviceEnvironment(
              manufacturer: 'Google',
              model: 'Pixel 9',
              androidRelease: '16',
              sdkInt: 36,
              supportedAbis: ['arm64-v8a', 'armeabi-v7a'],
            ),
          ),
          storagePathsProvider.overrideWith(
            (ref) async => const StoragePaths(
              support: '/data/user/0/glass/files',
              documents: '/data/user/0/glass/app_flutter',
            ),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const EnvironmentPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('运行环境信息'), findsOneWidget);
    expect(find.text('v0.1.10'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('Google Pixel 9'), findsOneWidget);
    expect(find.text('Android 16 (API 36)'), findsOneWidget);
    expect(find.text('arm64-v8a, armeabi-v7a'), findsOneWidget);
    expect(find.textContaining('Dart '), findsOneWidget);
    expect(find.textContaining('JS '), findsOneWidget);
    expect(find.text('中文'), findsOneWidget);
    expect(
      find.text('/data/user/0/glass/files\n/data/user/0/glass/app_flutter'),
      findsOneWidget,
    );
    expect(find.text('复制全部'), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
  });
}
