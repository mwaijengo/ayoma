import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

class OfferScreen extends StatefulWidget {
  const OfferScreen({super.key});

  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  PromoOffer? _current;
  List<Plan> _plans = const [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  String _type = 'discount'; // 'discount' | 'free'
  bool _usePercent = true;
  String _planId = '';
  int _durationHours = 24;
  bool _freshOffer = true;
  bool _notifyUsers = false;

  final _title = TextEditingController(text: 'Lipia kifurushi kwa bei ya ofa');
  final _subtitle = TextEditingController(
    text: 'Punguzo maalum la muda mfupi — lipia sasa ufurahie chaneli zote!',
  );
  final _percent = TextEditingController(text: '30');
  final _discountTzs = TextEditingController(text: '1000');
  final _freeDays = TextEditingController(text: '3');
  final _customHours = TextEditingController(text: '24');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
    _percent.dispose();
    _discountTzs.dispose();
    _freeDays.dispose();
    _customHours.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = SessionScope.read(context).api;
      final results = await Future.wait([api.offer(), api.plans()]);
      final offer = results[0] as PromoOffer;
      final plans = (results[1] as List<Plan>).where((p) => p.active).toList();
      if (!mounted) return;
      _applyOffer(offer);
      setState(() {
        _current = offer;
        _plans = plans;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _applyOffer(PromoOffer o) {
    _type = o.type;
    _usePercent = o.discountPercent > 0 || o.discountTzs <= 0;
    _planId = o.planId;
    if (o.title.isNotEmpty) _title.text = o.title;
    _subtitle.text = o.subtitle;
    if (o.discountPercent > 0) _percent.text = '${o.discountPercent}';
    if (o.discountTzs > 0) _discountTzs.text = '${o.discountTzs}';
    if (o.freeDays > 0) _freeDays.text = '${o.freeDays}';
    if (o.isLive && o.endsAt != null) {
      final leftHours = o.endsAt!.difference(DateTime.now()).inHours.clamp(1, 720);
      _durationHours = leftHours;
      _customHours.text = '$leftHours';
    }
  }

  void _switchType(String next) {
    if (_type == next) return;
    setState(() {
      _type = next;
      if (next == 'free') {
        if (_title.text.trim().isEmpty || _title.text.trim() == 'Lipia kifurushi kwa bei ya ofa') {
          _title.text = 'Ofa ya Bure — Pata siku ${_freeDays.text.trim().isEmpty ? '3' : _freeDays.text.trim()} bure!';
        }
        if (_subtitle.text.trim().isEmpty || _subtitle.text.contains('Punguzo maalum')) {
          _subtitle.text = 'Dai ofa yako ya bure sasa ufungue chaneli zote kabla muda haujaisha!';
        }
      } else {
        if (_title.text.trim().isEmpty || _title.text.contains('Ofa ya Bure')) {
          _title.text = 'Lipia kifurushi kwa bei ya ofa';
        }
        if (_subtitle.text.trim().isEmpty || _subtitle.text.contains('Dai ofa yako ya bure')) {
          _subtitle.text = 'Punguzo maalum la muda mfupi — lipia sasa ufurahie chaneli zote!';
        }
      }
    });
  }

  void _pickDuration(int hours) {
    setState(() {
      _durationHours = hours;
      _customHours.text = '$hours';
    });
  }

  int _previewPrice(Plan plan) {
    if (_type != 'discount') return plan.priceTzs;
    if (_planId.isNotEmpty && _planId != plan.id) return plan.priceTzs;
    final base = plan.priceTzs;
    if (_usePercent) {
      final pct = (int.tryParse(_percent.text.trim()) ?? 0).clamp(0, 95);
      if (pct <= 0) return base;
      final raw = (base * (100 - pct)) / 100;
      final rounded = base >= 500 ? (raw / 50).round() * 50 : raw.round();
      return rounded.clamp(100, base);
    }
    final off = (int.tryParse(_discountTzs.text.trim()) ?? 0).clamp(0, 1000000);
    if (off <= 0) return base;
    return (base - off).clamp(100, base);
  }

  Future<void> _publish() async {
    final hours = int.tryParse(_customHours.text.trim()) ?? _durationHours;
    if (hours < 1 || hours > 24 * 60) {
      toast(context, 'Set a valid duration (1 to 1440 hours).', error: true);
      return;
    }

    final pct = _usePercent ? (int.tryParse(_percent.text.trim()) ?? 0) : 0;
    final tzs = !_usePercent ? (int.tryParse(_discountTzs.text.trim()) ?? 0) : 0;
    final days = int.tryParse(_freeDays.text.trim()) ?? 0;

    if (_type == 'discount' && pct <= 0 && tzs <= 0) {
      toast(context, 'Enter a discount percentage or TSh amount off.', error: true);
      return;
    }
    if (_type == 'free' && days < 1) {
      toast(context, 'Enter at least 1 free day.', error: true);
      return;
    }

    final endsAt = DateTime.now().add(Duration(hours: hours)).toUtc();
    final summary = _type == 'free'
        ? '$days free day${days == 1 ? '' : 's'} for free users (expires in ${hours}h)'
        : _usePercent
            ? '$pct% OFF ${_planId.isEmpty ? 'all packages' : _planId} (expires in ${hours}h)'
            : '${formatTzs(tzs)} OFF ${_planId.isEmpty ? 'all packages' : _planId} (expires in ${hours}h)';

    final ok = await confirmDialog(
      context,
      title: 'Publish this offer?',
      message: 'Free users will immediately see the animated offer banner & countdown:\n$summary',
      confirmLabel: 'Publish offer',
    );
    if (!ok || !mounted) return;

    setState(() => _saving = true);
    final api = SessionScope.read(context).api;
    final done = await runAction(
      context,
      () async {
        final saved = await api.saveOffer({
          'enabled': true,
          'type': _type,
          'title': _title.text.trim(),
          'subtitle': _subtitle.text.trim(),
          'discountPercent': _type == 'discount' ? pct : 0,
          'discountTzs': _type == 'discount' ? tzs : 0,
          'planId': _type == 'discount' ? _planId : '',
          'freeDays': _type == 'free' ? days : 3,
          'endsAt': endsAt.toIso8601String(),
          'freshOffer': _freshOffer,
          'notifyUsers': _notifyUsers,
        });
        if (mounted) setState(() => _current = saved);
      },
      success: 'Offer published live to all free users!',
    );
    if (mounted) setState(() => _saving = false);
    if (done && mounted) await _load();
  }

  Future<void> _stopOffer() async {
    final ok = await confirmDialog(
      context,
      title: 'Stop current offer?',
      message: 'The offer banner, countdown, and discounted prices will end immediately for all users.',
      confirmLabel: 'Stop offer',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final api = SessionScope.read(context).api;
    final done = await runAction(
      context,
      () async {
        final saved = await api.saveOffer({
          'enabled': false,
          'type': _type,
          'title': _title.text.trim(),
          'subtitle': _subtitle.text.trim(),
          'discountPercent': int.tryParse(_percent.text.trim()) ?? 0,
          'discountTzs': int.tryParse(_discountTzs.text.trim()) ?? 0,
          'planId': _planId,
          'freeDays': (int.tryParse(_freeDays.text.trim()) ?? 3).clamp(1, 365),
          'endsAt': '',
        });
        if (mounted) setState(() => _current = saved);
      },
      success: 'Offer stopped. Regular prices restored.',
    );
    if (mounted) setState(() => _saving = false);
    if (done && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final live = _current?.isLive == true;
    final hoursPreview = int.tryParse(_customHours.text.trim()) ?? _durationHours;
    final previewEnd = DateTime.now().add(Duration(hours: hoursPreview.clamp(1, 1440)));

    return Scaffold(
      appBar: AppBar(title: const Text('Ofa & Punguzo')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyState(
                  icon: LucideIcons.wifiOff,
                  title: 'Could not load offer settings',
                  message: _error,
                  action: FilledButton(onPressed: _load, child: const Text('Retry')),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                  children: [
                    // Live status card
                    Panel(
                      borderColor: live ? AppColors.amber : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                live ? LucideIcons.flame : LucideIcons.tag,
                                size: 18,
                                color: live ? AppColors.amber : AppColors.muted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  live ? 'Offer is LIVE now' : 'No active offer',
                                  style: uStyle(14.5, weight: FontWeight.w800),
                                ),
                              ),
                              Pill(
                                live ? 'LIVE' : 'OFF',
                                color: live ? AppColors.amber : AppColors.muted,
                              ),
                            ],
                          ),
                          if (live && _current != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _current!.title.isNotEmpty ? _current!.title : 'Ofa maalum',
                              style: uStyle(13, weight: FontWeight.w700, color: AppColors.text),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Pill(
                                  _current!.isFree
                                      ? 'FREE • ${_current!.freeDays} days'
                                      : _current!.discountPercent > 0
                                          ? '-${_current!.discountPercent}% OFF'
                                          : '-${formatTzs(_current!.discountTzs)} OFF',
                                  color: _current!.isFree ? AppColors.green : AppColors.amber,
                                ),
                                Pill(
                                  timeLeft(_current!.endsAt),
                                  color: AppColors.blue,
                                  icon: LucideIcons.clock3,
                                ),
                                if (_current!.isFree)
                                  Pill(
                                    '${_current!.claimsCount} claimed',
                                    color: AppColors.green,
                                    icon: LucideIcons.users,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.error,
                                side: const BorderSide(color: AppColors.error),
                              ),
                              onPressed: _saving ? null : _stopOffer,
                              icon: const Icon(LucideIcons.circleStop, size: 16),
                              label: const Text('Stop offer now'),
                            ),
                          ] else ...[
                            const SizedBox(height: 6),
                            Text(
                              'Publish a timed Free or Price Discount offer. Free users will see an animated pointing finger CTA and live countdown on HomeScreen.',
                              style: uStyle(12.5, color: AppColors.muted, height: 1.4),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SectionLabel('1. Offer type'),
                    Panel(
                      child: Row(
                        children: [
                          Expanded(
                            child: _TypeChoice(
                              icon: LucideIcons.percent,
                              title: 'Price Discount',
                              subtitle: 'Punguzo la bei',
                              selected: _type == 'discount',
                              accent: AppColors.amber,
                              onTap: () => _switchType('discount'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _TypeChoice(
                              icon: LucideIcons.gift,
                              title: 'Free Offer',
                              subtitle: 'Siku za bure',
                              selected: _type == 'free',
                              accent: AppColors.green,
                              onTap: () => _switchType('free'),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SectionLabel('2. Offer details'),
                    if (_type == 'discount')
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: ChoiceChip(
                                    label: const Center(child: Text('Percentage (%)')),
                                    selected: _usePercent,
                                    onSelected: (_) => setState(() => _usePercent = true),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ChoiceChip(
                                    label: const Center(child: Text('Fixed TSh off')),
                                    selected: !_usePercent,
                                    onSelected: (_) => setState(() => _usePercent = false),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (_usePercent) ...[
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final p in [10, 20, 30, 40, 50])
                                    ActionChip(
                                      label: Text('-$p%'),
                                      onPressed: () => setState(() => _percent.text = '$p'),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _percent,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Discount percentage (1 - 95%)',
                                  suffixText: '%',
                                ),
                              ),
                            ] else ...[
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final a in [500, 1000, 2000, 3000])
                                    ActionChip(
                                      label: Text('-${formatTzs(a)}'),
                                      onPressed: () => setState(() => _discountTzs.text = '$a'),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _discountTzs,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Discount amount (TSh)',
                                  prefixText: 'TSh ',
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Text('Applies to', style: uStyle(12, weight: FontWeight.w700, color: AppColors.muted)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ChoiceChip(
                                  label: const Text('All packages'),
                                  selected: _planId.isEmpty,
                                  onSelected: (_) => setState(() => _planId = ''),
                                ),
                                for (final p in _plans)
                                  ChoiceChip(
                                    label: Text(p.name),
                                    selected: _planId == p.id,
                                    onSelected: (_) => setState(() => _planId = p.id),
                                  ),
                              ],
                            ),
                            if (_plans.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              const Divider(height: 1),
                              const SizedBox(height: 10),
                              Text(
                                'Price preview',
                                style: uStyle(12, weight: FontWeight.w800, color: AppColors.amber),
                              ),
                              const SizedBox(height: 8),
                              for (final p in _plans)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${p.name} (${p.days}d)',
                                          style: uStyle(13, weight: FontWeight.w600),
                                        ),
                                      ),
                                      if (_previewPrice(p) < p.priceTzs) ...[
                                        Text(
                                          formatTzs(p.priceTzs),
                                          style: uStyle(12, color: AppColors.dim).copyWith(
                                            decoration: TextDecoration.lineThrough,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          formatTzs(_previewPrice(p)),
                                          style: uStyle(13.5, weight: FontWeight.w800, color: AppColors.amber),
                                        ),
                                      ] else
                                        Text(
                                          formatTzs(p.priceTzs),
                                          style: uStyle(13, color: AppColors.muted),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ],
                        ),
                      )
                    else
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final d in [1, 2, 3, 7, 14])
                                  ActionChip(
                                    label: Text('$d day${d == 1 ? '' : 's'}'),
                                    onPressed: () => setState(() => _freeDays.text = '$d'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _freeDays,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                labelText: 'Free days granted per free user',
                                suffixText: 'days',
                              ),
                            ),
                            const SizedBox(height: 10),
                            SwitchRow(
                              title: 'Start as a fresh claimable offer',
                              subtitle: 'Generates a new offer ID so users who claimed an older free offer can claim this one once',
                              value: _freshOffer,
                              onChanged: (v) => setState(() => _freshOffer = v),
                            ),
                          ],
                        ),
                      ),

                    const SectionLabel('3. Countdown duration'),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final (label, h) in [
                                ('1h', 1),
                                ('3h', 3),
                                ('6h', 6),
                                ('12h', 12),
                                ('24h', 24),
                                ('3 days', 72),
                                ('7 days', 168),
                              ])
                                ChoiceChip(
                                  label: Text(label),
                                  selected: hoursPreview == h,
                                  onSelected: (_) => _pickDuration(h),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _customHours,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            onChanged: (v) {
                              final parsed = int.tryParse(v);
                              if (parsed != null && parsed > 0) {
                                setState(() => _durationHours = parsed);
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: 'Duration in hours',
                              suffixText: 'hours',
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Ends around: ${formatDate(previewEnd)}',
                            style: uStyle(12, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),

                    const SectionLabel('4. Banner text & push'),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _title,
                            decoration: const InputDecoration(
                              labelText: 'Headline',
                              hintText: 'Lipia kifurushi kwa bei ya ofa',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _subtitle,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Short description',
                              hintText: 'Punguzo maalum la muda mfupi...',
                            ),
                          ),
                          const SizedBox(height: 12),
                          SwitchRow(
                            title: 'Notify free users now',
                            subtitle: 'Send a push notification to free & expired users when publishing',
                            value: _notifyUsers,
                            onChanged: (v) => setState(() => _notifyUsers = v),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: _saving ? null : _publish,
                            icon: _saving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ink),
                                  )
                                : const Icon(LucideIcons.rocket, size: 17),
                            label: Text(live ? 'Update & publish offer' : 'Publish offer now'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _TypeChoice extends StatelessWidget {
  const _TypeChoice({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.12) : AppColors.surface2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : AppColors.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: selected ? accent : AppColors.muted),
            const SizedBox(height: 8),
            Text(title, style: uStyle(13.5, weight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(subtitle, style: uStyle(11.5, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}
