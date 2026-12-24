import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'app_restarter.dart';
import 'common.dart';

/// Applies what the admin set on the server: must-update, maintenance,
/// blocked devices, "refresh apps" and the optional update prompt.
class RemoteControl extends StatefulWidget {
  const RemoteControl({super.key, required this.child});

  final Widget child;

  @override
  State<RemoteControl> createState() => _RemoteControlState();
}

class _RemoteControlState extends State<RemoteControl> with WidgetsBindingObserver {
  /// Versions already offered this run, so the prompt shows once each.
  static final _prompted = <String>{};

  Timer? _promptDelay;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _promptDelay?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle != AppLifecycleState.resumed) return;
    final state = AppScope.read(context);
    state.checkExpiry();
    state.sync();
  }

  void _afterBuild(AppState state) {
    if (state.restartRequested) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !state.restartRequested) return;
        state.acknowledgeRestart();
        AppRestarter.restart(context);
      });
      return;
    }
    final version = state.config.latestVersion;
    if (state.updateAvailable && !state.updateRequired && !_prompted.contains(version)) {
      _prompted.add(version);
      // Waits for the splash to finish before asking.
      _promptDelay = Timer(const Duration(seconds: 4), () {
        if (mounted) _showUpdatePrompt(state);
      });
    }
  }

  Future<void> _showUpdatePrompt(AppState state) {
    final message = state.config.updateMessage;
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.sheet,
        title: Text('Toleo jipya ${state.config.latestVersion}', style: uStyle(17, weight: FontWeight.w700)),
        content: Text(
          message.isEmpty ? 'Kuna toleo jipya la AyomaMax. Download sasa upate huduma bora.' : message,
          style: uStyle(12, color: AppColors.muted, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text('Baadaye', style: uStyle(12, color: AppColors.muted)),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _openUpdate(state);
            },
            child: Text('Download sasa', style: uStyle(12, weight: FontWeight.w700, color: AppColors.green)),
          ),
        ],
      ),
    );
  }

  Future<void> _openUpdate(AppState state) async {
    // AyomaStore is served from the API host, so it is the default download page.
    final link = state.config.updateUrl.isNotEmpty ? state.config.updateUrl : state.api?.baseUrl ?? '';
    final url = Uri.tryParse(link);
    var opened = false;
    if (url != null && url.hasScheme) {
      try {
        opened = await launchUrl(url, mode: LaunchMode.externalApplication);
      } catch (_) {
        opened = false;
      }
    }
    if (!opened && mounted) showAppToast(context, 'Imeshindikana kufungua kiungo cha kudownload');
  }

  Future<void> _openWhatsApp(AppState state) async {
    final message = Uri.encodeComponent(
      'Habari AyomaMax, akaunti yangu imezuiwa.\nNamba ya kifaa: ${state.deviceId}',
    );
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse('https://wa.me/${state.config.supportWhatsApp}?text=$message'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) showAppToast(context, 'Imeshindikana kufungua WhatsApp');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    _afterBuild(state);

    if (state.updateRequired) {
      return _UpdateRequiredScreen(
        version: state.config.latestVersion,
        message: state.config.updateMessage,
        wallpaperMode: state.wallpaperMode,
        onDownload: () => _openUpdate(state),
      );
    }
    if (state.config.maintenance) {
      final message = state.config.maintenanceMessage;
      return StatusScreen(
        icon: LucideIcons.wrench,
        title: 'Tunaboresha huduma',
        message: message.isEmpty
            ? 'AyomaMax iko kwenye matengenezo kwa muda mfupi. Tafadhali rudi baadaye.'
            : message,
        action: 'Jaribu tena',
        onAction: () => state.sync(force: true),
      );
    }
    if (state.blocked) {
      return StatusScreen(
        icon: LucideIcons.shieldBan,
        title: 'Akaunti imezuiwa',
        message: 'Kifaa hiki kimezuiwa kutumia AyomaMax. Wasiliana nasi kwa msaada.',
        action: 'Wasiliana nasi',
        onAction: () => _openWhatsApp(state),
        secondary: 'Jaribu tena',
        onSecondary: () => state.sync(force: true),
      );
    }
    return widget.child;
  }
}

/// Covers the whole app until the user installs the version the admin requires.
class _UpdateRequiredScreen extends StatelessWidget {
  const _UpdateRequiredScreen({
    required this.version,
    required this.message,
    required this.onDownload,
    this.wallpaperMode = false,
  });

  final String version;
  final String message;
  final VoidCallback onDownload;
  final bool wallpaperMode;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 24, 26, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          if (wallpaperMode)
                            Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                color: AppColors.green,
                              ),
                              child: const Icon(LucideIcons.sparkles, size: 38, color: AppColors.ink),
                            )
                          else
                            Image.asset('assets/brand/ayoma_logo.png', width: 230),
                          const SizedBox(height: 34),
                          Text(
                            version.isEmpty ? 'Kuna toleo jipya' : 'Toleo jipya $version',
                            textAlign: TextAlign.center,
                            style: uStyle(26, weight: FontWeight.w800, letterSpacing: -0.4),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            message.isEmpty
                                ? (wallpaperMode
                                    ? 'Toleo jipya linapatikana. Pakua sasa kuendelea.'
                                    : 'Toleo hili halitumiki tena. Download toleo jipya ili uendelee kutazama.')
                                : message,
                            textAlign: TextAlign.center,
                            style: uStyle(16, color: AppColors.text, height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Pressable(
                  onTap: onDownload,
                  semanticLabel: 'Download sasa',
                  child: Container(
                    height: 62,
                    decoration: BoxDecoration(color: AppColors.green, borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.download, size: 22, color: AppColors.ink),
                        const SizedBox(width: 10),
                        Text('Download sasa', style: uStyle(18, weight: FontWeight.w800, color: AppColors.ink)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen message used for maintenance and blocked states.
class StatusScreen extends StatefulWidget {
  const StatusScreen({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.onAction,
    this.secondary,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String action;
  final FutureOr<void> Function() onAction;
  final String? secondary;
  final FutureOr<void> Function()? onSecondary;

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  bool _busy = false;

  Future<void> _run(FutureOr<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.greenA(0.1),
                    border: Border.all(color: AppColors.greenA(0.3)),
                  ),
                  child: Icon(widget.icon, size: 34, color: AppColors.ink),
                ),
                const SizedBox(height: 22),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: uStyle(21, weight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Text(
                    widget.message,
                    textAlign: TextAlign.center,
                    style: uStyle(12, color: AppColors.muted, height: 1.7),
                  ),
                ),
                const SizedBox(height: 26),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: AppButton(
                    label: widget.action,
                    loading: _busy,
                    onTap: () => _run(widget.onAction),
                  ),
                ),
                if (widget.secondary != null) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _busy ? null : () => _run(widget.onSecondary!),
                    child: Text(widget.secondary!, style: uStyle(12, color: AppColors.muted)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
