import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/catalog.dart';
import '../services/api.dart';
import '../services/native_player.dart';
import '../services/web_page_player.dart';
import '../services/youtube_player.dart';
import '../state/app_state.dart';
import 'payment_sheet.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

Future<void> openPlayer(BuildContext context, Channel channel) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => PlayerScreen(channel: channel),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.channel});

  final Channel channel;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with WidgetsBindingObserver {
  late final AppState _settings = AppScope.read(context);
  bool _playing = true;
  late bool _muted = _settings.startMuted;
  bool _landscape = false;
  bool _fill = true;
  bool _controlsVisible = true;
  Timer? _hideTimer;

  StreamPlayer? _player;
  StreamSubscription<PlayerEvent>? _events;
  double? _aspectRatio;

  /// Height of the video that is actually playing, shown in the quality badge.
  int? _videoHeight;
  bool _loading = false;
  bool _buffering = false;
  String? _error;
  String? _errorLink;
  bool _needsPayment = false;
  Map<String, String> _pageHeaders = const {};

  bool get _useNative =>
      NativePlayer.supported &&
      _settings.api != null &&
      widget.channel.id != null;

  bool get _busy =>
      _error == null && (_loading || (_player != null && _buffering));

  /// "Auto" lets ABR climb (native starts near 360p); data saver caps at 360p.
  int get _maxHeight => _settings.quality == VideoQuality.auto
      ? (_settings.dataSaver ? VideoQuality.p360.maxHeight : 0)
      : _settings.quality.maxHeight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (_settings.autoLandscape) _setLandscape(true);
    _scheduleHide();
    if (_useNative) _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _closePlayer();
    _restorePortrait();
    super.dispose();
  }

  void _restorePortrait() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
  }

  /// Rotates back to portrait before the page animates away, so the rest of
  /// the app never shows sideways.
  void _close() {
    _landscape = false;
    _restorePortrait();
    Navigator.of(context).pop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _player?.pause();
    } else if (state == AppLifecycleState.resumed && _playing) {
      _player?.play();
    }
  }

  /// [fresh] skips the cached stream details, e.g. after a playback error.
  Future<void> _open({bool fresh = false}) async {
    _closePlayer();
    setState(() {
      _loading = true;
      _error = null;
      _errorLink = null;
      _needsPayment = false;
      _aspectRatio = null;
      _videoHeight = null;
    });
    try {
      final playback = await _settings.api!.playback(
        widget.channel.id!,
        fresh: fresh,
      );
      if (!mounted) return;
      _pageHeaders = {
        for (final e in ((playback['headers'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}',
      };
      final youtube = YoutubeSource.parse('${playback['url'] ?? ''}');
      // A website's player page (`…/watch.php`) goes straight to the web player; admins can
      // still force the native player for such a link by choosing a stream type other than auto.
      final page = '${playback['streamType'] ?? 'auto'}' == 'auto' ? WebPagePlayer.gatewayUrl('${playback['url'] ?? ''}') : null;
      final StreamPlayer player = youtube != null
          ? await YoutubeEmbedPlayer.open(youtube, muted: _muted)
          : page != null
          ? WebPagePlayer(page, headers: _pageHeaders, muted: _muted)
          : await NativePlayer.open(
              playback,
              maxHeight: _maxHeight,
              muted: _muted,
            );
      if (!mounted) {
        player.dispose();
        return;
      }
      _player = player;
      _events = player.events.listen(_onEvent);
      NativePlayer.keepScreenOn(true);
      setState(() {
        _loading = false;
        _buffering = true;
        _playing = true;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 402 || e.status == 403 || e.status == 404) _settings.sync(force: true);
      setState(() {
        _loading = false;
        _error = e.message;
        _needsPayment = _settings.paymentsEnabled && e.status == 402;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Imeshindikana kufungua kicheza video. Jaribu tena.';
      });
    }
  }

  void _closePlayer() {
    _events?.cancel();
    _events = null;
    _player?.dispose();
    _player = null;
    NativePlayer.keepScreenOn(false);
  }

  void _onEvent(PlayerEvent event) {
    if (!mounted) return;
    switch (event) {
      case PlayerStateEvent(:final buffering, :final ended):
        setState(() => _buffering = buffering);
        if (ended) _player?.retry();
      case PlayerSizeEvent():
        setState(() {
          _aspectRatio = event.aspectRatio;
          _videoHeight = _player is NativePlayer ? event.height : null;
        });
      case PlayerErrorEvent(code: 'WEB_PAGE', :final detail):
        _showWebPage(detail);
      case PlayerErrorEvent():
        NativePlayer.keepScreenOn(false);
        setState(() {
          _error = event.message;
          _errorLink = event.openUrl;
        });
      case PlayerMetadataEvent():
        break;
    }
  }

  /// The link is a website's player page, so show that page instead of a stream.
  void _showWebPage(String url) {
    _closePlayer();
    final player = WebPagePlayer(url, headers: _pageHeaders, muted: _muted);
    _player = player;
    _events = player.events.listen(_onEvent);
    NativePlayer.keepScreenOn(true);
    setState(() => _buffering = true);
  }

  Future<void> _openErrorLink() async {
    final link = Uri.tryParse(_errorLink ?? '');
    if (link == null) return;
    final opened = await launchUrl(link, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!opened && mounted) showAppToast(context, 'Imeshindikana kufungua YouTube');
  }

  Future<void> _onErrorAction() async {
    if (!_needsPayment) return _open(fresh: true);
    final activated = await showPaymentSheet(
      context,
      _settings.catalog.recommendedPlan,
    );
    if (activated && mounted) _open(fresh: true);
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!_playing || !_settings.autoHideControls) return;
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHide();
  }

  void _togglePlay() {
    HapticFeedback.selectionClick();
    setState(() => _playing = !_playing);
    if (_playing) {
      _player?.play();
    } else {
      _player?.pause();
    }
    if (_player != null) NativePlayer.keepScreenOn(_playing);
    _scheduleHide();
  }

  void _toggleLandscape() {
    HapticFeedback.selectionClick();
    setState(() => _setLandscape(!_landscape));
    _scheduleHide();
  }

  void _setLandscape(bool value) {
    _landscape = value;
    SystemChrome.setPreferredOrientations(
      value
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const [DeviceOrientation.portraitUp],
    );
  }

  @override
  Widget build(BuildContext context) {
    final channel = widget.channel;
    final padding = MediaQuery.paddingOf(context);
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final edge = isLandscape ? 12.0 : 18.0;
    final isWebPage = _player is WebPagePlayer;

    final stack = Stack(
      fit: StackFit.expand,
      children: [
        if (_player != null && _aspectRatio != null)
          isLandscape && _fill
              // Stretches to every edge so nothing is cropped.
              ? SizedBox.expand(child: _player!.view)
              : Center(
                  child: AspectRatio(
                    aspectRatio: _aspectRatio!,
                    child: _player!.view,
                  ),
                )
        else
          const ColoredBox(color: Colors.black),
        if (!isWebPage) ...[
          AnimatedOpacity(
            opacity: _playing ? 0 : 0.28,
            duration: const Duration(milliseconds: 250),
            child: const IgnorePointer(
              child: ColoredBox(color: Colors.black),
            ),
          ),
          AnimatedOpacity(
            opacity: _controlsVisible ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: IgnorePointer(
              child: Column(
                children: [
                  Container(
                    height: (isLandscape ? 72 : 96) + padding.top,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.65),
                          Colors.black.withValues(alpha: 0.25),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    height: (isLandscape ? 88 : 114) + padding.bottom,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.72),
                          Colors.black.withValues(alpha: 0.28),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (isWebPage)
          // For interactive web players, only float compact corner controls
          // so every button inside the WebView (including channel switcher)
          // remains unobstructed and directly clickable.
          Positioned(
            top: edge + padding.top,
            left: edge + padding.left,
            right: edge + padding.right,
            child: Row(
              children: [
                CircleIconButton(
                  icon: LucideIcons.chevronLeft,
                  iconSize: 22,
                  label: 'Funga',
                  onTap: _close,
                ),
                const Spacer(),
                if (isLandscape) ...[
                  CircleIconButton(
                    icon: _fill ? LucideIcons.shrink : LucideIcons.expand,
                    iconSize: 18,
                    label: _fill ? 'Picha nzima' : 'Jaza skrini',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _fill = !_fill);
                    },
                  ),
                  const SizedBox(width: 8),
                ],
                CircleIconButton(
                  icon: _landscape
                      ? LucideIcons.minimize2
                      : LucideIcons.maximize2,
                  iconSize: 18,
                  label: _landscape ? 'Skrini wima' : 'Skrini ya mlalo',
                  onTap: _toggleLandscape,
                ),
              ],
            ),
          )
        else
          AnimatedOpacity(
            opacity: _controlsVisible ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: IgnorePointer(
              ignoring: !_controlsVisible,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        edge + padding.left,
                        edge + padding.top,
                        edge + padding.right,
                        edge,
                      ),
                      child: Row(
                        children: [
                          CircleIconButton(
                            icon: LucideIcons.chevronLeft,
                            iconSize: 24,
                            label: 'Funga',
                            onTap: _close,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  channel.name,
                                  style: uStyle(
                                    14,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const LiveDot(size: 5, ring: false),
                                    const SizedBox(width: 5),
                                    Text(
                                      'MUBASHARA',
                                      style: uStyle(
                                        9,
                                        color: const Color(0xFFD1D5D3),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.42),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Text(
                              _videoHeight != null && _videoHeight! > 0
                                  ? '${_videoHeight}p'
                                  : AppScope.of(context).effectiveQuality.badge,
                              style: uStyle(8, weight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!_busy && _error == null)
                    Center(
                      child: Pressable(
                        onTap: _togglePlay,
                        scale: 0.92,
                        semanticLabel: _playing ? 'Simamisha' : 'Cheza',
                        child: Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black.withValues(alpha: 0.48),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.85),
                              width: 1.5,
                            ),
                          ),
                          child: _playing
                              ? Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _bar(),
                                    const SizedBox(width: 7),
                                    _bar(),
                                  ],
                                )
                              : const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 36,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        edge + padding.left,
                        edge,
                        edge + padding.right,
                        (isLandscape ? 14 : 22) + padding.bottom,
                      ),
                      child: Column(
                        children: [
                          Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: AppColors.red,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _muted = !_muted);
                                  _player?.setMuted(_muted);
                                  _scheduleHide();
                                },
                                child: Row(
                                  children: [
                                    Icon(
                                      _muted
                                          ? LucideIcons.volumeX
                                          : LucideIcons.volume2,
                                      size: 21,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      'MUBASHARA',
                                      style: uStyle(
                                        9,
                                        weight: FontWeight.w700,
                                        color: const Color(0xFFFF5A52),
                                        letterSpacing: 0.45,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              if (isLandscape) ...[
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _fill = !_fill);
                                    _scheduleHide();
                                  },
                                  child: Row(
                                    children: [
                                      Icon(
                                        _fill
                                            ? LucideIcons.shrink
                                            : LucideIcons.expand,
                                        size: 21,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 7),
                                      Text(
                                        _fill ? 'Picha nzima' : 'Jaza skrini',
                                        style: uStyle(9),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 22),
                              ],
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _toggleLandscape,
                                child: Row(
                                  children: [
                                    Icon(
                                      _landscape
                                          ? LucideIcons.minimize2
                                          : LucideIcons.maximize2,
                                      size: 21,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      _landscape
                                          ? 'Skrini wima'
                                          : 'Skrini ya mlalo',
                                      style: uStyle(9),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_busy)
          const IgnorePointer(
            child: Center(
              child: SizedBox(
                width: 46,
                height: 46,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: AppColors.green,
                ),
              ),
            ),
          ),
        if (_error != null)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _needsPayment
                              ? LucideIcons.crown
                              : LucideIcons.triangleAlert,
                          size: 34,
                          color: _needsPayment
                              ? AppColors.green
                              : const Color(0xFFFF5A52),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: uStyle(12, height: 1.6),
                        ),
                        const SizedBox(height: 16),
                        AppButton(
                          label: _needsPayment ? 'Lipia sasa' : 'Jaribu tena',
                          icon: _needsPayment
                              ? LucideIcons.crown
                              : LucideIcons.refreshCw,
                          onTap: _onErrorAction,
                        ),
                        if (_errorLink != null) ...[
                          const SizedBox(height: 8),
                          AppButton(
                            label: 'Fungua YouTube',
                            icon: LucideIcons.externalLink,
                            ghost: true,
                            onTap: _openErrorLink,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    return PopScope(
      canPop: false,
      // Back leaves landscape first; a second back closes the player.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_landscape) {
          _toggleLandscape();
        } else {
          _close();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: isWebPage
            ? stack
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                child: stack,
              ),
      ),
    );
  }

  Widget _bar() => Container(
    width: 5,
    height: 23,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(3),
    ),
  );
}
