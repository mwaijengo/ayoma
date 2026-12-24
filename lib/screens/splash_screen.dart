import 'dart:async';
import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_restarter.dart';

/// Shows [SplashScreen] over [child] for a moment, then fades it away.
/// The app builds underneath meanwhile, so images start loading early.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.child});

  static const duration = Duration(milliseconds: 2600);

  /// Shorter version used as a loader when switching tabs.
  static const quickDuration = Duration(milliseconds: 1500);

  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  Timer? _timer;
  late final bool _quick = AppRestarter.of(context).quick;
  bool _visible = true;
  bool _present = true;

  @override
  void initState() {
    super.initState();
    final minimum = Completer<void>();
    _timer = Timer(_quick ? SplashGate.quickDuration : SplashGate.duration, minimum.complete);
    final state = AppScope.maybeRead(context);
    Future.wait([minimum.future, if (state != null) state.waitForCatalog()]).then((_) {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_present)
          AbsorbPointer(
            absorbing: _visible,
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: Duration(milliseconds: _quick ? 300 : 450),
              curve: Curves.easeOut,
              onEnd: () => setState(() => _present = false),
              child: SplashScreen(quick: _quick),
            ),
          ),
      ],
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.quick = false});

  final bool quick;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.quick ? 1300 : 2200),
  )..forward();

  late final Animation<double> _logoIn = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, 0.45, curve: Curves.easeOutBack),
  );
  late final Animation<double> _taglineIn = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.42, 0.85, curve: Curves.easeOut),
  );

  @override
  void dispose() {
    _pulse.dispose();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final state = context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier;
    final pendingServer = state != null && state.online && !state.hasServerCatalog;
    final isWallpaper = state?.wallpaperMode == true;
    final version = state?.appVersion ?? '';
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final semanticLabel = pendingServer
        ? 'Inapakia'
        : isWallpaper
            ? 'Ayoma Wallpapers'
            : 'AyomaTv inafunguka';

    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: const Color(0xFF05070B),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Atmospheric background gradient tailored to the active app mode.
            _SplashBackdrop(
              pendingServer: pendingServer,
              isWallpaper: isWallpaper,
              pulse: _pulse,
            ),
            // Center brand centerpiece.
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeIn,
                  child: pendingServer
                      ? const _PendingCenterMark(key: ValueKey('pending'))
                      : FadeTransition(
                          key: ValueKey(isWallpaper ? 'wallpapers' : 'tv'),
                          opacity: _logoIn,
                          child: ScaleTransition(
                            scale: Tween(begin: 0.84, end: 1.0).animate(_logoIn),
                            child: isWallpaper
                                ? _AyomaWallpapersSplash(
                                    pulse: _pulse,
                                    taglineIn: _taglineIn,
                                  )
                                : _AyomaTvSplash(
                                    logoWidth: math.min(size.width * 0.62, 270.0),
                                    pulse: _pulse,
                                    taglineIn: _taglineIn,
                                  ),
                          ),
                        ),
                ),
              ),
            ),
            // Bottom sleek progress bar & subtle version stamp.
            Positioned(
              left: 0,
              right: 0,
              bottom: 42 + bottomInset,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 144,
                    height: 3.5,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: AnimatedBuilder(
                        animation: _intro,
                        builder: (context, _) {
                          final colors = isWallpaper
                              ? const [Color(0xFFA8EF3A), Color(0xFF38BDF8)]
                              : pendingServer
                                  ? const [Color(0xFF64748B), Color(0xFF94A3B8)]
                                  : const [Color(0xFFFF493F), Color(0xFFFF7A59)];
                          return DecoratedBox(
                            decoration: const BoxDecoration(
                              color: Color(0xFF1D2430),
                            ),
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: _intro.value.clamp(0.06, 1.0),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: colors),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if (version.isNotEmpty && !pendingServer) ...[
                    const SizedBox(height: 12),
                    Text(
                      'v$version',
                      style: uStyle(
                        10,
                        weight: FontWeight.w600,
                        color: const Color(0xFF5D6A7D),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplashBackdrop extends StatelessWidget {
  const _SplashBackdrop({
    required this.pendingServer,
    required this.isWallpaper,
    required this.pulse,
  });

  final bool pendingServer;
  final bool isWallpaper;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (context, _) {
        final glow = 0.14 + (pulse.value * 0.08);
        final primary = pendingServer
            ? const Color(0xFF334155)
            : isWallpaper
                ? const Color(0xFF38BDF8)
                : const Color(0xFFFF493F);
        final secondary = pendingServer
            ? const Color(0xFF1E293B)
            : isWallpaper
                ? const Color(0xFFA8EF3A)
                : const Color(0xFF1D4ED8);
        return Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF070B12), Color(0xFF040609)],
                ),
              ),
            ),
            Positioned(
              top: -90,
              left: -60,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      primary.withValues(alpha: glow),
                      primary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -110,
              right: -70,
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      secondary.withValues(alpha: glow),
                      secondary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PendingCenterMark extends StatelessWidget {
  const _PendingCenterMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF0E141E),
        border: Border.all(color: const Color(0xFF233044)),
      ),
      padding: const EdgeInsets.all(16),
      child: const CircularProgressIndicator(
        strokeWidth: 2.4,
        color: Color(0xFF94A3B8),
      ),
    );
  }
}

/// Pro broadcast splash centerpiece for TV / Channels mode: displays AyomaTv.
class _AyomaTvSplash extends StatelessWidget {
  const _AyomaTvSplash({
    required this.logoWidth,
    required this.pulse,
    required this.taglineIn,
  });

  final double logoWidth;
  final Animation<double> pulse;
  final Animation<double> taglineIn;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: Tween(begin: 1.0, end: 1.035).animate(
            CurvedAnimation(parent: pulse, curve: Curves.easeInOut),
          ),
          child: Image.asset(
            'assets/brand/ayoma_logo.png',
            width: logoWidth,
            filterQuality: FilterQuality.high,
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'AyomaTv',
              style: uStyle(
                30,
                weight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.9,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.red,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.red.withValues(alpha: 0.4),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                'LIVE HD',
                style: uStyle(
                  8.5,
                  weight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FadeTransition(
          opacity: taglineIn,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Text(
              'Mpira  •  Filamu  •  Burudani',
              style: uStyle(
                11,
                weight: FontWeight.w700,
                color: const Color(0xFFD6DEE8),
                letterSpacing: 0.7,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Pro gallery splash centerpiece for Wallpapers-only mode: displays Ayoma Wallpapers.
class _AyomaWallpapersSplash extends StatelessWidget {
  const _AyomaWallpapersSplash({
    required this.pulse,
    required this.taglineIn,
  });

  final Animation<double> pulse;
  final Animation<double> taglineIn;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: Tween(begin: 1.0, end: 1.04).animate(
            CurvedAnimation(parent: pulse, curve: Curves.easeInOut),
          ),
          child: SizedBox(
            width: 112,
            height: 112,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.rotate(
                  angle: -0.18,
                  child: Container(
                    width: 74,
                    height: 92,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF6366F1), Color(0xFF38BDF8)],
                      ),
                    ),
                  ),
                ),
                Transform.rotate(
                  angle: 0.14,
                  child: Container(
                    width: 74,
                    height: 92,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: const LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [Color(0xFFA8EF3A), Color(0xFF0EA5E9)],
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 82,
                  height: 82,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    color: const Color(0xFF0B111A),
                    border: Border.all(
                      color: const Color(0xFFA8EF3A).withValues(alpha: 0.65),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.32),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFA8EF3A), Color(0xFF38BDF8)],
                    ).createShader(bounds),
                    child: const Icon(
                      LucideIcons.sparkles,
                      size: 38,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Color(0xFFE2F9B8), Color(0xFF93E5FF)],
          ).createShader(bounds),
          child: Text(
            'Ayoma Wallpapers',
            textAlign: TextAlign.center,
            style: uStyle(
              29,
              weight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.9,
            ),
          ),
        ),
        const SizedBox(height: 10),
        FadeTransition(
          opacity: taglineIn,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF101926),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: AppColors.green.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              '4K  •  AMOLED  •  UNLIMITED',
              style: uStyle(
                10,
                weight: FontWeight.w800,
                color: AppColors.green,
                letterSpacing: 1.1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
