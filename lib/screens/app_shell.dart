import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import '../data/catalog.dart';
import '../services/screen_guard.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_restarter.dart';
import 'home_screen.dart';
import 'malipo_screen.dart';
import 'payment_sheet.dart';
import 'player_screen.dart';
import 'radio_screen.dart';
import 'ratiba_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

const _homeTab = 0;
const _ratibaTab = 1;
const _radioTab = 2;
const _malipoTab = 3;
const _searchTab = 4;
const _settingsTab = 5;

class _AppShellState extends State<AppShell> {
  late final int _tab = AppRestarter.of(context).tab;
  String _category = allCategory;

  Future<void> _play(Channel channel) async {
    final state = AppScope.read(context);
    if (state.canWatch(channel)) {
      if (state.radio.playing) state.radio.pause();
      await openPlayer(context, channel);
      return;
    }
    final activated = await showPaymentSheet(
      context,
      state.catalog.recommendedPlan,
    );
    if (activated && mounted && state.canWatch(channel)) {
      if (state.radio.playing) state.radio.pause();
      await openPlayer(context, channel);
    }
  }

  Future<void> _openPlan([Plan? plan]) async {
    ScreenGuard.setSecure(true);
    await showPaymentSheet(
      context,
      plan ?? AppScope.read(context).catalog.recommendedPlan,
    );
    if (mounted) ScreenGuard.setSecure(_tab != _settingsTab);
  }

  /// Every tab change restarts the app on that tab behind the quick splash.
  void _selectTab(int index) {
    if (index == _tab) return;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    AppRestarter.restart(context, tab: index, quick: true);
  }

  Widget _page(bool paymentsEnabled) {
    return switch (_tab) {
      _ratibaTab => RatibaScreen(onPlayChannel: _play),
      _radioTab => const RadioScreen(),
      _malipoTab when paymentsEnabled =>
        MalipoScreen(onSelectPlan: _openPlan),
      _searchTab => SearchScreen(onPlay: _play),
      _settingsTab => SettingsScreen(onSubscribe: _openPlan),
      _ => HomeScreen(
        category: _category,
        onCategory: (value) => setState(() => _category = value),
        onPlay: _play,
        onSubscribe: _openPlan,
        onGoToMalipo: () => _selectTab(_malipoTab),
        onOpenPlanById: (planId) {
          final plan = AppScope.read(context).catalog.planById(planId);
          if (plan != null) {
            _openPlan(plan);
          } else {
            _selectTab(_malipoTab);
          }
        },
        onSeeAll: () => _selectTab(_searchTab),
      ),
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ScreenGuard.setSecure(_tab != _settingsTab);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final radio = state.radio;
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectTab(0);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        resizeToAvoidBottomInset: false,
        body: _page(state.paymentsEnabled),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioMiniBar(radio: radio),
            _BottomNav(
              index: _tab,
              paymentsEnabled: state.paymentsEnabled,
              onSelect: _selectTab,
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.tab, this.label, this.icon, this.activeIcon);

  final int tab;
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.index,
    required this.paymentsEnabled,
    required this.onSelect,
  });

  final int index;
  final bool paymentsEnabled;
  final ValueChanged<int> onSelect;

  static const _items = [
    _NavItem(_homeTab, 'Nyumbani', LucideIcons.house, LucideIcons600.house),
    _NavItem(_ratibaTab, 'Ratiba', LucideIcons.trophy, LucideIcons600.trophy),
    _NavItem(_radioTab, 'Redio', LucideIcons.radio, LucideIcons600.radio),
    _NavItem(_malipoTab, 'Malipo', LucideIcons.crown, LucideIcons600.crown),
    _NavItem(_searchTab, 'Tafuta', LucideIcons.search, LucideIcons600.search),
    _NavItem(
      _settingsTab,
      'Settings',
      LucideIcons.settings,
      LucideIcons600.settings,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final visibleItems = [
      for (final item in _items)
        if (paymentsEnabled || item.tab != _malipoTab) item,
    ];
    return Container(
      height: 72 + bottom,
      padding: EdgeInsets.only(bottom: bottom),
      decoration: const BoxDecoration(
        color: AppColors.navBar,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          for (final item in visibleItems)
            Expanded(
              child: Semantics(
                button: true,
                selected: item.tab == index ? true : null,
                label: item.label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(item.tab),
                  child: _NavButton(item: item, active: item.tab == index),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.active});

  final _NavItem item;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.green : AppColors.navInactive;
    return ExcludeSemantics(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedScale(
            scale: active ? 1.08 : 1,
            duration: const Duration(milliseconds: 200),
            child: Icon(
              active ? item.activeIcon : item.icon,
              size: 20,
              color: color,
            ),
          ),
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: uStyle(8.5, weight: FontWeight.w700, color: color),
                child: Text(item.label, maxLines: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
