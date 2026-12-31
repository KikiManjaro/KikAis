import 'dart:async';
import 'dart:io';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'app_settings.dart';
import 'boatmanager.dart';
import 'changelog.dart';
import 'l10n/generated/app_localizations.dart';
import 'l10n_ext.dart';
import 'message_stats.dart';
import 'onboarding/onboarding_tour.dart';
import 'swipper.dart';
import 'themes.dart';
import 'update_notifier.dart';
import 'window_always_on_top.dart';

const _appcastUrl = 'https://kikimanjaro.github.io/KikAis/appcast.xml';

void _scheduleStartupRepaints() {
  void request() => WidgetsBinding.instance.scheduleFrame();
  request();
  for (final delay in const [
    Duration(milliseconds: 200),
    Duration(milliseconds: 800),
    Duration(seconds: 2),
  ]) {
    Timer(delay, request);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final stats = MessageStats();
  final boatManager = BoatManager(stats: stats);
  await boatManager.startDecoder();

  final settings = AppSettings();
  await settings.load();

  final packageInfo = await PackageInfo.fromPlatform();
  final currentVersion = packageInfo.version;
  final version = packageInfo.buildNumber.isEmpty
      ? packageInfo.version
      : '${packageInfo.version}+${packageInfo.buildNumber}';

  final changelogPrompt = resolveChangelogPrompt(
    currentVersion: currentVersion,
    seenVersion: settings.changelogSeenVersion,
    hasCompletedOnboarding: settings.onboardingVersion >= kOnboardingVersion,
  );
  if (settings.changelogSeenVersion != currentVersion) {
    await settings.saveChangelogSeenVersion(currentVersion);
  }

  final updateNotifier = UpdateNotifier();
  // Auto-update is only meaningful for the installed app. The portable
  // self-extracting exe runs from a temporary directory, so skip it there.
  final exePath = Platform.resolvedExecutable.toLowerCase();
  final updatesSupported =
      !kDebugMode &&
      !exePath.startsWith(Directory.systemTemp.path.toLowerCase());
  // Fire-and-forget: the updater talks to a remote appcast on a native thread
  // and must never delay the first frame (a hung call would keep the window
  // blank). [UpdateNotifier.initialize] also enforces an internal timeout.
  unawaited(
    updateNotifier.initialize(
      _appcastUrl,
      supported: updatesSupported,
      currentVersion: currentVersion,
    ),
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: boatManager),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: stats),
        ChangeNotifierProvider.value(value: updateNotifier),
      ],
      child: MyApp(version: version, changelogPrompt: changelogPrompt),
    ),
  );

  doWhenWindowReady(() {
    appWindow.minSize = const Size(640, 480);
    appWindow.size = const Size(1024, 810);
    appWindow.alignment = Alignment.center;
    appWindow.title = 'KikAis';
    appWindow.show();
    // The first frame was rasterized before the final size and show; under
    // Impeller debug runs a missed present after that resize leaves the
    // window white until the next frame. Ask for a few early composites.
    _scheduleStartupRepaints();
    if (settings.alwaysOnTop) {
      WindowAlwaysOnTop.setPinned(true);
    }
  });
}

class MyApp extends StatelessWidget {
  final String version;
  final ChangelogPrompt? changelogPrompt;

  const MyApp({super.key, required this.version, this.changelogPrompt});

  @override
  Widget build(BuildContext context) {
    final localeCode = context.select<AppSettings, String?>(
      (s) => s.localeCode,
    );
    final appTheme = context.select<AppSettings, AppTheme>((s) => s.appTheme);

    // Null means "follow the operating system"; otherwise the selected code.
    final Locale? locale = localeCode == null
        ? null
        : Locale(resolveSystemLocaleCode(Locale(localeCode)));

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'KikAis',
      onGenerateTitle: (context) => 'KikAis',
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildAppTheme(appTheme),
      themeMode: ThemeMode.light,
      // Rebuilding the whole desktop tree for every animation tick makes a
      // theme change feel like a freeze; apply it in one frame instead.
      themeAnimationDuration: Duration.zero,
      home: SwipperUi(version: version, changelogPrompt: changelogPrompt),
    );
  }
}
