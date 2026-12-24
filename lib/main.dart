import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'screens/app_shell.dart';
import 'screens/splash_screen.dart';
import 'services/api.dart';
import 'services/push.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'wallpapers/wallpaper_shell.dart';
import 'widgets/app_restarter.dart';
import 'widgets/remote_control.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PushService.registerBackgroundHandler();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.overlayStyle);
  // Only the player may rotate to landscape.
  SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);

  var version = '1.0.0';
  try {
    version = (await PackageInfo.fromPlatform()).version;
  } catch (_) {
    // Keeps the default; only used for update checks.
  }
  final baseUrl = configuredApiUrl();
  final platform = kIsWeb ? 'web' : defaultTargetPlatform.name;
  final state = await AppState.load(
    appVersion: version,
    api: (prefs, deviceId) => AyomaApi(
      baseUrl: baseUrl,
      deviceId: deviceId,
      prefs: prefs,
      appVersion: version,
      platform: platform,
    ),
  );
  runApp(AyomaApp(state: state));

  state.sync(force: true);
  state.startAutoSync();
  PushService.start(state);
}

class AyomaApp extends StatelessWidget {
  const AyomaApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.overlayStyle,
        child: AppRestarter(
          child: MaterialApp(
            title: 'AyomaMax',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark(),
            home: ColoredBox(
              color: AppColors.backdrop,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: const RemoteControl(
                    child: SplashGate(child: _AppModeRouter()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Switches cleanly between the live channels app and the standalone
/// unlimited wallpapers gallery based on the admin remote switch.
class _AppModeRouter extends StatelessWidget {
  const _AppModeRouter();

  @override
  Widget build(BuildContext context) {
    final wallpaperMode = AppScope.of(context).wallpaperMode;
    return wallpaperMode ? const WallpaperShell() : const AppShell();
  }
}
