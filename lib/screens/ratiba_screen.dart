import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/catalog.dart';
import '../services/ratiba_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

enum _StatusFilter { all, live, upcoming, finished }

enum _RatibaView { matches, table, events }

class RatibaScreen extends StatefulWidget {
  const RatibaScreen({super.key, this.service, this.onPlayChannel});

  final RatibaService? service;
  final ValueChanged<Channel>? onPlayChannel;

  @override
  State<RatibaScreen> createState() => _RatibaScreenState();
}

class _RatibaScreenState extends State<RatibaScreen> {
  late final RatibaService _service = widget.service ?? RatibaService.instance;
  late DateTime _selectedDate = _dayOnly(DateTime.now());
  _RatibaView _view = _RatibaView.matches;
  _StatusFilter _statusFilter = _StatusFilter.all;
  String? _selectedLeague;
  bool _showSearch = false;
  final _searchController = TextEditingController();
  String _query = '';

  List<FootballMatch> _matches = const [];
  bool _loading = true;
  bool _refreshing = false;
  DateTime? _updatedAt;
  Timer? _pollTimer;

  // Standings (Msimamo) tab state — defaults to Tanzania NBC Premier League first.
  String _tableLeagueSlug = 'tanzania/premier-league';
  List<StandingGroup> _tableGroups = const [];
  bool _loadingTable = false;

  // Live Events (Matukio) tab state
  final Map<String, MatchDetail> _liveDetails = {};
  bool _loadingEvents = false;

  static DateTime _dayOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  bool get _isToday => _selectedDate == _dayOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    _loadMatches();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      if (_isToday && (_view == _RatibaView.matches || _view == _RatibaView.events)) {
        _loadMatches(silent: true, force: true);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMatches({bool silent = false, bool force = false}) async {
    final targetDate = _selectedDate;
    final cached = _service.cachedForDate(targetDate);
    if (!silent) {
      setState(() {
        if (cached != null) {
          _matches = cached;
          _loading = false;
          _refreshing = true;
        } else {
          _loading = true;
        }
      });
    } else {
      setState(() => _refreshing = true);
    }

    try {
      final fetched = await _service.fetchMatchesForDate(targetDate, force: force);
      if (!mounted || _selectedDate != targetDate) return;
      setState(() {
        _matches = fetched;
        _loading = false;
        _refreshing = false;
        _updatedAt = DateTime.now();
      });
      if (_view == _RatibaView.events || _isToday) {
        _loadLiveEventsDetails(force: force);
      }
    } catch (_) {
      if (!mounted || _selectedDate != targetDate) return;
      setState(() {
        _loading = false;
        _refreshing = false;
      });
    }
  }

  Future<void> _loadTable({String? slug, bool force = false}) async {
    final target = slug ?? _tableLeagueSlug;
    final cached = _service.cachedStandingGroups(target);
    setState(() {
      _tableLeagueSlug = target;
      if (cached != null && !force) {
        _tableGroups = cached;
        _loadingTable = false;
      } else {
        _loadingTable = true;
      }
    });
    try {
      final groups = await _service.fetchLeagueStandingGroups(target, force: force);
      if (!mounted || _tableLeagueSlug != target) return;
      setState(() {
        _tableGroups = groups;
        _loadingTable = false;
      });
    } catch (_) {
      if (!mounted || _tableLeagueSlug != target) return;
      setState(() => _loadingTable = false);
    }
  }

  Future<void> _loadLiveEventsDetails({bool force = false}) async {
    final candidates = [
      ..._matches.where((m) => m.isLive),
      ..._matches.where((m) => m.isFinished),
    ].take(12).toList();
    if (candidates.isEmpty) return;
    final toFetch = force
        ? candidates
        : candidates.where((m) => !_liveDetails.containsKey(m.id)).toList();
    if (toFetch.isEmpty) return;
    if (mounted) setState(() => _loadingEvents = true);
    try {
      final results = await Future.wait([
        for (final m in toFetch)
          _service
              .fetchMatchDetail(m)
              .then((d) => MapEntry(m.id, d))
              .catchError((_) => MapEntry(m.id, const MatchDetail())),
      ]);
      if (!mounted) return;
      setState(() {
        for (final entry in results) {
          if (entry.value.events.isNotEmpty) {
            _liveDetails[entry.key] = entry.value;
          }
        }
        _loadingEvents = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingEvents = false);
    }
  }

  void _selectView(_RatibaView next) {
    if (_view == next) return;
    HapticFeedback.selectionClick();
    setState(() => _view = next);
    if (next == _RatibaView.table && _tableGroups.isEmpty) {
      _loadTable();
    } else if (next == _RatibaView.events) {
      _loadLiveEventsDetails();
    }
  }

  void _selectDate(DateTime date) {
    final normalized = _dayOnly(date);
    if (normalized == _selectedDate) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedDate = normalized;
      _selectedLeague = null;
      _statusFilter = _StatusFilter.all;
    });
    _loadMatches();
  }

  Future<void> _pickCustomDate() async {
    final now = _dayOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: now.subtract(const Duration(days: 60)),
      lastDate: now.add(const Duration(days: 60)),
      builder: (context, child) => Theme(
        data: AppTheme.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppColors.green,
            onPrimary: AppColors.ink,
            surface: AppColors.surface,
            onSurface: AppColors.text,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) _selectDate(picked);
  }

  List<FootballMatch> get _filteredMatches {
    final q = _query.trim().toLowerCase();
    return _matches.where((m) {
      if (_statusFilter == _StatusFilter.live && !m.isLive) return false;
      if (_statusFilter == _StatusFilter.upcoming && !m.isUpcoming) return false;
      if (_statusFilter == _StatusFilter.finished && !m.isFinished) return false;
      if (_selectedLeague != null) {
        final key = m.leagueSlug != 'all' ? m.leagueSlug : m.leagueName;
        if (key != _selectedLeague) return false;
      }
      if (q.isNotEmpty) {
        final hay = '${m.home.name} ${m.away.name} ${m.leagueName} ${m.venue}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final liveMatches = _matches.where((m) => m.isLive).toList();
    final upcomingCount = _matches.where((m) => m.isUpcoming).length;
    final finishedCount = _matches.where((m) => m.isFinished).length;
    final allGroups = RatibaService.groupByLeague(_matches);
    final visibleMatches = _filteredMatches;
    final visibleGroups = RatibaService.groupByLeague(visibleMatches);
    final liveFeed = RatibaService.buildLiveEventsFeed(_matches, _liveDetails);
    final channels = state.catalog.channels;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: AppColors.ink,
        backgroundColor: AppColors.green,
        onRefresh: () async {
          HapticFeedback.mediumImpact();
          if (_view == _RatibaView.table) {
            await _loadTable(force: true);
          } else {
            await _loadMatches(silent: true, force: true);
          }
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(liveMatches.length),
                    const SizedBox(height: 14),
                    _buildViewSwitcher(
                      liveCount: liveMatches.length,
                      eventsCount: liveFeed.length,
                    ),
                    if (_showSearch && _view == _RatibaView.matches) ...[
                      const SizedBox(height: 12),
                      _buildSearchBar(),
                    ],
                    if (_view == _RatibaView.matches) ...[
                      const SizedBox(height: 14),
                      _DateStrip(
                        selected: _selectedDate,
                        onSelect: _selectDate,
                      ),
                      const SizedBox(height: 12),
                      _buildStatusFilters(
                        total: _matches.length,
                        live: liveMatches.length,
                        upcoming: upcomingCount,
                        finished: finishedCount,
                      ),
                      if (allGroups.length > 1) ...[
                        const SizedBox(height: 10),
                        _buildLeagueChips(allGroups),
                      ],
                    ] else if (_view == _RatibaView.table) ...[
                      const SizedBox(height: 14),
                      _buildTableLeagueChips(),
                    ],
                  ],
                ),
              ),
            ),
            if (_view == _RatibaView.matches) ...[
              if (!_loading &&
                  liveMatches.isNotEmpty &&
                  _query.isEmpty &&
                  _selectedLeague == null &&
                  _statusFilter != _StatusFilter.upcoming &&
                  _statusFilter != _StatusFilter.finished)
                SliverToBoxAdapter(
                  child: _LiveSpotlight(
                    matches: liveMatches,
                    onOpen: _openMatchDetail,
                    onWatchLive: widget.onPlayChannel != null && channels.isNotEmpty
                        ? _watchMatchLive
                        : null,
                  ),
                ),
              if (_loading)
                const SliverToBoxAdapter(child: _RatibaSkeleton())
              else if (visibleGroups.isEmpty)
                SliverToBoxAdapter(
                  child: _EmptyRatiba(
                    hasSearch: _query.trim().isNotEmpty,
                    liveOnly: _statusFilter == _StatusFilter.live,
                    onReset: () => setState(() {
                      _statusFilter = _StatusFilter.all;
                      _selectedLeague = null;
                      _query = '';
                      _searchController.clear();
                    }),
                    onRetry: () => _loadMatches(force: true),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                  sliver: SliverList.builder(
                    itemCount: visibleGroups.length,
                    itemBuilder: (context, index) {
                      final group = visibleGroups[index];
                      return _LeagueSection(
                        group: group,
                        onMatchTap: _openMatchDetail,
                        onWatchLive: widget.onPlayChannel != null && channels.isNotEmpty
                            ? _watchMatchLive
                            : null,
                        onStandingsTap: RatibaService.supportsStandings(group.slug)
                            ? () => _openLeagueStandings(group)
                            : null,
                      );
                    },
                  ),
                ),
            ] else if (_view == _RatibaView.table)
              ..._buildTableSlivers()
            else
              ..._buildLiveEventsSlivers(liveMatches, liveFeed),
          ],
        ),
      ),
    );
  }

  Widget _buildViewSwitcher({required int liveCount, required int eventsCount}) {
    final items = [
      (_RatibaView.matches, 'Mechi', LucideIcons.calendar, null),
      (_RatibaView.table, 'Msimamo', LucideIcons.listOrdered, null),
      (
        _RatibaView.events,
        'Matukio',
        LucideIcons.zap,
        liveCount > 0 ? liveCount : (eventsCount > 0 ? eventsCount : null),
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          for (final (mode, label, icon, badge) in items)
            Expanded(
              child: Pressable(
                onTap: () => _selectView(mode),
                scale: 0.96,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                  decoration: BoxDecoration(
                    color: _view == mode ? AppColors.green : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 14,
                        color: _view == mode ? AppColors.ink : AppColors.muted,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: uStyle(
                            11.5,
                            weight: FontWeight.w800,
                            color: _view == mode ? AppColors.ink : AppColors.text,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: _view == mode
                                ? AppColors.ink.withValues(alpha: 0.16)
                                : (liveCount > 0 ? AppColors.red : AppColors.surface2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$badge',
                            style: uStyle(
                              8.5,
                              weight: FontWeight.w900,
                              color: _view == mode ? AppColors.ink : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTableLeagueChips() {
    final leagues = RatibaService.standingsLeagues;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (var i = 0; i < leagues.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            _LeagueChip(
              label: leagues[i].displayShort,
              logoUrl: leagues[i].logoUrl,
              selected: _tableLeagueSlug == leagues[i].slug,
              onTap: () => _loadTable(slug: leagues[i].slug),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildTableSlivers() {
    final spec = RatibaService.specForSlug(_tableLeagueSlug);
    if (_loadingTable) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 64),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.green, strokeWidth: 2.2),
            ),
          ),
        ),
      ];
    }
    if (_tableGroups.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 52, 28, 40),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.line),
                  ),
                  child: const Icon(LucideIcons.listOrdered, color: AppColors.muted, size: 24),
                ),
                const SizedBox(height: 14),
                Text(
                  'Msimamo wa ${spec?.name ?? 'ligi hii'} haupatikani kwa sasa',
                  textAlign: TextAlign.center,
                  style: uStyle(14, weight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Chagua ligi nyingine hapo juu au jaribu kusasisha.',
                  textAlign: TextAlign.center,
                  style: uStyle(11.5, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Sasisha msimamo',
                  expand: false,
                  onTap: () => _loadTable(force: true),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: (spec?.logoUrl.isNotEmpty ?? false)
                    ? CachedNetworkImage(
                        imageUrl: spec!.logoUrl,
                        fit: BoxFit.contain,
                        errorWidget: (_, _, _) =>
                            const Icon(LucideIcons.trophy, size: 15, color: AppColors.ink),
                      )
                    : const Icon(LucideIcons.trophy, size: 15, color: AppColors.ink),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spec?.name ?? 'Msimamo wa Ligi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uStyle(14, weight: FontWeight.w800),
                    ),
                    Text(
                      _tableGroups.length > 1
                          ? 'Makundi ${_tableGroups.length} • Msimu wa sasa'
                          : 'Timu ${_tableGroups.first.rows.length} • Msimu wa sasa',
                      style: uStyle(10, color: AppColors.muted, weight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
          child: _StandingsGroupsColumn(groups: _tableGroups),
        ),
      ),
    ];
  }

  List<Widget> _buildLiveEventsSlivers(
    List<FootballMatch> liveMatches,
    List<LiveFeedEvent> feed,
  ) {
    return [
      if (liveMatches.isNotEmpty)
        SliverToBoxAdapter(
          child: _LiveSpotlight(
            matches: liveMatches,
            onOpen: _openMatchDetail,
            onWatchLive: widget.onPlayChannel != null && AppScope.of(context).catalog.channels.isNotEmpty
                ? _watchMatchLive
                : null,
          ),
        ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
          child: Row(
            children: [
              const _PulsingDot(color: AppColors.green, size: 7),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Matukio ya Mechi (${feed.length})',
                  style: uStyle(14, weight: FontWeight.w800),
                ),
              ),
              if (_loadingEvents)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.8, color: AppColors.green),
                ),
            ],
          ),
        ),
      ),
      if (_loading && feed.isEmpty)
        const SliverToBoxAdapter(child: _RatibaSkeleton())
      else if (feed.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 42, 28, 40),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.line),
                  ),
                  child: const Icon(LucideIcons.zap, color: AppColors.muted, size: 24),
                ),
                const SizedBox(height: 14),
                Text(
                  'Hakuna matukio ya moja kwa moja bado',
                  textAlign: TextAlign.center,
                  style: uStyle(14.5, weight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Magoli, kadi nyekundu na matukio muhimu ya mechi za leo yataonekana hapa papo hapo.',
                  textAlign: TextAlign.center,
                  style: uStyle(11.5, color: AppColors.muted, height: 1.4),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Angalia mechi za leo',
                  expand: false,
                  onTap: () => _selectView(_RatibaView.matches),
                ),
              ],
            ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 28),
          sliver: SliverList.separated(
            itemCount: feed.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _LiveEventCard(
              item: feed[index],
              onTap: () => _openMatchDetail(feed[index].match),
            ),
          ),
        ),
    ];
  }

  Widget _buildHeader(int liveCount) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Ratiba',
                    style: uStyle(24, weight: FontWeight.w800, letterSpacing: -0.8),
                  ),
                  if (liveCount > 0) ...[
                    const SizedBox(width: 9),
                    Pressable(
                      onTap: () => setState(() {
                        _view = _RatibaView.matches;
                        _statusFilter = _statusFilter == _StatusFilter.live
                            ? _StatusFilter.all
                            : _StatusFilter.live;
                      }),
                      scale: 0.94,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.red.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.red.withValues(alpha: 0.65)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const _PulsingDot(color: AppColors.red, size: 6),
                            const SizedBox(width: 5),
                            Text(
                              '$liveCount LIVE',
                              style: uStyle(
                                9,
                                weight: FontWeight.w800,
                                color: AppColors.red,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      _formatHeaderDate(_selectedDate),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uStyle(11, weight: FontWeight.w600, color: AppColors.muted),
                    ),
                  ),
                  if (_refreshing) ...[
                    const SizedBox(width: 6),
                    const SizedBox(
                      width: 10,
                      height: 10,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: AppColors.green,
                      ),
                    ),
                  ] else if (_updatedAt != null && _isToday) ...[
                    const SizedBox(width: 5),
                    Text(
                      '• ${_two(_updatedAt!.hour)}:${_two(_updatedAt!.minute)}',
                      style: uStyle(10, weight: FontWeight.w600, color: AppColors.green),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (_view == _RatibaView.matches) ...[
          CircleIconButton(
            icon: _showSearch ? LucideIcons.x : LucideIcons.search,
            label: 'Tafuta mechi',
            iconSize: 18,
            onTap: () => setState(() {
              _showSearch = !_showSearch;
              if (!_showSearch) {
                _query = '';
                _searchController.clear();
              }
            }),
          ),
          const SizedBox(width: 8),
          CircleIconButton(
            icon: LucideIcons.calendar,
            label: 'Chagua tarehe',
            iconSize: 18,
            onTap: _pickCustomDate,
          ),
        ] else
          CircleIconButton(
            icon: LucideIcons.rotateCw,
            label: 'Sasisha',
            iconSize: 18,
            onTap: () {
              HapticFeedback.selectionClick();
              if (_view == _RatibaView.table) {
                _loadTable(force: true);
              } else {
                _loadMatches(silent: true, force: true);
              }
            },
          ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.search, size: 17, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              style: uStyle(12, color: Colors.white),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Tafuta timu au ligi (mf. Arsenal, Simba, UCL)...',
                hintStyle: uStyle(12, color: AppColors.muted),
              ),
            ),
          ),
          if (_query.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                setState(() => _query = '');
              },
              child: const Icon(LucideIcons.x, size: 16, color: AppColors.muted),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusFilters({
    required int total,
    required int live,
    required int upcoming,
    required int finished,
  }) {
    final items = [
      (_StatusFilter.all, 'Zote ($total)', false),
      (_StatusFilter.live, 'Live ($live)', true),
      (_StatusFilter.upcoming, 'Zijazo ($upcoming)', false),
      (_StatusFilter.finished, 'Matokeo ($finished)', false),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Pressable(
              onTap: () => setState(() => _statusFilter = items[i].$1),
              scale: 0.95,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(
                  color: _statusFilter == items[i].$1
                      ? (items[i].$3 ? AppColors.red : AppColors.green)
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: _statusFilter == items[i].$1
                        ? (items[i].$3 ? AppColors.red : AppColors.green)
                        : AppColors.line,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (items[i].$3) ...[
                      _PulsingDot(
                        color: _statusFilter == items[i].$1 ? Colors.white : AppColors.red,
                        size: 6,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      items[i].$2,
                      style: uStyle(
                        11,
                        weight: FontWeight.w700,
                        color: _statusFilter == items[i].$1
                            ? (items[i].$3 ? Colors.white : AppColors.ink)
                            : AppColors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLeagueChips(List<LeagueGroup> groups) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _LeagueChip(
            label: 'Ligi zote',
            selected: _selectedLeague == null,
            onTap: () => setState(() => _selectedLeague = null),
          ),
          for (final g in groups.take(16)) ...[
            const SizedBox(width: 7),
            _LeagueChip(
              label: _shortLeagueLabel(g.slug, g.name),
              logoUrl: g.logoUrl,
              selected: _selectedLeague == g.slug,
              live: g.liveCount > 0,
              onTap: () => setState(() {
                _selectedLeague = _selectedLeague == g.slug ? null : g.slug;
              }),
            ),
          ],
        ],
      ),
    );
  }

  void _openMatchDetail(FootballMatch match) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MatchDetailSheet(
        match: match,
        service: _service,
        onPlayChannel: widget.onPlayChannel,
      ),
    );
  }

  void _watchMatchLive(FootballMatch match) {
    final play = widget.onPlayChannel;
    if (play == null) return;
    final state = AppScope.read(context);
    final matched = RatibaChannelMatcher.forMatch(match, state.catalog.channels);
    if (matched.isEmpty) {
      showAppToast(context, 'Hakuna chaneli za michezo zilizopatikana kwa sasa.');
      return;
    }
    HapticFeedback.selectionClick();
    if (matched.length == 1) {
      play(matched.first);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WatchMatchChannelsSheet(
        match: match,
        channels: matched,
        onSelectChannel: (channel) {
          Navigator.of(context).pop();
          play(channel);
        },
      ),
    );
  }

  void _openLeagueStandings(LeagueGroup group) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _StandingsSheet(group: group, service: _service),
    );
  }

  static String _shortLeagueLabel(String slug, String fallback) {
    for (final spec in RatibaService.priorityLeagues) {
      if (spec.slug == slug) return spec.displayShort;
    }
    return fallback.length > 18 ? '${fallback.substring(0, 17)}…' : fallback;
  }

  static String _formatHeaderDate(DateTime date) {
    final today = _dayOnly(DateTime.now());
    final diff = date.difference(today).inDays;
    final dayNames = ['Jumatatu', 'Jumanne', 'Jumatano', 'Alhamisi', 'Ijumaa', 'Jumamosi', 'Jumapili'];
    final months = ['Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun', 'Jul', 'Ago', 'Sep', 'Okt', 'Nov', 'Des'];
    final formatted = '${dayNames[date.weekday - 1]}, ${date.day} ${months[date.month - 1]}';
    if (diff == 0) return 'Leo • $formatted';
    if (diff == -1) return 'Jana • $formatted';
    if (diff == 1) return 'Kesho • $formatted';
    return formatted;
  }
}

class _DateStrip extends StatelessWidget {
  const _DateStrip({required this.selected, required this.onSelect});

  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final base = DateTime(today.year, today.month, today.day);
    final days = [for (var d = -2; d <= 4; d++) base.add(Duration(days: d))];
    const shortWeekdays = ['JTT', 'JNN', 'JTN', 'ALH', 'IJM', 'JMS', 'JMP'];
    const months = ['Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun', 'Jul', 'Ago', 'Sep', 'Okt', 'Nov', 'Des'];

    return Row(
      children: [
        for (var i = 0; i < days.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Builder(
              builder: (_) {
                final day = days[i];
                final active = day == selected;
                final isToday = day == base;
                final topLabel = switch (day.difference(base).inDays) {
                  -1 => 'JANA',
                  0 => 'LEO',
                  1 => 'KESHO',
                  _ => shortWeekdays[day.weekday - 1],
                };
                return Pressable(
                  onTap: () => onSelect(day),
                  scale: 0.94,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                    decoration: BoxDecoration(
                      color: active ? AppColors.green : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: active
                            ? AppColors.green
                            : isToday
                            ? AppColors.green.withValues(alpha: 0.45)
                            : AppColors.line,
                      ),
                    ),
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            topLabel,
                            style: uStyle(
                              8,
                              weight: FontWeight.w800,
                              color: active
                                  ? AppColors.ink
                                  : isToday
                                  ? AppColors.green
                                  : AppColors.muted,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${day.day}',
                          style: uStyle(
                            14,
                            weight: FontWeight.w800,
                            color: active ? AppColors.ink : AppColors.text,
                          ),
                        ),
                        Text(
                          months[day.month - 1],
                          style: uStyle(
                            8,
                            weight: FontWeight.w600,
                            color: active ? AppColors.ink.withValues(alpha: 0.75) : AppColors.dim,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _LeagueChip extends StatelessWidget {
  const _LeagueChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.logoUrl = '',
    this.live = false,
  });

  final String label;
  final String logoUrl;
  final bool selected;
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface2 : AppColors.backdrop,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.green : AppColors.line.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (logoUrl.isNotEmpty) ...[
              Container(
                width: 16,
                height: 16,
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  shape: BoxShape.circle,
                ),
                child: CachedNetworkImage(
                  imageUrl: logoUrl,
                  fit: BoxFit.contain,
                  errorWidget: (_, _, _) => const Icon(LucideIcons.trophy, size: 10, color: AppColors.ink),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: uStyle(
                10,
                weight: FontWeight.w700,
                color: selected ? AppColors.green : AppColors.muted,
              ),
            ),
            if (live) ...[
              const SizedBox(width: 5),
              const LiveDot(size: 5, ring: false),
            ],
          ],
        ),
      ),
    );
  }
}

class _LiveSpotlight extends StatelessWidget {
  const _LiveSpotlight({
    required this.matches,
    required this.onOpen,
    this.onWatchLive,
  });

  final List<FootballMatch> matches;
  final ValueChanged<FootballMatch> onOpen;
  final ValueChanged<FootballMatch>? onWatchLive;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final showWatch = onWatchLive != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
          child: Row(
            children: [
              const _PulsingDot(color: AppColors.red, size: 7),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Mechi Zinazoendelea Sasa',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uStyle(14, weight: FontWeight.w800, letterSpacing: -0.2),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: showWatch ? 186 : 152,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: matches.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final m = matches[index];
              final canWatchAny = RatibaChannelMatcher.forMatch(
                m,
                state.catalog.channels,
              ).any(state.canWatch);
              return Pressable(
                onTap: () => onOpen(m),
                scale: 0.97,
                child: Container(
                  width: 268,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF1A2D47), Color(0xFF121F33)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.green.withValues(alpha: 0.55), width: 1.2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          if (m.leagueLogo.isNotEmpty) ...[
                            Container(
                              width: 16,
                              height: 16,
                              padding: const EdgeInsets.all(1.5),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: CachedNetworkImage(
                                imageUrl: m.leagueLogo,
                                fit: BoxFit.contain,
                                errorWidget: (_, _, _) => const SizedBox.shrink(),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              m.leagueName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: uStyle(10, weight: FontWeight.w700, color: AppColors.muted),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.red,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              m.liveBadgeText,
                              style: uStyle(9, weight: FontWeight.w800, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                TeamCrest(team: m.home, size: 36),
                                const SizedBox(height: 5),
                                Text(
                                  m.home.shortName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: uStyle(11, weight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Column(
                              children: [
                                Text(
                                  '${m.homeScore ?? 0} - ${m.awayScore ?? 0}',
                                  style: uStyle(
                                    25,
                                    weight: FontWeight.w800,
                                    color: AppColors.green,
                                    letterSpacing: -0.5,
                                  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'MUBASHARA',
                                  style: uStyle(
                                    8,
                                    weight: FontWeight.w800,
                                    color: AppColors.red,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                TeamCrest(team: m.away, size: 36),
                                const SizedBox(height: 5),
                                Text(
                                  m.away.shortName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: uStyle(11, weight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      if (m.goals.isNotEmpty) ...[
                        Text(
                          m.goals
                              .take(3)
                              .map((g) => '${g.playerName} ${g.minute}')
                              .join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: uStyle(9, weight: FontWeight.w600, color: AppColors.muted),
                        ),
                        const SizedBox(height: 6),
                      ],
                      if (showWatch)
                        Pressable(
                          onTap: () => onWatchLive!(m),
                          scale: 0.96,
                          child: Container(
                            height: 32,
                            decoration: BoxDecoration(
                              color: canWatchAny ? AppColors.green : const Color(0xFFFFC53D),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  canWatchAny ? LucideIcons.tv : LucideIcons.lock,
                                  size: 13,
                                  color: AppColors.ink,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  canWatchAny ? 'Tazama Live' : 'Lipia • Tazama Live',
                                  style: uStyle(
                                    10.5,
                                    weight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LeagueSection extends StatelessWidget {
  const _LeagueSection({
    required this.group,
    required this.onMatchTap,
    this.onWatchLive,
    this.onStandingsTap,
  });

  final LeagueGroup group;
  final ValueChanged<FootballMatch> onMatchTap;
  final ValueChanged<FootballMatch>? onWatchLive;
  final VoidCallback? onStandingsTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: group.logoUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: group.logoUrl,
                          fit: BoxFit.contain,
                          errorWidget: (_, _, _) =>
                              const Icon(LucideIcons.trophy, size: 13, color: AppColors.ink),
                        )
                      : const Icon(LucideIcons.trophy, size: 13, color: AppColors.ink),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uStyle(13, weight: FontWeight.w800, letterSpacing: -0.2),
                  ),
                ),
                if (group.liveCount > 0) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.red.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${group.liveCount} LIVE',
                      style: uStyle(8.5, weight: FontWeight.w800, color: AppColors.red),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (onStandingsTap != null)
                  Pressable(
                    onTap: onStandingsTap,
                    scale: 0.94,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.listOrdered, size: 11, color: AppColors.green),
                          const SizedBox(width: 4),
                          Text(
                            'Msimamo',
                            style: uStyle(9, weight: FontWeight.w700, color: AppColors.text),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.line.withValues(alpha: 0.85)),
            ),
            child: Column(
              children: [
                for (var i = 0; i < group.matches.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: AppColors.line.withValues(alpha: 0.5)),
                  _MatchRow(
                    match: group.matches[i],
                    onTap: () => onMatchTap(group.matches[i]),
                    onWatchLive: onWatchLive != null && group.matches[i].isLive
                        ? () => onWatchLive!(group.matches[i])
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({
    required this.match,
    required this.onTap,
    this.onWatchLive,
  });

  final FootballMatch match;
  final VoidCallback onTap;
  final VoidCallback? onWatchLive;

  @override
  Widget build(BuildContext context) {
    final homeWon =
        match.isFinished && (match.homeScore ?? 0) > (match.awayScore ?? 0);
    final awayWon =
        match.isFinished && (match.awayScore ?? 0) > (match.homeScore ?? 0);

    return Pressable(
      onTap: onTap,
      scale: 0.985,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 54,
                  child: _StatusColumn(match: match),
                ),
                Container(
                  width: 1,
                  height: 40,
                  margin: const EdgeInsets.only(right: 11),
                  color: match.isLive
                      ? AppColors.red.withValues(alpha: 0.55)
                      : AppColors.line.withValues(alpha: 0.6),
                ),
                Expanded(
                  child: Column(
                    children: [
                      _TeamScoreLine(
                        team: match.home,
                        score: match.homeScore,
                        isLive: match.isLive,
                        highlight: homeWon || match.isLive,
                        dim: awayWon,
                        redCards: match.homeRedCards,
                      ),
                      const SizedBox(height: 8),
                      _TeamScoreLine(
                        team: match.away,
                        score: match.awayScore,
                        isLive: match.isLive,
                        highlight: awayWon || match.isLive,
                        dim: homeWon,
                        redCards: match.awayRedCards,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (onWatchLive != null) ...[
                  Pressable(
                    onTap: onWatchLive,
                    scale: 0.94,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.green,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.tv, size: 11, color: AppColors.ink),
                          const SizedBox(width: 4),
                          Text(
                            'Tazama',
                            style: uStyle(9, weight: FontWeight.w800, color: AppColors.ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else
                  const Icon(LucideIcons.chevronRight, size: 15, color: AppColors.dim),
              ],
            ),
            if (match.goals.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.backdrop.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  match.goals
                      .map((g) {
                        final suffix = g.kind == MatchEventKind.penalty
                            ? ' (P)'
                            : g.kind == MatchEventKind.ownGoal
                            ? ' (OG)'
                            : '';
                        return '⚽ ${g.playerName} ${g.minute}$suffix';
                      })
                      .join('   '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uStyle(9.5, weight: FontWeight.w600, color: AppColors.muted),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusColumn extends StatelessWidget {
  const _StatusColumn({required this.match});

  final FootballMatch match;

  @override
  Widget build(BuildContext context) {
    if (match.isLive) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _PulsingDot(color: AppColors.red, size: 6),
          const SizedBox(height: 4),
          Text(
            match.liveBadgeText,
            textAlign: TextAlign.center,
            style: uStyle(
              11,
              weight: FontWeight.w800,
              color: AppColors.green,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      );
    }
    if (match.isFinished) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            match.statusDetail.isNotEmpty ? match.statusDetail : 'FT',
            textAlign: TextAlign.center,
            style: uStyle(11, weight: FontWeight.w800, color: AppColors.muted),
          ),
          const SizedBox(height: 2),
          Text(
            'IMEISHA',
            style: uStyle(7, weight: FontWeight.w700, color: AppColors.dim, letterSpacing: 0.3),
          ),
        ],
      );
    }
    final t = match.startTime;
    final diff = t.difference(DateTime.now());
    final soon = !diff.isNegative && diff.inMinutes < 180;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_two(t.hour)}:${_two(t.minute)}',
          style: uStyle(
            12,
            weight: FontWeight.w800,
            color: soon ? AppColors.green : AppColors.text,
          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        if (soon) ...[
          const SizedBox(height: 2),
          Text(
            diff.inMinutes < 60 ? '${diff.inMinutes}m' : '${diff.inHours}h ${diff.inMinutes % 60}m',
            style: uStyle(8, weight: FontWeight.w700, color: AppColors.green),
          ),
        ],
      ],
    );
  }
}

class _TeamScoreLine extends StatelessWidget {
  const _TeamScoreLine({
    required this.team,
    required this.score,
    required this.isLive,
    required this.highlight,
    required this.dim,
    required this.redCards,
  });

  final TeamInfo team;
  final int? score;
  final bool isLive;
  final bool highlight;
  final bool dim;
  final int redCards;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        TeamCrest(team: team, size: 24),
        const SizedBox(width: 9),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  team.shortName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uStyle(
                    13,
                    weight: highlight ? FontWeight.w800 : FontWeight.w600,
                    color: dim ? AppColors.muted : AppColors.text,
                  ),
                ),
              ),
              if (redCards > 0) ...[
                const SizedBox(width: 5),
                for (var i = 0; i < redCards && i < 2; i++)
                  Container(
                    width: 7,
                    height: 10,
                    margin: const EdgeInsets.only(right: 2),
                    decoration: BoxDecoration(
                      color: AppColors.red,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (score != null)
          Container(
            constraints: const BoxConstraints(minWidth: 24),
            alignment: Alignment.centerRight,
            child: Text(
              '$score',
              style: uStyle(
                15,
                weight: FontWeight.w800,
                color: isLive
                    ? AppColors.green
                    : dim
                    ? AppColors.muted
                    : AppColors.text,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
      ],
    );
  }
}

/// Official team crest with crisp caching and a club-colored shield fallback.
class TeamCrest extends StatelessWidget {
  const TeamCrest({super.key, required this.team, this.size = 28});

  final TeamInfo team;
  final double size;

  Color _parseColor() {
    final hex = team.colorHex.replaceFirst('#', '').trim();
    if (hex.length == 6) {
      final val = int.tryParse('FF$hex', radix: 16);
      if (val != null) return Color(val);
    }
    return AppColors.surface2;
  }

  @override
  Widget build(BuildContext context) {
    final url = team.effectiveLogoUrl;
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _parseColor(),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Text(
            team.abbreviation,
            style: uStyle(size * 0.34, weight: FontWeight.w800, color: Colors.white),
          ),
        ),
      ),
    );

    if (url.isEmpty) return fallback;
    return SizedBox(
      width: size,
      height: size,
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        placeholder: (_, _) => Container(
          decoration: BoxDecoration(
            color: AppColors.surface2.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
        ),
        errorWidget: (_, _, _) => fallback,
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color, this.size = 6});

  final Color color;
  final double size;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 1.0).animate(_ctrl),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _RatibaSkeleton extends StatelessWidget {
  const _RatibaSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      child: Column(
        children: [
          for (var g = 0; g < 3; g++) ...[
            if (g > 0) const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 150,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              height: 148,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line.withValues(alpha: 0.6)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyRatiba extends StatelessWidget {
  const _EmptyRatiba({
    required this.hasSearch,
    required this.liveOnly,
    required this.onReset,
    required this.onRetry,
  });

  final bool hasSearch;
  final bool liveOnly;
  final VoidCallback onReset;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 48, 28, 40),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.line),
            ),
            child: Icon(
              liveOnly ? LucideIcons.radio : LucideIcons.trophy,
              color: AppColors.muted,
              size: 24,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            liveOnly
                ? 'Hakuna mechi live kwa sasa'
                : hasSearch
                ? 'Hakuna mechi iliyopatikana'
                : 'Hakuna ratiba ya mechi leo',
            textAlign: TextAlign.center,
            style: uStyle(15, weight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            liveOnly
                ? 'Angalia mechi zote za leo au chagua tarehe nyingine hapo juu.'
                : 'Jaribu kuchagua tarehe nyingine au vuta chini kusasisha.',
            textAlign: TextAlign.center,
            style: uStyle(11.5, color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: 18),
          AppButton(
            label: liveOnly || hasSearch ? 'Onyesha mechi zote' : 'Sasisha ratiba',
            expand: false,
            onTap: liveOnly || hasSearch ? onReset : onRetry,
          ),
        ],
      ),
    );
  }
}

class _MatchDetailSheet extends StatefulWidget {
  const _MatchDetailSheet({
    required this.match,
    required this.service,
    this.onPlayChannel,
  });

  final FootballMatch match;
  final RatibaService service;
  final ValueChanged<Channel>? onPlayChannel;

  @override
  State<_MatchDetailSheet> createState() => _MatchDetailSheetState();
}

class _MatchDetailSheetState extends State<_MatchDetailSheet> {
  MatchDetail? _detail;
  List<StandingGroup> _standingGroups = const [];
  bool _loading = true;
  bool _refreshing = false;
  int _tab = 0;
  Timer? _livePoll;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.match.isLive) {
      _livePoll = Timer.periodic(const Duration(seconds: 25), (_) {
        if (mounted) _load(silent: true);
      });
    }
  }

  @override
  void dispose() {
    _livePoll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (silent && mounted) setState(() => _refreshing = true);
    try {
      final detail = await widget.service.fetchMatchDetail(widget.match);
      var groups = detail.standingGroups;
      if (groups.isEmpty && RatibaService.supportsStandings(widget.match.leagueSlug)) {
        groups = await widget.service.fetchLeagueStandingGroups(
          widget.match.leagueSlug,
          force: silent,
        );
      }
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _standingGroups = groups;
        _loading = false;
        _refreshing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _detail ??= const MatchDetail();
        _loading = false;
        _refreshing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final detail = _detail;
    final maxH = MediaQuery.sizeOf(context).height * 0.86;

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: const BoxDecoration(
        color: AppColors.sheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.line,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    if (m.leagueLogo.isNotEmpty) ...[
                      Container(
                        width: 20,
                        height: 20,
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: CachedNetworkImage(
                          imageUrl: m.leagueLogo,
                          fit: BoxFit.contain,
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        m.leagueName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uStyle(12, weight: FontWeight.w700, color: AppColors.muted),
                      ),
                    ),
                    if (_refreshing)
                      const Padding(
                        padding: EdgeInsets.only(right: 10),
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: AppColors.green,
                          ),
                        ),
                      )
                    else
                      GestureDetector(
                        onTap: () => _load(silent: true),
                        child: const Padding(
                          padding: EdgeInsets.only(right: 12),
                          child: Icon(LucideIcons.rotateCw, size: 17, color: AppColors.muted),
                        ),
                      ),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(LucideIcons.x, size: 20, color: AppColors.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          TeamCrest(team: m.home, size: 52),
                          const SizedBox(height: 8),
                          Text(
                            m.home.shortName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: uStyle(13, weight: FontWeight.w800),
                          ),
                          if (m.home.form.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            _FormPills(form: m.home.form),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Column(
                        children: [
                          if (m.isUpcoming)
                            Text(
                              '${_two(m.startTime.hour)}:${_two(m.startTime.minute)}',
                              style: uStyle(26, weight: FontWeight.w800, color: AppColors.green)
                                  .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                            )
                          else
                            Text(
                              '${m.homeScore ?? 0} - ${m.awayScore ?? 0}',
                              style: uStyle(
                                30,
                                weight: FontWeight.w800,
                                color: m.isLive ? AppColors.green : AppColors.text,
                              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                            ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: m.isLive
                                  ? AppColors.red
                                  : AppColors.surface2,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              m.isLive
                                  ? 'LIVE • ${m.liveBadgeText}'
                                  : m.isFinished
                                  ? (m.statusDetail.isNotEmpty ? m.statusDetail : 'FT')
                                  : 'HAIJAANZA',
                              style: uStyle(
                                9.5,
                                weight: FontWeight.w800,
                                color: m.isLive ? Colors.white : AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          TeamCrest(team: m.away, size: 52),
                          const SizedBox(height: 8),
                          Text(
                            m.away.shortName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: uStyle(13, weight: FontWeight.w800),
                          ),
                          if (m.away.form.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            _FormPills(form: m.away.form),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if ((detail?.venue ?? m.venue).isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(LucideIcons.mapPin, size: 12, color: AppColors.muted),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          detail?.venue.isNotEmpty == true ? detail!.venue : m.venue,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: uStyle(10.5, color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                ],
                if (widget.onPlayChannel != null && !m.isFinished)
                  _MatchWatchChannelsBar(
                    match: m,
                    onSelectChannel: (channel) {
                      Navigator.of(context).pop();
                      widget.onPlayChannel!(channel);
                    },
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.backdrop,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  for (final (idx, label) in const [
                    (0, 'Matukio'),
                    (1, 'Takwimu'),
                    (2, 'Vikosi'),
                    (3, 'Msimamo'),
                  ])
                    Expanded(
                      child: Pressable(
                        onTap: () => setState(() => _tab = idx),
                        scale: 0.96,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _tab == idx ? AppColors.green : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: uStyle(
                              11,
                              weight: FontWeight.w800,
                              color: _tab == idx ? AppColors.ink : AppColors.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.green, strokeWidth: 2.2),
                  )
                : switch (_tab) {
                    0 => _EventsTab(
                        events: detail!.events.isNotEmpty ? detail.events : m.goals,
                        home: m.home,
                        away: m.away,
                      ),
                    1 => _StatsTab(stats: detail!.stats, home: m.home, away: m.away),
                    2 => _LineupsTab(
                        home: m.home,
                        away: m.away,
                        homeStarters: detail!.homeStarters,
                        homeSubs: detail.homeSubs,
                        awayStarters: detail.awayStarters,
                        awaySubs: detail.awaySubs,
                      ),
                    _ => _StandingsTable(
                        groups: _standingGroups,
                        highlightIds: {m.home.id, m.away.id},
                      ),
                  },
          ),
        ],
      ),
    );
  }
}

class _FormPills extends StatelessWidget {
  const _FormPills({required this.form});

  final String form;

  @override
  Widget build(BuildContext context) {
    final chars = form.toUpperCase().split('').where((c) => c == 'W' || c == 'D' || c == 'L').take(5).toList();
    if (chars.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final c in chars)
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c == 'W'
                  ? AppColors.green
                  : c == 'D'
                  ? const Color(0xFFF5A623)
                  : AppColors.red,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              c,
              style: uStyle(
                8.5,
                weight: FontWeight.w900,
                color: c == 'L' ? Colors.white : AppColors.ink,
              ),
            ),
          ),
      ],
    );
  }
}

class _EventsTab extends StatelessWidget {
  const _EventsTab({
    required this.events,
    required this.home,
    required this.away,
  });

  final List<MatchEventItem> events;
  final TeamInfo home;
  final TeamInfo away;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) {
      return Center(
        child: Text(
          'Hakuna matukio bado kwa mechi hii',
          style: uStyle(12, color: AppColors.muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      itemCount: events.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final e = events[index];
        final isHome = e.teamId == home.id;
        final isAway = e.teamId == away.id;
        final eventTeam = isHome ? home : (isAway ? away : null);
        final icon = switch (e.kind) {
          MatchEventKind.goal || MatchEventKind.penalty || MatchEventKind.ownGoal => '⚽',
          MatchEventKind.yellowCard => '🟨',
          MatchEventKind.redCard => '🟥',
          MatchEventKind.sub => '🔄',
          MatchEventKind.info => '⏱️',
        };
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: e.kind == MatchEventKind.goal || e.kind == MatchEventKind.penalty
                  ? AppColors.green.withValues(alpha: 0.45)
                  : e.kind == MatchEventKind.redCard
                  ? AppColors.red.withValues(alpha: 0.45)
                  : AppColors.line.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 38,
                child: Text(
                  e.minute.isNotEmpty ? e.minute : '•',
                  style: uStyle(11, weight: FontWeight.w800, color: AppColors.green)
                      .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              Text(icon, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 9),
              if (eventTeam != null && isHome) ...[
                TeamCrest(team: eventTeam, size: 20),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      e.teamId.isEmpty || isHome ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                  children: [
                    Text(
                      e.playerName.isNotEmpty ? e.playerName : e.text,
                      textAlign: e.teamId.isEmpty || isHome ? TextAlign.left : TextAlign.right,
                      style: uStyle(12, weight: FontWeight.w700),
                    ),
                    if (e.assistName.isNotEmpty)
                      Text(
                        e.kind == MatchEventKind.sub
                            ? 'Ametoka: ${e.assistName}'
                            : 'Pasi: ${e.assistName}',
                        textAlign: e.teamId.isEmpty || isHome ? TextAlign.left : TextAlign.right,
                        style: uStyle(10, color: AppColors.muted),
                      ),
                  ],
                ),
              ),
              if (eventTeam != null && isAway) ...[
                const SizedBox(width: 8),
                TeamCrest(team: eventTeam, size: 20),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StatsTab extends StatelessWidget {
  const _StatsTab({
    required this.stats,
    required this.home,
    required this.away,
  });

  final List<MatchStat> stats;
  final TeamInfo home;
  final TeamInfo away;

  double _num(String raw) => double.tryParse(raw.replaceAll('%', '').trim()) ?? 0;

  @override
  Widget build(BuildContext context) {
    if (stats.isEmpty) {
      return Center(
        child: Text(
          'Takwimu zitapatikana mechi ikianza',
          style: uStyle(12, color: AppColors.muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      itemCount: stats.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Row(
            children: [
              TeamCrest(team: home, size: 22),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  home.shortName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uStyle(11, weight: FontWeight.w800, color: AppColors.green),
                ),
              ),
              Expanded(
                child: Text(
                  away.shortName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: uStyle(11, weight: FontWeight.w800, color: AppColors.cardBorder),
                ),
              ),
              const SizedBox(width: 7),
              TeamCrest(team: away, size: 22),
            ],
          );
        }
        final s = stats[index - 1];
        final h = _num(s.homeValue);
        final a = _num(s.awayValue);
        final total = h + a;
        final homeRatio = total <= 0 ? 0.5 : (h / total).clamp(0.05, 0.95);
        return Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.homeValue,
                  style: uStyle(
                    13,
                    weight: FontWeight.w800,
                    color: h >= a ? AppColors.green : AppColors.text,
                  ),
                ),
                Text(
                  s.label,
                  style: uStyle(11, weight: FontWeight.w600, color: AppColors.muted),
                ),
                Text(
                  s.awayValue,
                  style: uStyle(
                    13,
                    weight: FontWeight.w800,
                    color: a >= h ? AppColors.cardBorder : AppColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 6,
                child: Row(
                  children: [
                    Expanded(
                      flex: (homeRatio * 100).round(),
                      child: const ColoredBox(color: AppColors.green),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      flex: ((1 - homeRatio) * 100).round(),
                      child: const ColoredBox(color: AppColors.cardBorder),
                    ),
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

class _LineupsTab extends StatelessWidget {
  const _LineupsTab({
    required this.home,
    required this.away,
    required this.homeStarters,
    required this.homeSubs,
    required this.awayStarters,
    required this.awaySubs,
  });

  final TeamInfo home;
  final TeamInfo away;
  final List<LineupPlayer> homeStarters;
  final List<LineupPlayer> homeSubs;
  final List<LineupPlayer> awayStarters;
  final List<LineupPlayer> awaySubs;

  @override
  Widget build(BuildContext context) {
    if (homeStarters.isEmpty && awayStarters.isEmpty) {
      return Center(
        child: Text(
          'Vikosi vitatangazwa karibu na mwanzo wa mechi',
          style: uStyle(12, color: AppColors.muted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LineupBlock(team: home, title: '${home.shortName} • Kikosi cha Kwanza', players: homeStarters),
          if (awayStarters.isNotEmpty) ...[
            const SizedBox(height: 16),
            _LineupBlock(team: away, title: '${away.shortName} • Kikosi cha Kwanza', players: awayStarters),
          ],
          if (homeSubs.isNotEmpty) ...[
            const SizedBox(height: 16),
            _LineupBlock(team: home, title: '${home.shortName} • Wachezaji wa Akiba', players: homeSubs),
          ],
          if (awaySubs.isNotEmpty) ...[
            const SizedBox(height: 16),
            _LineupBlock(team: away, title: '${away.shortName} • Wachezaji wa Akiba', players: awaySubs),
          ],
        ],
      ),
    );
  }
}

class _LineupBlock extends StatelessWidget {
  const _LineupBlock({required this.team, required this.title, required this.players});

  final TeamInfo team;
  final String title;
  final List<LineupPlayer> players;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            TeamCrest(team: team, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: uStyle(12, weight: FontWeight.w800, color: AppColors.green),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.line.withValues(alpha: 0.7)),
          ),
          child: Column(
            children: [
              for (var i = 0; i < players.length; i++) ...[
                if (i > 0) Divider(height: 1, color: AppColors.line.withValues(alpha: 0.45)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surface2,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          players[i].jersey.isNotEmpty ? players[i].jersey : '-',
                          style: uStyle(11, weight: FontWeight.w800, color: AppColors.green),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          players[i].name,
                          style: uStyle(12, weight: FontWeight.w700),
                        ),
                      ),
                      if (players[i].position.isNotEmpty)
                        Text(
                          players[i].position,
                          style: uStyle(10, weight: FontWeight.w700, color: AppColors.muted),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LiveEventCard extends StatelessWidget {
  const _LiveEventCard({required this.item, required this.onTap});

  final LiveFeedEvent item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = item.match;
    final e = item.event;
    final isHome = e.teamId == m.home.id;
    final isGoal =
        e.kind == MatchEventKind.goal ||
        e.kind == MatchEventKind.penalty ||
        e.kind == MatchEventKind.ownGoal;
    final eventTeam = e.teamId == m.home.id
        ? m.home
        : e.teamId == m.away.id
        ? m.away
        : null;
    final badgeIcon = switch (e.kind) {
      MatchEventKind.goal || MatchEventKind.penalty || MatchEventKind.ownGoal => '⚽',
      MatchEventKind.yellowCard => '🟨',
      MatchEventKind.redCard => '🟥',
      MatchEventKind.sub => '🔄',
      MatchEventKind.info => '⏱️',
    };
    final kindLabel = switch (e.kind) {
      MatchEventKind.goal => 'GOLI',
      MatchEventKind.penalty => 'PENALTI',
      MatchEventKind.ownGoal => 'GOLI LA KUJIFUNGA',
      MatchEventKind.yellowCard => 'KADI YA NJANO',
      MatchEventKind.redCard => 'KADI NYEKUNDU',
      MatchEventKind.sub => 'MABADILIKO',
      MatchEventKind.info => 'TUKIO',
    };

    return Pressable(
      onTap: onTap,
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isGoal
                ? AppColors.green.withValues(alpha: 0.55)
                : e.kind == MatchEventKind.redCard
                ? AppColors.red.withValues(alpha: 0.55)
                : AppColors.line.withValues(alpha: 0.8),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: isGoal
                        ? AppColors.green.withValues(alpha: 0.16)
                        : e.kind == MatchEventKind.redCard
                        ? AppColors.red.withValues(alpha: 0.16)
                        : AppColors.surface2,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(badgeIcon, style: const TextStyle(fontSize: 11)),
                      const SizedBox(width: 4),
                      Text(
                        '${e.minute.isNotEmpty ? '${e.minute} • ' : ''}$kindLabel',
                        style: uStyle(
                          9,
                          weight: FontWeight.w800,
                          color: isGoal
                              ? AppColors.green
                              : e.kind == MatchEventKind.redCard
                              ? AppColors.red
                              : AppColors.text,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    m.leagueName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uStyle(10, weight: FontWeight.w600, color: AppColors.muted),
                  ),
                ),
                if (m.isLive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.red,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      m.liveBadgeText,
                      style: uStyle(8.5, weight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (eventTeam != null) ...[
                  TeamCrest(team: eventTeam, size: 28),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.playerName.isNotEmpty ? e.playerName : e.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uStyle(13.5, weight: FontWeight.w800),
                      ),
                      if (e.assistName.isNotEmpty)
                        Text(
                          e.kind == MatchEventKind.sub
                              ? 'Ametoka: ${e.assistName}'
                              : 'Pasi: ${e.assistName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: uStyle(10.5, color: AppColors.muted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.backdrop.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  TeamCrest(team: m.home, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      m.home.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uStyle(
                        10.5,
                        weight: isHome ? FontWeight.w800 : FontWeight.w600,
                        color: isHome ? AppColors.text : AppColors.muted,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '${m.homeScore ?? 0} - ${m.awayScore ?? 0}',
                      style: uStyle(
                        12,
                        weight: FontWeight.w800,
                        color: m.isLive ? AppColors.green : AppColors.text,
                      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      m.away.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: uStyle(
                        10.5,
                        weight: !isHome ? FontWeight.w800 : FontWeight.w600,
                        color: !isHome ? AppColors.text : AppColors.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  TeamCrest(team: m.away, size: 18),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StandingsSheet extends StatelessWidget {
  const _StandingsSheet({required this.group, required this.service});

  final LeagueGroup group;
  final RatibaService service;

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.84;
    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: const BoxDecoration(
        color: AppColors.sheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.line,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
            child: Row(
              children: [
                if (group.logoUrl.isNotEmpty) ...[
                  Container(
                    width: 24,
                    height: 24,
                    padding: const EdgeInsets.all(2.5),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: CachedNetworkImage(
                      imageUrl: group.logoUrl,
                      fit: BoxFit.contain,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(width: 9),
                ],
                Expanded(
                  child: Text(
                    'Msimamo • ${group.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uStyle(15, weight: FontWeight.w800),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: const Icon(LucideIcons.x, size: 20, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<StandingGroup>>(
              future: service.fetchLeagueStandingGroups(group.slug),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.green, strokeWidth: 2.2),
                  );
                }
                return _StandingsTable(groups: snap.data ?? const []);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StandingsTable extends StatelessWidget {
  const _StandingsTable({required this.groups, this.highlightIds = const {}});

  final List<StandingGroup> groups;
  final Set<String> highlightIds;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return Center(
        child: Text(
          'Msimamo wa ligi hii haupatikani kwa sasa',
          style: uStyle(12, color: AppColors.muted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: _StandingsGroupsColumn(groups: groups, highlightIds: highlightIds),
    );
  }
}

class _StandingsGroupsColumn extends StatelessWidget {
  const _StandingsGroupsColumn({
    required this.groups,
    this.highlightIds = const {},
  });

  final List<StandingGroup> groups;
  final Set<String> highlightIds;

  static Color? _parseHex(String raw) {
    final hex = raw.replaceFirst('#', '').trim();
    if (hex.length == 6) {
      final v = int.tryParse('FF$hex', radix: 16);
      if (v != null) return Color(v);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // Collect unique qualification / relegation zone legends across groups.
    final legend = <String, Color>{};
    for (final g in groups) {
      for (final r in g.rows) {
        if (r.noteDescription.isNotEmpty) {
          final c = _parseHex(r.noteColorHex);
          if (c != null) legend.putIfAbsent(r.noteDescription, () => c);
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const SizedBox(height: 16),
          if (groups.length > 1 && groups[gi].name.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Text(
                groups[gi].name,
                style: uStyle(12, weight: FontWeight.w800, color: AppColors.green),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Text('#', style: uStyle(10, weight: FontWeight.w800, color: AppColors.muted)),
                ),
                Expanded(
                  child: Text('TIMU', style: uStyle(10, weight: FontWeight.w800, color: AppColors.muted)),
                ),
                for (final col in const ['P', 'W', 'D', 'L', 'GD', 'PTS'])
                  SizedBox(
                    width: col == 'PTS' ? 32 : 24,
                    child: Text(
                      col,
                      textAlign: TextAlign.center,
                      style: uStyle(
                        10,
                        weight: FontWeight.w800,
                        color: col == 'PTS' ? AppColors.green : AppColors.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final r in groups[gi].rows) ...[
            Builder(
              builder: (_) {
                final hl = highlightIds.contains(r.teamId);
                final zoneColor = _parseHex(r.noteColorHex) ??
                    (r.rank <= 4 && groups.length == 1
                        ? AppColors.green
                        : (r.rank <= 2 && groups.length > 1 ? AppColors.green : null));
                return Container(
                  margin: const EdgeInsets.only(bottom: 5),
                  padding: const EdgeInsets.fromLTRB(6, 8, 10, 8),
                  decoration: BoxDecoration(
                    color: hl ? AppColors.green.withValues(alpha: 0.14) : AppColors.surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: hl
                          ? AppColors.green.withValues(alpha: 0.65)
                          : AppColors.line.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 3,
                        height: 18,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: zoneColor ?? Colors.transparent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      SizedBox(
                        width: 21,
                        child: Text(
                          '${r.rank}',
                          style: uStyle(
                            11,
                            weight: FontWeight.w800,
                            color: zoneColor ?? AppColors.muted,
                          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      ),
                      TeamCrest(team: r.asTeamInfo, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          r.teamName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: uStyle(11.5, weight: hl ? FontWeight.w800 : FontWeight.w700),
                        ),
                      ),
                      for (final val in [
                        '${r.played}',
                        '${r.won}',
                        '${r.drawn}',
                        '${r.lost}',
                        r.goalDiff,
                      ])
                        SizedBox(
                          width: 24,
                          child: Text(
                            val,
                            textAlign: TextAlign.center,
                            style: uStyle(10.5, color: AppColors.muted)
                                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ),
                      SizedBox(
                        width: 32,
                        child: Text(
                          '${r.points}',
                          textAlign: TextAlign.center,
                          style: uStyle(12, weight: FontWeight.w800, color: AppColors.green)
                              .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
        if (legend.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              for (final entry in legend.entries)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: entry.value, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      entry.key,
                      style: uStyle(9.5, weight: FontWeight.w600, color: AppColors.muted),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

String _two(int value) => value.toString().padLeft(2, '0');

/// Matches live/upcoming football fixtures against the app's live TV channels
/// so users can jump straight to a broadcast channel (with subscription check).
class RatibaChannelMatcher {
  RatibaChannelMatcher._();

  static List<Channel> forMatch(FootballMatch match, List<Channel> allChannels) {
    if (allChannels.isEmpty) return const [];
    final leagueHay = '${match.countryCode} ${match.leagueSlug} ${match.leagueName}'.toLowerCase();
    final isTanzania = leagueHay.contains('tanzania') || leagueHay.contains('nbc');
    final isCaf = leagueHay.contains('caf') || leagueHay.contains('africa') || leagueHay.contains('afcon');
    final isEurope = leagueHay.contains('england') ||
        leagueHay.contains('spain') ||
        leagueHay.contains('italy') ||
        leagueHay.contains('germany') ||
        leagueHay.contains('france') ||
        leagueHay.contains('uefa') ||
        leagueHay.contains('champions') ||
        leagueHay.contains('premier') ||
        leagueHay.contains('laliga') ||
        leagueHay.contains('serie') ||
        leagueHay.contains('bundesliga');

    int score(Channel c) {
      final cat = c.category.toLowerCase();
      final name = c.name.toLowerCase();
      var s = 0;
      final isSportsCat = cat.contains('mpira') ||
          cat.contains('michezo') ||
          cat.contains('sport') ||
          cat.contains('soka') ||
          cat.contains('football');
      final isSportsName = name.contains('sport') ||
          name.contains('azam') ||
          name.contains('soka') ||
          name.contains('bein') ||
          name.contains('goal') ||
          name.contains('tnt') ||
          name.contains('sky') ||
          name.contains('canal') ||
          name.contains('espn') ||
          name.contains('football') ||
          name.contains('premier') ||
          name.contains('laliga') ||
          name.contains('arena') ||
          name.contains('zbc');
      if (isSportsCat) s += 40;
      if (isSportsName) s += 30;
      if (isTanzania && (name.contains('azam') || name.contains('zbc') || name.contains('tbc') || name.contains('nbc'))) {
        s += 60;
      }
      if (isCaf && (name.contains('azam') || name.contains('supersport') || name.contains('bein') || name.contains('caf'))) {
        s += 55;
      }
      if (isEurope &&
          (name.contains('supersport') ||
              name.contains('bein') ||
              name.contains('tnt') ||
              name.contains('sky') ||
              name.contains('canal') ||
              name.contains('sport'))) {
        s += 55;
      }
      if (name.contains(match.home.shortName.toLowerCase()) ||
          name.contains(match.away.shortName.toLowerCase())) {
        s += 80;
      }
      return s;
    }

    final scored = [
      for (final c in allChannels) (channel: c, score: score(c)),
    ];
    final sportsOnly = scored.where((e) => e.score > 0).toList();
    final chosen = sportsOnly.isNotEmpty ? sportsOnly : scored;
    chosen.sort((a, b) => b.score.compareTo(a.score));
    return [for (final e in chosen) e.channel];
  }
}

class _MatchWatchChannelsBar extends StatelessWidget {
  const _MatchWatchChannelsBar({
    required this.match,
    required this.onSelectChannel,
  });

  final FootballMatch match;
  final ValueChanged<Channel> onSelectChannel;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final channels = RatibaChannelMatcher.forMatch(match, state.catalog.channels);
    if (channels.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: match.isLive
                ? AppColors.green.withValues(alpha: 0.6)
                : AppColors.line,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.tv,
                  size: 13,
                  color: match.isLive ? AppColors.green : AppColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    match.isLive
                        ? 'Tazama Mubashara Kwenye Chaneli Zetu'
                        : 'Chaneli za Kutazama Mechi Hii',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uStyle(10.5, weight: FontWeight.w800),
                  ),
                ),
                if (state.paymentsEnabled && !state.isSubscribed)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFC53D).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'LIPIA',
                      style: uStyle(
                        8,
                        weight: FontWeight.w900,
                        color: const Color(0xFFFFC53D),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < channels.length && i < 8; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _ChannelWatchChip(
                      channel: channels[i],
                      canWatch: state.canWatch(channels[i]),
                      onTap: () => onSelectChannel(channels[i]),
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

class _ChannelWatchChip extends StatelessWidget {
  const _ChannelWatchChip({
    required this.channel,
    required this.canWatch,
    required this.onTap,
  });

  final Channel channel;
  final bool canWatch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.95,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: canWatch
              ? AppColors.green.withValues(alpha: 0.14)
              : AppColors.surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: canWatch
                ? AppColors.green.withValues(alpha: 0.7)
                : const Color(0xFFFFC53D).withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              canWatch ? LucideIcons.play : LucideIcons.lock,
              size: 12,
              color: canWatch ? AppColors.green : const Color(0xFFFFC53D),
            ),
            const SizedBox(width: 6),
            Text(
              channel.name,
              style: uStyle(
                10.5,
                weight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WatchMatchChannelsSheet extends StatelessWidget {
  const _WatchMatchChannelsSheet({
    required this.match,
    required this.channels,
    required this.onSelectChannel,
  });

  final FootballMatch match;
  final List<Channel> channels;
  final ValueChanged<Channel> onSelectChannel;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.68),
      decoration: const BoxDecoration(
        color: AppColors.sheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.line,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Row(
              children: [
                const _PulsingDot(color: AppColors.red, size: 7),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${match.home.shortName} vs ${match.away.shortName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uStyle(14.5, weight: FontWeight.w800),
                      ),
                      Text(
                        state.isSubscribed
                            ? 'Chagua chaneli kutazama mubashara sasa'
                            : 'Chaneli za malipo zinahitaji kifurushi kutazama live',
                        style: uStyle(10.5, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: const Icon(LucideIcons.x, size: 20, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.line),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(18, 12, 18, 20 + safeBottom),
              itemCount: channels.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final c = channels[index];
                final allowed = state.canWatch(c);
                return Pressable(
                  onTap: () => onSelectChannel(c),
                  scale: 0.98,
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: allowed
                            ? AppColors.green.withValues(alpha: 0.55)
                            : AppColors.line,
                      ),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: SizedBox(
                            width: 46,
                            height: 36,
                            child: c.image.isNotEmpty
                                ? NetImage(c.image)
                                : Container(
                                    color: AppColors.surface2,
                                    child: const Icon(LucideIcons.tv, size: 18, color: AppColors.muted),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: uStyle(13, weight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                c.category,
                                style: uStyle(10, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: allowed ? AppColors.green : const Color(0xFFFFC53D),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                allowed ? LucideIcons.play : LucideIcons.lock,
                                size: 12,
                                color: AppColors.ink,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                allowed ? 'Tazama' : 'Lipia',
                                style: uStyle(10.5, weight: FontWeight.w800, color: AppColors.ink),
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
          ),
        ],
      ),
    );
  }
}
