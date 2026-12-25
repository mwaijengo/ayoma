import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';

const _offerGold = Color(0xFFFFC53D);
const _offerGoldDeep = Color(0xFFFF9F1C);

/// Smooth animated pointing finger that bounces toward a target CTA button,
/// complete with a subtle pulsing tap ring at the fingertip.
class AnimatedPointingFinger extends StatefulWidget {
  const AnimatedPointingFinger({
    super.key,
    this.color = _offerGold,
    this.size = 34,
  });

  final Color color;
  final double size;

  @override
  State<AnimatedPointingFinger> createState() => _AnimatedPointingFingerState();
}

class _AnimatedPointingFingerState extends State<AnimatedPointingFinger>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..repeat(reverse: true);

  late final Animation<double> _slide = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOutCubic,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size + 14,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _slide,
        builder: (context, child) {
          final dx = _slide.value * 7.5;
          final ringScale = 0.65 + _slide.value * 0.65;
          final ringOpacity = (0.15 + _slide.value * 0.55).clamp(0.0, 1.0);
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              Positioned(
                right: 0,
                child: Transform.scale(
                  scale: ringScale,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.color.withValues(alpha: ringOpacity),
                        width: 2,
                      ),
                      color: widget.color.withValues(alpha: ringOpacity * 0.22),
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(dx, 0),
                child: child,
              ),
            ],
          );
        },
        child: CustomPaint(
          size: Size(widget.size, widget.size * 0.78),
          painter: _PointingHandPainter(accent: widget.color),
        ),
      ),
    );
  }
}

/// Crisp vector pointing hand (pointing right) so it renders identically
/// across every Android device without depending on system emoji fonts.
class _PointingHandPainter extends CustomPainter {
  const _PointingHandPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Colors.white, Color.lerp(Colors.white, accent, 0.55)!],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.fill;

    final stroke = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    // Wrist cuff on the left.
    final cuff = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.02, h * 0.28, w * 0.16, h * 0.44),
      Radius.circular(h * 0.1),
    );
    final cuffPaint = Paint()..color = accent;
    canvas.drawRRect(cuff, cuffPaint);
    canvas.drawRRect(cuff, stroke);

    // Palm + pointing index finger extending right + curled lower fingers.
    final hand = Path()
      // Start top-left of palm near wrist
      ..moveTo(w * 0.18, h * 0.28)
      // Thumb curving up slightly
      ..quadraticBezierTo(w * 0.28, h * 0.06, w * 0.44, h * 0.12)
      ..quadraticBezierTo(w * 0.52, h * 0.15, w * 0.52, h * 0.25)
      // Extended index finger top edge
      ..lineTo(w * 0.88, h * 0.25)
      ..arcToPoint(
        Offset(w * 0.88, h * 0.45),
        radius: Radius.circular(h * 0.1),
      )
      // Index finger bottom edge back to knuckles
      ..lineTo(w * 0.60, h * 0.45)
      // Curled middle finger
      ..arcToPoint(
        Offset(w * 0.58, h * 0.60),
        radius: Radius.circular(h * 0.08),
      )
      // Curled ring finger
      ..arcToPoint(
        Offset(w * 0.53, h * 0.74),
        radius: Radius.circular(h * 0.08),
      )
      // Curled pinky + bottom of palm
      ..arcToPoint(
        Offset(w * 0.44, h * 0.86),
        radius: Radius.circular(h * 0.08),
      )
      ..lineTo(w * 0.25, h * 0.84)
      ..quadraticBezierTo(w * 0.18, h * 0.82, w * 0.18, h * 0.72)
      ..close();

    canvas.drawPath(hand, fill);
    canvas.drawPath(hand, stroke);

    // Subtle knuckle crease lines for readability.
    final crease = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.46, h * 0.53), Offset(w * 0.56, h * 0.53), crease);
    canvas.drawLine(Offset(w * 0.44, h * 0.67), Offset(w * 0.52, h * 0.67), crease);
  }

  @override
  bool shouldRepaint(_PointingHandPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

/// Live ticking countdown bar for an active offer.
class OfferCountdownRow extends StatefulWidget {
  const OfferCountdownRow({
    super.key,
    required this.endsAt,
    this.accent = _offerGold,
    this.compact = false,
    this.onExpired,
  });

  final DateTime endsAt;
  final Color accent;
  final bool compact;
  final VoidCallback? onExpired;

  @override
  State<OfferCountdownRow> createState() => _OfferCountdownRowState();
}

class _OfferCountdownRowState extends State<OfferCountdownRow> {
  Timer? _timer;
  bool _expiredNotified = false;

  Duration get _remaining {
    final left = widget.endsAt.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(OfferCountdownRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endsAt != widget.endsAt) {
      _expiredNotified = false;
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remaining == Duration.zero) {
        _timer?.cancel();
        if (!_expiredNotified) {
          _expiredNotified = true;
          widget.onExpired?.call();
        }
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rem = _remaining;
    final days = rem.inDays;
    final hours = rem.inHours % 24;
    final minutes = rem.inMinutes % 60;
    final seconds = rem.inSeconds % 60;
    String two(int v) => v.toString().padLeft(2, '0');

    final units = <(String, String)>[
      if (days > 0) ('$days', days == 1 ? 'SIKU' : 'SIKU'),
      (two(hours), 'SAA'),
      (two(minutes), 'DAK'),
      (two(seconds), 'SEK'),
    ];

    return Row(
      children: [
        if (!widget.compact) ...[
          Icon(LucideIcons.clock3, size: 13, color: widget.accent),
          const SizedBox(width: 5),
          Flexible(
            flex: 0,
            child: Text(
              'Muda wa ofa:',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: uStyle(
                9.5,
                weight: FontWeight.w700,
                color: const Color(0xFFD2D8D5),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Align(
            alignment: widget.compact
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: widget.compact
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < units.length; i++) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          ':',
                          style: uStyle(
                            widget.compact ? 11 : 12,
                            weight: FontWeight.w800,
                            color: widget.accent.withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                    _CountdownBox(
                      value: units[i].$1,
                      label: units[i].$2,
                      accent: widget.accent,
                      compact: widget.compact,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CountdownBox extends StatelessWidget {
  const _CountdownBox({
    required this.value,
    required this.label,
    required this.accent,
    required this.compact,
  });

  final String value;
  final String label;
  final Color accent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minWidth: compact ? 34 : 38),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 6,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: AppColors.backdrop.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: uStyle(
              compact ? 11.5 : 13,
              weight: FontWeight.w800,
              color: Colors.white,
              height: 1.05,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            style: uStyle(
              6.5,
              weight: FontWeight.w800,
              color: accent,
              letterSpacing: 0.4,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Eye-catching HomeScreen offer banner for free users, featuring an animated
/// pointing finger directed at the "Lipia kifurushi kwa bei ya ofa" element
/// and a live countdown timer for admin-published free or discount offers.
class HomeOfferBanner extends StatefulWidget {
  const HomeOfferBanner({
    super.key,
    required this.offer,
    required this.onGoToMalipo,
    required this.onOpenPlan,
  });

  final AppOffer offer;
  final VoidCallback onGoToMalipo;
  final ValueChanged<String> onOpenPlan;

  @override
  State<HomeOfferBanner> createState() => _HomeOfferBannerState();
}

class _HomeOfferBannerState extends State<HomeOfferBanner> {
  bool _claiming = false;
  bool _expired = false;

  Future<void> _handleTap() async {
    final offer = widget.offer;
    if (offer.isFree) {
      if (_claiming) return;
      HapticFeedback.mediumImpact();
      setState(() => _claiming = true);
      final state = AppScope.read(context);
      final result = await state.claimFreeOffer();
      if (!mounted) return;
      setState(() => _claiming = false);
      showAppToast(context, result.message);
      if (result.ok) {
        state.sync(force: true).ignore();
      }
      return;
    }

    HapticFeedback.selectionClick();
    if (offer.planId.isNotEmpty) {
      widget.onOpenPlan(offer.planId);
    } else {
      widget.onGoToMalipo();
    }
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    if (_expired || !offer.isActive) return const SizedBox.shrink();

    final isFree = offer.isFree;
    final accent = isFree ? AppColors.green : _offerGold;
    final ctaLabel = isFree
        ? 'Dai siku ${offer.freeDays} bure sasa'
        : 'Lipia kifurushi kwa bei ya ofa';

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isFree
                ? const [Color(0xFF1A3422), Color(0xFF132238)]
                : const [Color(0xFF2D2310), Color(0xFF142338)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: accent.withValues(alpha: 0.85),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.2),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Badge row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isFree ? LucideIcons.gift : LucideIcons.tag,
                          size: 11,
                          color: AppColors.ink,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            offer.badgeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: uStyle(
                              8.5,
                              weight: FontWeight.w900,
                              color: AppColors.ink,
                              letterSpacing: 0.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.backdrop.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.flame, size: 11, color: accent),
                      const SizedBox(width: 3),
                      Text(
                        'MUDA MFUPI',
                        style: uStyle(
                          7.5,
                          weight: FontWeight.w800,
                          color: accent,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Offer title & subtitle
            Text(
              offer.displayTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: uStyle(
                15,
                weight: FontWeight.w800,
                letterSpacing: -0.3,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              offer.displaySubtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: uStyle(
                10,
                weight: FontWeight.w600,
                color: const Color(0xFFC8D2CE),
                height: 1.35,
              ),
            ),
            const SizedBox(height: 11),
            // Live offer countdown
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.backdrop.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withValues(alpha: 0.22)),
              ),
              child: OfferCountdownRow(
                endsAt: offer.endsAt,
                accent: accent,
                onExpired: () {
                  if (mounted) setState(() => _expired = true);
                  AppScope.read(context).sync(force: true).ignore();
                },
              ),
            ),
            const SizedBox(height: 12),
            // Animated pointing finger directed at the offer CTA button
            Row(
              children: [
                AnimatedPointingFinger(color: accent, size: 34),
                const SizedBox(width: 6),
                Expanded(
                  child: Pressable(
                    onTap: _claiming ? null : _handleTap,
                    scale: 0.97,
                    semanticLabel: ctaLabel,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isFree
                              ? const [AppColors.green, Color(0xFF8BE024)]
                              : const [_offerGold, _offerGoldDeep],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.35),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_claiming) ...[
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Inawasha ofa...',
                              style: uStyle(
                                11.5,
                                weight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ] else ...[
                            Icon(
                              isFree ? LucideIcons.sparkles : LucideIcons.crown,
                              size: 15,
                              color: AppColors.ink,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  ctaLabel,
                                  maxLines: 1,
                                  style: uStyle(
                                    11.5,
                                    weight: FontWeight.w900,
                                    color: AppColors.ink,
                                    letterSpacing: -0.1,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              LucideIcons.chevronRight,
                              size: 15,
                              color: AppColors.ink,
                            ),
                          ],
                        ],
                      ),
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

/// Compact offer banner shown inside MalipoScreen when an admin offer is live.
class MalipoOfferStrip extends StatefulWidget {
  const MalipoOfferStrip({super.key, required this.offer});

  final AppOffer offer;

  @override
  State<MalipoOfferStrip> createState() => _MalipoOfferStripState();
}

class _MalipoOfferStripState extends State<MalipoOfferStrip> {
  bool _claiming = false;
  bool _expired = false;

  Future<void> _claim() async {
    if (_claiming) return;
    HapticFeedback.mediumImpact();
    setState(() => _claiming = true);
    final state = AppScope.read(context);
    final res = await state.claimFreeOffer();
    if (!mounted) return;
    setState(() => _claiming = false);
    showAppToast(context, res.message);
    if (res.ok) state.sync(force: true).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    if (_expired || !offer.isActive) return const SizedBox.shrink();
    final isFree = offer.isFree;
    final accent = isFree ? AppColors.green : _offerGold;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isFree
              ? const [Color(0xFF1A3422), Color(0xFF132238)]
              : const [Color(0xFF2B2210), Color(0xFF142338)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.75), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  offer.badgeLabel,
                  style: uStyle(
                    8,
                    weight: FontWeight.w900,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  offer.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uStyle(12, weight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          OfferCountdownRow(
            endsAt: offer.endsAt,
            accent: accent,
            onExpired: () {
              if (mounted) setState(() => _expired = true);
              AppScope.read(context).sync(force: true).ignore();
            },
          ),
          if (isFree) ...[
            const SizedBox(height: 10),
            AppButton(
              label: 'Dai siku ${offer.freeDays} za bure',
              icon: LucideIcons.gift,
              loading: _claiming,
              onTap: _claim,
            ),
          ],
        ],
      ),
    );
  }
}
