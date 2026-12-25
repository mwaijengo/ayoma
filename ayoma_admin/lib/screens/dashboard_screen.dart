import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'notifications_screen.dart';
import 'offer_screen.dart';
import 'payments_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final content = Column(
      children: [
        PageHeader(
          title: 'Dashboard',
          subtitle: 'Session ends ${formatDate(session.expiresAt)}',
          actions: [
            IconButton(
              tooltip: 'Log out',
              onPressed: session.logout,
              icon: const Icon(LucideIcons.logOut, size: 20, color: AppColors.muted),
            ),
          ],
        ),
        Expanded(
          child: AsyncList<DashboardData>(
            load: session.api.dashboard,
            builder: (context, d, reload) => [
              _RevenueHero(data: d),
              const SizedBox(height: 12),
              _StatGrid(
                items: [
                  (LucideIcons.users, 'Users', '${d['usersTotal']}', '+${d['usersToday']} today', AppColors.text),
                  (LucideIcons.crown, 'Premium', '${d['premiumActive']}', 'active now', AppColors.green),
                  (LucideIcons.clock3, 'Expiring', '${d['expiringSoon']}', 'within 3 days', AppColors.amber),
                  (LucideIcons.userX, 'Expired', '${d['expired']}', 'need renewal', AppColors.error),
                  (LucideIcons.activity, 'Online', '${d['onlineNow']}', 'last 10 min', AppColors.blue),
                  (LucideIcons.tv, 'Channels', '${d['channelsActive']}', 'active', AppColors.text),
                ],
              ),
              const SectionLabel('App switches'),
              _AppSwitchesCard(
                allChannelsFree: d.allChannelsFree,
                wallpaperMode: d.wallpaperMode,
                onChanged: reload,
              ),
              const SectionLabel('Ofa & Punguzo'),
              _OfferDashboardCard(
                offer: d.offer,
                onManage: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const OfferScreen()),
                  );
                  await reload();
                },
              ),
              const SectionLabel('Quick actions'),
              _QuickActions(onOpenTab: onOpenTab, onChanged: reload),
              SectionLabel(
                'Recent payments',
                trailing: TextButton(onPressed: () => onOpenTab(3), child: const Text('See all')),
              ),
              if (d.recentPayments.isEmpty)
                const Panel(
                  child: EmptyState(icon: LucideIcons.wallet, title: 'No payments yet'),
                )
              else
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final p in d.recentPayments) PaymentTile(payment: p, onChanged: reload),
                    ],
                  ),
                ),
              const SizedBox(height: 64),
            ],
          ),
        ),
      ],
    );
    return Stack(
      children: [
        Positioned.fill(child: content),
        Positioned(
          right: 20,
          bottom: 30,
          child: FloatingActionButton(
            heroTag: 'dashboard_send_notification',
            tooltip: 'Send notification',
            backgroundColor: AppColors.green,
            foregroundColor: AppColors.bg,
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
            child: const Icon(LucideIcons.bellPlus, size: 24),
          ),
        ),
      ],
    );
  }
}

class _RevenueHero extends StatelessWidget {
  const _RevenueHero({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final days = data.last7Days;
    final maxRevenue = days.fold<int>(1, (m, d) => d.revenue > m ? d.revenue : m);
    const weekday = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Panel(
      padding: const EdgeInsets.all(18),
      borderColor: AppColors.greenA(0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.trendingUp, size: 16, color: AppColors.green),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "TODAY'S REVENUE",
                  overflow: TextOverflow.ellipsis,
                  style: uStyle(11.5, weight: FontWeight.w800, color: AppColors.green, letterSpacing: 1.1),
                ),
              ),
              if (data['paymentsPending'] > 0)
                Pill('${data['paymentsPending']} pending', color: AppColors.amber, icon: LucideIcons.hourglass),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(formatTzs(data['revenueToday']), style: uStyle(34, weight: FontWeight.w800, letterSpacing: -1)),
          ),
          Text(
            '${data['paymentsToday']} payment${data['paymentsToday'] == 1 ? '' : 's'} today',
            style: uStyle(13, color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, d) in days.indexed)
                  Expanded(
                    child: Tooltip(
                      message: '${formatDate(d.day, time: false)}: ${formatTzs(d.revenue)}',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Flexible(
                              child: FractionallySizedBox(
                                heightFactor: (d.revenue / maxRevenue).clamp(0.04, 1.0),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: i == days.length - 1 ? AppColors.green : AppColors.greenA(0.3),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              weekday[d.day.weekday - 1],
                              style: uStyle(10.5, weight: FontWeight.w700, color: AppColors.dim),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _MiniStat(label: 'This month', value: formatTzs(data['revenueMonth']))),
              Expanded(child: _MiniStat(label: 'All time', value: formatTzs(data['revenueTotal']))),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: uStyle(12, color: AppColors.dim)),
        const SizedBox(height: 2),
        Text(value, style: uStyle(15, weight: FontWeight.w800)),
      ],
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.items});

  final List<(IconData, String, String, String, Color)> items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final columns = c.maxWidth >= 640 ? 3 : 2;
        final width = (c.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (icon, label, value, hint, color) in items)
              SizedBox(
                width: width,
                child: Panel(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 15, color: color == AppColors.text ? AppColors.muted : color),
                          const SizedBox(width: 6),
                          Flexible(child: Text(label, style: uStyle(12.5, weight: FontWeight.w700, color: AppColors.muted))),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(value, style: uStyle(24, weight: FontWeight.w800, color: color)),
                      Text(hint, style: uStyle(11.5, color: AppColors.dim)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AppSwitchesCard extends StatefulWidget {
  const _AppSwitchesCard({
    required this.allChannelsFree,
    required this.wallpaperMode,
    required this.onChanged,
  });

  final bool allChannelsFree;
  final bool wallpaperMode;
  final Future<void> Function() onChanged;

  @override
  State<_AppSwitchesCard> createState() => _AppSwitchesCardState();
}

class _AppSwitchesCardState extends State<_AppSwitchesCard> {
  bool _busy = false;

  Future<void> _toggleFree(bool value) async {
    final ok = await confirmDialog(
      context,
      title: value ? 'Make ALL channels free?' : 'Use per-channel free / paid setup?',
      message: value
          ? 'Every channel becomes free for all users right away, and payment screens are hidden.'
          : 'Channels follow your per-channel Paid (MALIPO) setup.',
      confirmLabel: value ? 'Make all free' : 'Use admin setup',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final api = SessionScope.read(context).api;
    final done = await runAction(
      context,
      () => api.updateSettings({'allChannelsFree': value}),
      success: value ? 'All channels are now FREE' : 'Per-channel Free/Paid setup is active',
    );
    if (mounted) setState(() => _busy = false);
    if (done) await widget.onChanged();
  }

  Future<void> _toggleWallpaper(bool value) async {
    final ok = await confirmDialog(
      context,
      title: value ? 'Switch app to Wallpapers-only?' : 'Switch app back to Real Channels?',
      message: value
          ? 'All channels are completely hidden and users only see the unlimited HD Wallpapers app.'
          : 'Users return to the real AyomaMax channels app.',
      confirmLabel: value ? 'Wallpapers UI' : 'Channels UI',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final api = SessionScope.read(context).api;
    final done = await runAction(
      context,
      () => api.updateSettings({'wallpaperMode': value}),
      success: value ? 'Switched to Wallpapers-only UI' : 'Switched to Real Channels UI',
    );
    if (mounted) setState(() => _busy = false);
    if (done) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      borderColor: widget.wallpaperMode
          ? AppColors.blue
          : (widget.allChannelsFree ? AppColors.green : null),
      child: Column(
        children: [
          SwitchRow(
            title: widget.allChannelsFree ? 'All channels: FREE' : 'Channels: Admin setup (Free / Paid)',
            subtitle: widget.allChannelsFree
                ? 'All channels unlocked for everyone'
                : 'Follows each channel\'s MALIPO setting',
            value: widget.allChannelsFree,
            onChanged: _busy ? null : _toggleFree,
          ),
          const Divider(height: 16),
          SwitchRow(
            title: widget.wallpaperMode ? 'App UI: Wallpapers only' : 'App UI: Real channels app',
            subtitle: widget.wallpaperMode
                ? 'Channels hidden • unlimited wallpapers gallery'
                : 'Live TV channels, schedule & radio visible',
            value: widget.wallpaperMode,
            onChanged: _busy ? null : _toggleWallpaper,
          ),
        ],
      ),
    );
  }
}

class _OfferDashboardCard extends StatelessWidget {
  const _OfferDashboardCard({required this.offer, required this.onManage});

  final PromoOffer? offer;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final live = offer?.isLive == true;
    final o = offer;
    final subtitle = live && o != null
        ? o.isFree
            ? 'Free ${o.freeDays} days • ${timeLeft(o.endsAt)} • ${o.claimsCount} claimed'
            : '${o.discountPercent > 0 ? '-${o.discountPercent}%' : '-${formatTzs(o.discountTzs)}'} OFF • ${timeLeft(o.endsAt)}'
        : 'Publish a timed Free or Price Discount offer with countdown for free users';

    return Panel(
      borderColor: live ? AppColors.amber : null,
      child: InkWell(
        onTap: onManage,
        borderRadius: BorderRadius.circular(12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: live ? AppColors.amber.withValues(alpha: 0.16) : AppColors.surface2,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                live ? LucideIcons.flame : LucideIcons.tag,
                size: 20,
                color: live ? AppColors.amber : AppColors.muted,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          live ? (o?.title.isNotEmpty == true ? o!.title : 'Offer is LIVE') : 'Create & publish an Offer',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: uStyle(14, weight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Pill(live ? 'LIVE' : 'OFF', color: live ? AppColors.amber : AppColors.muted),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: uStyle(12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onOpenTab, required this.onChanged});

  final ValueChanged<int> onOpenTab;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.read(context).api;
    Future<void> remind(String kind, String title, String message) async {
      final ok = await confirmDialog(context, title: title, message: message, confirmLabel: 'Tuma');
      if (!ok || !context.mounted) return;
      await runAction(context, () async {
        final r = await api.remindExpired(kind: kind);
        final sent = kind == 'expired' ? r.expired : r.expiring;
        if (context.mounted) toast(context, 'Wamekumbushwa ${sent.delivered} kati ya ${sent.recipients}');
      });
    }

    final actions = [
      (
        LucideIcons.bellRing,
        'Wakumbushe malipo',
        () => remind(
          'expired',
          'Wakumbushe malipo?',
          'Watumiaji wote ambao vifurushi vyao vimeisha watapokea ujumbe wa kulipia.',
        ),
      ),
      (
        LucideIcons.clock3,
        'Vinakaribia kuisha',
        () => remind(
          'expiring',
          'Wakumbushe vifurushi vinavyokaribia kuisha?',
          'Watumiaji ambao vifurushi vyao vinaisha ndani ya siku 3 watapokea ukumbusho.',
        ),
      ),
      (
        LucideIcons.rotateCw,
        'Refresh app zote',
        () async {
          final ok = await confirmDialog(
            context,
            title: 'Refresh app zote za watumiaji?',
            message: 'App zote za watumiaji zitajifungua upya na kupakia chaneli, bei na mipangilio mipya.',
            confirmLabel: 'Refresh',
          );
          if (!ok || !context.mounted) return;
          await runAction(context, api.refreshApps, success: 'App zote zitajirefresh sasa hivi');
        },
      ),
      (LucideIcons.plus, 'Add channel', () => onOpenTab(1)),
    ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: actions[i].$3,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.greenA(0.12),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(actions[i].$1, size: 18, color: AppColors.ink),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          actions[i].$2,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: uStyle(10.5, weight: FontWeight.w700, height: 1.2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
