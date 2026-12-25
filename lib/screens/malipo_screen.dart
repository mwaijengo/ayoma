import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/catalog.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/offer_widgets.dart';

class MalipoScreen extends StatelessWidget {
  const MalipoScreen({super.key, required this.onSelectPlan});

  final ValueChanged<Plan> onSelectPlan;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.paymentsEnabled) return const SizedBox.shrink();
    final subscription = state.subscription;
    final catalog = state.catalog;
    final plans = catalog.plans;
    final selectedId = subscription?.id ?? catalog.recommendedPlan.id;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VIFURUSHI',
                        style: uStyle(
                          8,
                          weight: FontWeight.w800,
                          color: AppColors.green,
                          letterSpacing: 0.96,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Malipo',
                        style: uStyle(
                          25,
                          weight: FontWeight.w800,
                          letterSpacing: -1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (subscription == null)
                  Pressable(
                    onTap: () => _openVideoGuide(
                      context,
                      state: state,
                      recommendedPlan: catalog.recommendedPlan,
                      onStartPayment: () => onSelectPlan(catalog.recommendedPlan),
                    ),
                    scale: 0.94,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.green.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.green.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.play_circle_filled_rounded,
                            size: 16,
                            color: AppColors.green,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Jinsi ya kulipia',
                            style: uStyle(
                              9.5,
                              weight: FontWeight.w800,
                              color: AppColors.green,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.shieldCheck,
                          size: 15,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Salama',
                          style: uStyle(
                            9,
                            weight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            if (state.activeOffer != null)
              MalipoOfferStrip(offer: state.activeOffer!),
            _CurrentPlanCard(
              subscription: subscription,
              onExtend: () => onSelectPlan(
                catalog.planById(subscription?.id) ?? catalog.recommendedPlan,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 20, 2, 11),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      subscription != null
                          ? 'Badilisha au ongeza muda'
                          : 'Chagua kifurushi',
                      style: uStyle(16, weight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    'Sitisha wakati wowote',
                    style: uStyle(8, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            _PlanGrid(
              plans: plans,
              recommendedIndex: catalog.recommendedIndex,
              selectedId: selectedId,
              onSelectPlan: onSelectPlan,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(3, 18, 3, 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    LucideIcons.shieldCheck,
                    size: 18,
                    color: AppColors.dim,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Malipo salama na rahisi',
                          style: uStyle(
                            8,
                            weight: FontWeight.w700,
                            color: const Color(0xFF8F9995),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Kifurushi chako kimeunganishwa na simu hii.',
                          style: uStyle(7, color: AppColors.dim),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _openVideoGuide(
    BuildContext context, {
    required AppState state,
    required Plan recommendedPlan,
    required VoidCallback onStartPayment,
  }) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PaymentVideoGuideSheet(
        recommendedPlan: recommendedPlan,
        onStartPayment: onStartPayment,
        onWhatsAppHelp: () => _openWhatsAppHelp(context, state),
      ),
    );
  }

  static Future<void> _openWhatsAppHelp(
    BuildContext context,
    AppState state,
  ) async {
    final phone = state.config.supportWhatsApp.replaceAll(RegExp(r'\D'), '');
    final msg = Uri.encodeComponent(
      'Habari AyomaMax, naomba msaada wa kulipia kifurushi. ID ya kifaa changu ni ${state.deviceId}.',
    );
    final uri = Uri.parse('https://wa.me/$phone?text=$msg');
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!opened && context.mounted) {
      showAppToast(context, 'Imeshindikana kufungua WhatsApp.');
    }
  }
}

class _CurrentPlanCard extends StatelessWidget {
  const _CurrentPlanCard({required this.subscription, required this.onExtend});

  final Plan? subscription;
  final VoidCallback onExtend;

  @override
  Widget build(BuildContext context) {
    final active = subscription != null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          GlowCard(
            radius: 16,
            padding: const EdgeInsets.all(13),
            borderColor: AppColors.green,
            color: AppColors.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const CrownOrb(size: 32, iconSize: 16),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'KIFURUSHI CHAKO',
                            style: uStyle(
                              6.5,
                              weight: FontWeight.w800,
                              color: AppColors.muted,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subscription?.name ?? 'Bure',
                            style: uStyle(12.5, weight: FontWeight.w700),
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
                        color: AppColors.greenA(0.09),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.greenA(0.16)),
                      ),
                      child: Text(
                        active ? 'KINATUMIKA' : 'BURE',
                        style: uStyle(
                          6.5,
                          weight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                if (active)
                  CountdownBuilder(
                    builder: (context, remaining, fraction) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.clock3,
                              size: 13,
                              color: AppColors.green,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Muda uliobaki',
                              style: uStyle(
                                9,
                                weight: FontWeight.w700,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        CountdownUnits(remaining: remaining, compact: true),
                        const SizedBox(height: 9),
                        ProgressBar(
                          value: fraction.clamp(0.02, 1.0),
                          height: 3.5,
                          track: AppColors.line,
                        ),
                      ],
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.clock3,
                        size: 14,
                        color: AppColors.green,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        '0',
                        style: uStyle(
                          22,
                          weight: FontWeight.w800,
                          letterSpacing: -1,
                          height: 1,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'siku zimebaki',
                        style: uStyle(9.5, color: AppColors.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const ProgressBar(
                    value: 0.02,
                    height: 3.5,
                    track: AppColors.line,
                  ),
                ],
                const SizedBox(height: 11),
                Pressable(
                  onTap: onExtend,
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: AppColors.greenA(0.06),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.greenA(0.17)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.clock3,
                          size: 14,
                          color: AppColors.ink,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            active ? 'Ongeza muda' : 'Anza kifurushi',
                            style: uStyle(
                              9.5,
                              weight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: AppColors.ink,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanGrid extends StatelessWidget {
  const _PlanGrid({
    required this.plans,
    required this.recommendedIndex,
    required this.selectedId,
    required this.onSelectPlan,
  });

  final List<Plan> plans;
  final int recommendedIndex;
  final String selectedId;
  final ValueChanged<Plan> onSelectPlan;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < plans.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 12));
      final hasRight = i + 1 < plans.length;
      rows.add(
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170, maxHeight: 168),
                child: SizedBox(
                  width: 170,
                  height: 168,
                  child: _PlanCard(
                    plan: plans[i],
                    recommended: i == recommendedIndex,
                    selected: plans[i].id == selectedId,
                    onTap: () => onSelectPlan(plans[i]),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170, maxHeight: 168),
                child: SizedBox(
                  width: 170,
                  height: 168,
                  child: hasRight
                      ? _PlanCard(
                          plan: plans[i + 1],
                          recommended: i + 1 == recommendedIndex,
                          selected: plans[i + 1].id == selectedId,
                          onTap: () => onSelectPlan(plans[i + 1]),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(children: rows),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.recommended,
    required this.selected,
    required this.onTap,
  });

  final Plan plan;
  final bool recommended;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final highlight = recommended || selected;
    final perDay = plan.days > 0 ? (plan.priceTzs / plan.days).round() : 0;

    return Pressable(
      onTap: onTap,
      scale: 0.96,
      semanticLabel: '${plan.name}, ${plan.price} kwa siku ${plan.days}',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(11, 11, 11, 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: highlight
                    ? const [Color(0xFF1C3325), Color(0xFF132236)]
                    : const [Color(0xFF1A2A42), Color(0xFF132135)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: highlight ? AppColors.green : AppColors.line,
                width: highlight ? 1.5 : 1.1,
              ),
              boxShadow: highlight
                  ? [
                      BoxShadow(
                        color: AppColors.green.withValues(alpha: 0.14),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: highlight
                            ? AppColors.green.withValues(alpha: 0.16)
                            : AppColors.surface2,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: highlight
                              ? AppColors.green.withValues(alpha: 0.45)
                              : AppColors.line.withValues(alpha: 0.8),
                        ),
                      ),
                      child: Text(
                        'SIKU ${plan.days}',
                        style: uStyle(
                          7,
                          weight: FontWeight.w800,
                          color: highlight ? AppColors.green : AppColors.muted,
                          letterSpacing: 0.35,
                        ),
                      ),
                    ),
                    const Spacer(),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 17,
                      height: 17,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? AppColors.green : Colors.transparent,
                        border: Border.all(
                          color: selected
                              ? AppColors.green
                              : AppColors.muted.withValues(alpha: 0.6),
                          width: 1.4,
                        ),
                      ),
                      child: selected
                          ? const Icon(
                              LucideIcons.check,
                              size: 10,
                              color: AppColors.ink,
                            )
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  plan.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uStyle(13, weight: FontWeight.w800, letterSpacing: -0.2),
                ),
                const SizedBox(height: 2),
                if (plan.hasOffer)
                  Text(
                    plan.originalPrice,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uStyle(
                      10,
                      weight: FontWeight.w700,
                      color: AppColors.muted,
                    ).copyWith(
                      decoration: TextDecoration.lineThrough,
                      decorationColor: AppColors.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    plan.price,
                    style: uStyle(
                      17.5,
                      weight: FontWeight.w800,
                      color: plan.hasOffer
                          ? const Color(0xFFFFC53D)
                          : AppColors.green,
                      letterSpacing: -0.5,
                    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(LucideIcons.check, size: 10, color: AppColors.green),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        perDay > 0
                            ? '${plan.quality} • ${formatTzs(perDay)}/siku'
                            : 'Picha ${plan.quality}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uStyle(
                          8,
                          weight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: highlight ? AppColors.green : AppColors.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: highlight
                          ? AppColors.green
                          : AppColors.line.withValues(alpha: 0.9),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Chagua',
                        style: uStyle(
                          9.5,
                          weight: FontWeight.w800,
                          color: highlight ? AppColors.ink : AppColors.green,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 12,
                        color: highlight ? AppColors.ink : AppColors.green,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (plan.hasOffer)
            Positioned(
              right: 10,
              top: -8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFC53D),
                  borderRadius: BorderRadius.circular(5),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFFC53D).withValues(alpha: 0.35),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Text(
                  plan.offerBadge.isNotEmpty ? 'OFA ${plan.offerBadge}' : 'OFA',
                  style: uStyle(
                    6.5,
                    weight: FontWeight.w900,
                    color: AppColors.ink,
                    letterSpacing: 0.25,
                  ),
                ),
              ),
            ),
          if (recommended)
            Positioned(
              left: 10,
              top: -8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: AppColors.green,
                  borderRadius: BorderRadius.circular(5),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.green.withValues(alpha: 0.35),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.crown, size: 8, color: AppColors.ink),
                    const SizedBox(width: 3),
                    Text(
                      'MAARUFU',
                      style: uStyle(
                        6.5,
                        weight: FontWeight.w900,
                        color: AppColors.ink,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Auto-playing animated tutorial video showing all 4 steps of paying on AyomaMax.
class _PaymentVideoGuideSheet extends StatefulWidget {
  const _PaymentVideoGuideSheet({
    required this.recommendedPlan,
    required this.onStartPayment,
    required this.onWhatsAppHelp,
  });

  final Plan recommendedPlan;
  final VoidCallback onStartPayment;
  final VoidCallback onWhatsAppHelp;

  @override
  State<_PaymentVideoGuideSheet> createState() => _PaymentVideoGuideSheetState();
}

class _PaymentVideoGuideSheetState extends State<_PaymentVideoGuideSheet>
    with SingleTickerProviderStateMixin {
  static const _sceneSeconds = [5, 6, 6, 5]; // 22 seconds total video
  static const _totalSeconds = 22;

  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: Duration(seconds: _sceneSeconds[0]),
  )..addStatusListener(_onStatus);

  int _scene = 0;
  bool _playing = true;
  bool _ended = false;

  static const _captions = <(String, String)>[
    (
      '1. Chagua kifurushi unachotaka',
      'Gusa kifurushi cha Wiki 1, Mwezi 1, au Miezi 3 kwenye ukurasa wa Malipo.',
    ),
    (
      '2. Jaza jina kamili & namba ya simu',
      'Andika majina mawili na namba yenye pesa (M-Pesa, Mixx, Airtel au HaloPesa).',
    ),
    (
      '3. Weka PIN kwenye simu yako',
      'Dirisha la malipo (USSD) litatokea moja kwa moja — thibitisha kwa PIN yako.',
    ),
    (
      '4. Chaneli zote zinafunguka papo hapo!',
      'Kifurushi kinaanza kiotomatiki bila kupiga simu kwa mtu yeyote.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _playScene(0);
  }

  @override
  void dispose() {
    _ctrl.removeStatusListener(_onStatus);
    _ctrl.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (_scene < _sceneSeconds.length - 1) {
      _playScene(_scene + 1);
    } else {
      setState(() {
        _playing = false;
        _ended = true;
      });
    }
  }

  void _playScene(int index, {bool autoPlay = true}) {
    setState(() {
      _scene = index.clamp(0, _sceneSeconds.length - 1);
      _ended = false;
      _playing = autoPlay;
    });
    _ctrl.duration = Duration(seconds: _sceneSeconds[_scene]);
    _ctrl.value = 0;
    if (autoPlay) _ctrl.forward();
  }

  void _togglePlay() {
    HapticFeedback.selectionClick();
    if (_ended) {
      _playScene(0);
      return;
    }
    if (_playing) {
      _ctrl.stop();
      setState(() => _playing = false);
    } else {
      setState(() => _playing = true);
      _ctrl.forward();
    }
  }

  void _prevScene() {
    HapticFeedback.selectionClick();
    _playScene(_scene > 0 ? _scene - 1 : 0, autoPlay: _playing);
  }

  void _nextScene() {
    HapticFeedback.selectionClick();
    if (_scene < _sceneSeconds.length - 1) {
      _playScene(_scene + 1, autoPlay: _playing);
    } else {
      _playScene(0, autoPlay: true);
    }
  }

  int _elapsedSeconds() {
    var before = 0;
    for (var i = 0; i < _scene; i++) {
      before += _sceneSeconds[i];
    }
    return (before + (_ctrl.value * _sceneSeconds[_scene])).floor().clamp(0, _totalSeconds);
  }

  String _fmtSec(int s) => '0:${s.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.88;
    final caption = _captions[_scene];

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: const BoxDecoration(
        color: AppColors.sheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.red.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.red.withValues(alpha: 0.55)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const LiveDot(size: 6, ring: false),
                        const SizedBox(width: 6),
                        Text(
                          'VIDEO YA MALIPO',
                          style: uStyle(
                            8.5,
                            weight: FontWeight.w800,
                            color: AppColors.red,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Jinsi ya kulipia',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uStyle(14, weight: FontWeight.w800),
                    ),
                  ),
                  CircleIconButton(
                    icon: LucideIcons.x,
                    label: 'Funga video',
                    iconSize: 18,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Video player cinema frame
              AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  final t = _ctrl.value;
                  return Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF08111D),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.green.withValues(alpha: 0.45),
                        width: 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18.7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Top segmented video progress bars
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                            child: Row(
                              children: [
                                for (var i = 0; i < _sceneSeconds.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 5),
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        height: 3.5,
                                        color: Colors.white.withValues(alpha: 0.18),
                                        alignment: Alignment.centerLeft,
                                        child: FractionallySizedBox(
                                          widthFactor: i < _scene
                                              ? 1.0
                                              : i == _scene
                                              ? t
                                              : 0.0,
                                          child: const ColoredBox(color: AppColors.green),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          // Animated phone viewport
                          SizedBox(
                            height: 288,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                                  child: _VideoSceneStage(
                                    scene: _scene,
                                    t: t,
                                    plan: widget.recommendedPlan,
                                  ),
                                ),
                                // Invisible tap zones: left = prev, center = play/pause, right = next
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onTap: _prevScene,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 4,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onTap: _togglePlay,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onTap: _nextScene,
                                      ),
                                    ),
                                  ],
                                ),
                                if (!_playing)
                                  IgnorePointer(
                                    child: Center(
                                      child: Container(
                                        width: 60,
                                        height: 60,
                                        decoration: BoxDecoration(
                                          color: AppColors.green.withValues(alpha: 0.94),
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppColors.green.withValues(alpha: 0.4),
                                              blurRadius: 18,
                                            ),
                                          ],
                                        ),
                                        child: Icon(
                                          _ended
                                              ? Icons.replay_rounded
                                              : Icons.play_arrow_rounded,
                                          size: 34,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          // Video subtitle caption strip
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                            color: Colors.black.withValues(alpha: 0.65),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  caption.$1,
                                  style: uStyle(
                                    13,
                                    weight: FontWeight.w800,
                                    color: AppColors.green,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  caption.$2,
                                  style: uStyle(10.5, color: AppColors.text, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                          // Bottom video transport controls
                          Container(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                            color: const Color(0xFF0C1829),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: _togglePlay,
                                  child: Container(
                                    width: 34,
                                    height: 34,
                                    decoration: const BoxDecoration(
                                      color: AppColors.green,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      _ended
                                          ? Icons.replay_rounded
                                          : _playing
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 20,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: _prevScene,
                                  child: const Padding(
                                    padding: EdgeInsets.all(6),
                                    child: Icon(
                                      LucideIcons.skipBack,
                                      size: 17,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: _nextScene,
                                  child: const Padding(
                                    padding: EdgeInsets.all(6),
                                    child: Icon(
                                      LucideIcons.skipForward,
                                      size: 17,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      '${_fmtSec(_elapsedSeconds())} / ${_fmtSec(_totalSeconds)}',
                                      maxLines: 1,
                                      style: uStyle(
                                        10,
                                        weight: FontWeight.w700,
                                        color: AppColors.muted,
                                      ).copyWith(
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface2,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Hatua ${_scene + 1}/4',
                                    style: uStyle(
                                      9,
                                      weight: FontWeight.w800,
                                      color: AppColors.green,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: AppButton(
                      label: 'Anza kulipia sasa',
                      icon: LucideIcons.crown,
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onStartPayment();
                      },
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      label: 'Msaada',
                      icon: LucideIcons.messageCircle,
                      ghost: true,
                      onTap: widget.onWhatsAppHelp,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Choreographed animated phone screen rendering each frame `t` (0..1) of the 4 video scenes.
class _VideoSceneStage extends StatelessWidget {
  const _VideoSceneStage({
    required this.scene,
    required this.t,
    required this.plan,
  });

  final int scene;
  final double t;
  final Plan plan;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 248,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.line, width: 2),
          boxShadow: [
            BoxShadow(
              color: AppColors.green.withValues(alpha: 0.08),
              blurRadius: 20,
            ),
          ],
        ),
        child: Column(
          children: [
            // Mini phone status notch bar
            Center(
              child: Container(
                width: 48,
                height: 4,
                margin: const EdgeInsets.only(bottom: 9),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Expanded(
              child: switch (scene) {
                0 => _Scene1PickPlan(t: t, plan: plan),
                1 => _Scene2FillForm(t: t),
                2 => _Scene3UssdPin(t: t, plan: plan),
                _ => _Scene4Unlocked(t: t, plan: plan),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Scene 1: Animated cursor glides onto the recommended plan card and taps it.
class _Scene1PickPlan extends StatelessWidget {
  const _Scene1PickPlan({required this.t, required this.plan});

  final double t;
  final Plan plan;

  @override
  Widget build(BuildContext context) {
    final tapped = t >= 0.52;
    final cursorMove = Curves.easeInOutCubic.transform((t / 0.5).clamp(0.0, 1.0));
    final ripple = ((t - 0.52) / 0.28).clamp(0.0, 1.0);

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Chagua kifurushi',
              style: uStyle(12, weight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            _MiniPlanRow(
              name: 'Wiki 1',
              price: 'TSh 2,000',
              days: 'Siku 7',
              active: false,
            ),
            const SizedBox(height: 7),
            AnimatedScale(
              scale: t >= 0.5 && t < 0.62 ? 0.96 : 1.0,
              duration: const Duration(milliseconds: 120),
              child: _MiniPlanRow(
                name: plan.name,
                price: plan.price,
                days: 'Siku ${plan.days}',
                active: tapped,
                recommended: true,
              ),
            ),
            const SizedBox(height: 7),
            _MiniPlanRow(
              name: 'Miezi 3',
              price: 'TSh 12,000',
              days: 'Siku 90',
              active: false,
            ),
          ],
        ),
        Positioned(
          left: 145 - (35 * cursorMove),
          top: 155 - (56 * cursorMove),
          child: _AnimatedTapCursor(
            tapping: t >= 0.5 && t < 0.68,
            rippleProgress: tapped ? ripple : 0,
          ),
        ),
      ],
    );
  }
}

class _MiniPlanRow extends StatelessWidget {
  const _MiniPlanRow({
    required this.name,
    required this.price,
    required this.days,
    required this.active,
    this.recommended = false,
  });

  final String name;
  final String price;
  final String days;
  final bool active;
  final bool recommended;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: active ? AppColors.green.withValues(alpha: 0.16) : AppColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: active
              ? AppColors.green
              : recommended
              ? AppColors.green.withValues(alpha: 0.45)
              : AppColors.line,
          width: active ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 15,
            height: 15,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? AppColors.green : Colors.transparent,
              border: Border.all(
                color: active ? AppColors.green : AppColors.muted,
              ),
            ),
            child: active
                ? const Icon(LucideIcons.check, size: 10, color: AppColors.ink)
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: uStyle(10.5, weight: FontWeight.w800)),
                Text(days, style: uStyle(8, color: AppColors.muted)),
              ],
            ),
          ),
          Text(
            price,
            style: uStyle(10.5, weight: FontWeight.w800, color: AppColors.green),
          ),
        ],
      ),
    );
  }
}

/// Scene 2: Live typing animation of Name + Phone, then tapping "Endelea kwa usalama".
class _Scene2FillForm extends StatelessWidget {
  const _Scene2FillForm({required this.t});

  final double t;

  static const _fullName = 'Ahmed Ali';
  static const _fullPhone = '0712 345 678';

  @override
  Widget build(BuildContext context) {
    final nameChars = ((t / 0.30).clamp(0.0, 1.0) * _fullName.length).round();
    final phoneChars = (((t - 0.32) / 0.32).clamp(0.0, 1.0) * _fullPhone.length).round();
    final showWallet = t >= 0.56;
    final buttonTapped = t >= 0.78;
    final cursorMove = Curves.easeInOutCubic.transform(((t - 0.60) / 0.18).clamp(0.0, 1.0));
    final ripple = ((t - 0.78) / 0.20).clamp(0.0, 1.0);

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const CrownOrb(size: 24, iconSize: 13),
                const SizedBox(width: 7),
                Text('Lipia sasa', style: uStyle(12, weight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'JINA KAMILI',
              style: uStyle(7.5, weight: FontWeight.w800, color: AppColors.muted),
            ),
            const SizedBox(height: 4),
            _TypingFieldBox(
              icon: LucideIcons.circleUserRound,
              text: _fullName.substring(0, nameChars),
              focused: t < 0.32,
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Text(
                  'NAMBA YA SIMU',
                  style: uStyle(7.5, weight: FontWeight.w800, color: AppColors.muted),
                ),
                const Spacer(),
                if (showWallet)
                  Text(
                    'Mixx / M-Pesa ✓',
                    style: uStyle(7.5, weight: FontWeight.w800, color: AppColors.green),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            _TypingFieldBox(
              icon: LucideIcons.smartphone,
              text: _fullPhone.substring(0, phoneChars),
              focused: t >= 0.32 && t < 0.66,
            ),
            const Spacer(),
            AnimatedScale(
              scale: t >= 0.76 && t < 0.88 ? 0.95 : 1.0,
              duration: const Duration(milliseconds: 100),
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.green,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(LucideIcons.lockKeyhole, size: 12, color: AppColors.ink),
                    const SizedBox(width: 5),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Endelea kwa usalama',
                          maxLines: 1,
                          style: uStyle(10, weight: FontWeight.w800, color: AppColors.ink),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (t >= 0.58)
          Positioned(
            left: 110,
            top: 120 + (62 * cursorMove),
            child: _AnimatedTapCursor(
              tapping: t >= 0.76 && t < 0.90,
              rippleProgress: buttonTapped ? ripple : 0,
            ),
          ),
      ],
    );
  }
}

class _TypingFieldBox extends StatelessWidget {
  const _TypingFieldBox({
    required this.icon,
    required this.text,
    required this.focused,
  });

  final IconData icon;
  final String text;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: focused ? AppColors.green : AppColors.line,
          width: focused ? 1.3 : 1,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: AppColors.muted),
          const SizedBox(width: 7),
          Text(
            focused ? '$text|' : text,
            style: uStyle(10.5, weight: FontWeight.w700, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Scene 3: USSD Push dialog pops up, enters 4 PIN dots one-by-one, and taps TUMA.
class _Scene3UssdPin extends StatelessWidget {
  const _Scene3UssdPin({required this.t, required this.plan});

  final double t;
  final Plan plan;

  @override
  Widget build(BuildContext context) {
    final popupScale = Curves.easeOutBack.transform(((t - 0.14) / 0.18).clamp(0.0, 1.0));
    final showPopup = t >= 0.14;
    final pinDots = (((t - 0.36) / 0.34).clamp(0.0, 1.0) * 4).round();
    final submitted = t >= 0.78;
    final ripple = ((t - 0.78) / 0.20).clamp(0.0, 1.0);

    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: showPopup ? 0.25 : 1.0,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: AppColors.green,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Inatuma ombi la PIN...',
                style: uStyle(10.5, weight: FontWeight.w700, color: AppColors.muted),
              ),
            ],
          ),
        ),
        if (showPopup)
          Transform.scale(
            scale: popupScale,
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFF1A2A3F),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: AppColors.green, width: 1.4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.6),
                    blurRadius: 18,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.smartphone, size: 13, color: AppColors.green),
                      const SizedBox(width: 5),
                      Text(
                        'Thibitisha Malipo',
                        style: uStyle(10.5, weight: FontWeight.w800, color: AppColors.green),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'Lipa ${plan.price} kwenda AyomaMax. Weka PIN yako:',
                    style: uStyle(9.5, color: AppColors.text, height: 1.35),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: AppColors.backdrop,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Text(
                      pinDots == 0 ? 'Weka PIN...' : List.filled(pinDots, '•').join('  '),
                      style: uStyle(
                        pinDots == 0 ? 9.5 : 15,
                        weight: FontWeight.w900,
                        color: pinDots == 0 ? AppColors.dim : AppColors.green,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text('GHAIRI', style: uStyle(9, weight: FontWeight.w700, color: AppColors.muted)),
                      const SizedBox(width: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.green,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          'TUMA',
                          style: uStyle(9.5, weight: FontWeight.w900, color: AppColors.ink),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (t >= 0.70)
          Positioned(
            right: 26,
            bottom: 44,
            child: _AnimatedTapCursor(
              tapping: t >= 0.76 && t < 0.90,
              rippleProgress: submitted ? ripple : 0,
            ),
          ),
      ],
    );
  }
}

/// Scene 4: Success checkmark pop + locked channels flipping open live!
class _Scene4Unlocked extends StatelessWidget {
  const _Scene4Unlocked({required this.t, required this.plan});

  final double t;
  final Plan plan;

  @override
  Widget build(BuildContext context) {
    final badgeScale = Curves.elasticOut.transform((t / 0.42).clamp(0.0, 1.0));
    final unlocked = t >= 0.42;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Transform.scale(
          scale: badgeScale,
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.green,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.green.withValues(alpha: 0.45),
                  blurRadius: 18,
                ),
              ],
            ),
            child: const Icon(LucideIcons.check, size: 28, color: AppColors.ink),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Asante, Ahmed!',
          style: uStyle(14, weight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          'Kifurushi cha ${plan.name} kimeanza',
          style: uStyle(9.5, color: AppColors.green, weight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final title in const ['Azam Sports', 'SuperSport', 'Filamu HD']) ...[
              if (title != 'Azam Sports') const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                  decoration: BoxDecoration(
                    color: unlocked
                        ? AppColors.green.withValues(alpha: 0.14)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: unlocked ? AppColors.green : AppColors.line,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        unlocked ? LucideIcons.tv : LucideIcons.lock,
                        size: 15,
                        color: unlocked ? AppColors.green : AppColors.muted,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: uStyle(8, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _AnimatedTapCursor extends StatelessWidget {
  const _AnimatedTapCursor({
    required this.tapping,
    required this.rippleProgress,
  });

  final bool tapping;
  final double rippleProgress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (rippleProgress > 0 && rippleProgress < 1)
            Opacity(
              opacity: (1 - rippleProgress).clamp(0.0, 1.0),
              child: Container(
                width: 18 + (24 * rippleProgress),
                height: 18 + (24 * rippleProgress),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.green, width: 2),
                ),
              ),
            ),
          AnimatedScale(
            scale: tapping ? 0.82 : 1.0,
            duration: const Duration(milliseconds: 90),
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: AppColors.green.withValues(alpha: 0.92),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.green.withValues(alpha: 0.5),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
