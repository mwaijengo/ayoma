import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../services/radio_player.dart';
import '../services/radio_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key, this.service});

  final RadioService? service;

  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  late final RadioService _service = widget.service ?? RadioService.instance;
  final _searchController = TextEditingController();

  List<RadioStation> _allStations = RadioService.builtInStations;
  List<RadioStation>? _genreStations;
  RadioFilter _filter = radioFilters.first;
  String _query = '';
  bool _loadingAll = false;
  bool _loadingFilter = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap({bool force = false}) async {
    final cached = await _service.loadCached();
    if (mounted && cached.isNotEmpty) {
      setState(() => _allStations = cached);
    }
    if (!mounted) return;
    setState(() => _loadingAll = true);
    try {
      final fresh = await _service.fetchAll(
        force: force,
        onPartial: (partial) {
          if (mounted && partial.length >= _allStations.length) {
            setState(() => _allStations = partial);
          }
        },
      );
      if (mounted && fresh.isNotEmpty) {
        setState(() => _allStations = fresh);
      }
    } finally {
      if (mounted) setState(() => _loadingAll = false);
    }
  }

  Future<void> _selectFilter(RadioFilter filter) async {
    if (_filter.id == filter.id) return;
    HapticFeedback.selectionClick();
    setState(() {
      _filter = filter;
      _genreStations = null;
      _loadingFilter = filter.path != null;
    });
    if (filter.path != null) {
      try {
        final list = await _service.fetchPath(filter.path!);
        if (!mounted || _filter.id != filter.id) return;
        setState(() {
          _genreStations = list;
          _loadingFilter = false;
        });
      } catch (_) {
        if (!mounted || _filter.id != filter.id) return;
        setState(() {
          _genreStations = const [];
          _loadingFilter = false;
        });
      }
    }
  }

  List<RadioStation> _visibleStations(RadioController radio) {
    List<RadioStation> source;
    if (_filter.id == 'favorites') {
      source = _allStations.where((s) => radio.isFavorite(s.id)).toList();
    } else if (_filter.path != null) {
      source = _genreStations ?? const [];
    } else if (_filter.cityMatch != null) {
      final needle = _filter.cityMatch!;
      source = _allStations
          .where((s) => '${s.city} ${s.meta}'.toLowerCase().contains(needle))
          .toList();
    } else {
      source = _allStations;
    }

    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source
        .where((s) => '${s.name} ${s.meta} ${s.city} ${s.frequency}'.toLowerCase().contains(q))
        .toList();
  }

  List<RadioStation> _recentStations(RadioController radio) {
    if (radio.recentIds.isEmpty) return const [];
    final byId = {for (final s in _allStations) s.id: s};
    return [for (final id in radio.recentIds) if (byId[id] != null) byId[id]!];
  }

  @override
  Widget build(BuildContext context) {
    final radio = AppScope.of(context).radio;
    return AnimatedBuilder(
      animation: radio,
      builder: (context, _) {
        final stations = _visibleStations(radio);
        final recents = _recentStations(radio);

        return SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: AppColors.ink,
            backgroundColor: AppColors.green,
            onRefresh: () async {
              HapticFeedback.mediumImpact();
              await _bootstrap(force: true);
              if (_filter.path != null) {
                final freshGenre = await _service.fetchPath(_filter.path!, force: true);
                if (mounted) setState(() => _genreStations = freshGenre);
              }
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeader(radio),
                        const SizedBox(height: 14),
                        _buildSearchField(),
                        const SizedBox(height: 12),
                        _buildFilterChips(radio),
                      ],
                    ),
                  ),
                ),
                if (recents.isNotEmpty && _query.isEmpty && _filter.id == 'all')
                  SliverToBoxAdapter(
                    child: _RecentStrip(
                      stations: recents,
                      radio: radio,
                      onTap: (s) => radio.play(s, queue: _allStations),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _filter.id == 'all'
                                ? 'Vituo vya Redio (${stations.length})'
                                : '${_filter.label} (${stations.length})',
                            style: uStyle(15, weight: FontWeight.w800, letterSpacing: -0.3),
                          ),
                        ),
                        if (_loadingAll || _loadingFilter)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Inapakia...',
                                style: uStyle(10, weight: FontWeight.w700, color: AppColors.green),
                              ),
                              const SizedBox(width: 6),
                              const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: AppColors.green,
                                ),
                              ),
                            ],
                          )
                        else
                          const OnAirLabel(),
                      ],
                    ),
                  ),
                ),
                if (_loadingFilter)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(color: AppColors.green, strokeWidth: 2.2),
                      ),
                    ),
                  )
                else if (stations.isEmpty)
                  SliverToBoxAdapter(
                    child: _EmptyRadio(
                      isFavorites: _filter.id == 'favorites',
                      query: _query.trim(),
                      onReset: () {
                        _searchController.clear();
                        setState(() {
                          _query = '';
                          _filter = radioFilters.first;
                          _genreStations = null;
                        });
                      },
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      radio.hasStation ? 24 : 28,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.72,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final station = stations[index];
                          final active = radio.isActive(station);
                          return _RadioTile(
                            station: station,
                            active: active,
                            playing: active && radio.playing,
                            buffering: active && radio.buffering,
                            favorite: radio.isFavorite(station.id),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              radio.play(station, queue: stations);
                            },
                            onFavorite: () {
                              HapticFeedback.lightImpact();
                              radio.toggleFavorite(station.id);
                            },
                          );
                        },
                        childCount: stations.length,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(RadioController radio) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'Redio',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uStyle(24, weight: FontWeight.w800, letterSpacing: -0.8),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.green,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'BURE',
                      style: uStyle(
                        8.5,
                        weight: FontWeight.w900,
                        color: AppColors.ink,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.green.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.green.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        'TANZANIA FM',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uStyle(
                          8.5,
                          weight: FontWeight.w800,
                          color: AppColors.green,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Vituo vyote ${_allStations.length}+ vya Tanzania • Bure bila malipo',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: uStyle(11, color: AppColors.muted),
              ),
            ],
          ),
        ),
        if (radio.hasStation)
          Pressable(
            onTap: () => showRadioPlayerSheet(context, radio),
            scale: 0.94,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.green,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _EqualizerBars(active: radio.playing, color: AppColors.ink, height: 12),
                  const SizedBox(width: 6),
                  Text(
                    'Sasa',
                    style: uStyle(10.5, weight: FontWeight.w800, color: AppColors.ink),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSearchField() {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.search, size: 18, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              style: uStyle(12, color: Colors.white),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Tafuta Clouds, Wasafi, TBC, 88.5 FM...',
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
              child: const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(LucideIcons.x, size: 17, color: AppColors.muted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterChips(RadioController radio) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (var i = 0; i < radioFilters.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Builder(
              builder: (_) {
                final f = radioFilters[i];
                final selected = f.id == _filter.id;
                final label = f.id == 'favorites' && radio.favorites.isNotEmpty
                    ? '${f.label} (${radio.favorites.length})'
                    : f.label;
                return Pressable(
                  onTap: () => _selectFilter(f),
                  scale: 0.95,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.green : AppColors.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected ? AppColors.green : AppColors.line,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (f.id == 'favorites') ...[
                          Icon(
                            LucideIcons.heart,
                            size: 12,
                            color: selected ? AppColors.ink : AppColors.red,
                          ),
                          const SizedBox(width: 5),
                        ],
                        Text(
                          label,
                          style: uStyle(
                            11,
                            weight: FontWeight.w700,
                            color: selected ? AppColors.ink : AppColors.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _RecentStrip extends StatelessWidget {
  const _RecentStrip({
    required this.stations,
    required this.radio,
    required this.onTap,
  });

  final List<RadioStation> stations;
  final RadioController radio;
  final ValueChanged<RadioStation> onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          child: Text(
            'Ulizosikiliza hivi karibuni',
            style: uStyle(12, weight: FontWeight.w800, color: AppColors.muted),
          ),
        ),
        SizedBox(
          height: 56,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: stations.take(8).length,
            separatorBuilder: (_, _) => const SizedBox(width: 9),
            itemBuilder: (context, index) {
              final s = stations[index];
              final active = radio.isActive(s);
              return Pressable(
                onTap: () => onTap(s),
                scale: 0.96,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(7, 6, 12, 6),
                  decoration: BoxDecoration(
                    color: active ? AppColors.surface2 : AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active ? AppColors.green : AppColors.line,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _StationLogo(station: s, size: 40, radius: 10),
                      const SizedBox(width: 9),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 115),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: uStyle(
                                11,
                                weight: FontWeight.w800,
                                color: active ? AppColors.green : AppColors.text,
                              ),
                            ),
                            Text(
                              s.shortFrequency,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: uStyle(9, color: AppColors.muted),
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
    );
  }
}

/// Sleek 3-per-row Tanzania radio station tile.
class _RadioTile extends StatelessWidget {
  const _RadioTile({
    required this.station,
    required this.active,
    required this.playing,
    required this.buffering,
    required this.favorite,
    required this.onTap,
    required this.onFavorite,
  });

  final RadioStation station;
  final bool active;
  final bool playing;
  final bool buffering;
  final bool favorite;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.95,
      semanticLabel: 'Sikiliza ${station.name}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: active ? AppColors.green : AppColors.line.withValues(alpha: 0.9),
                  width: active ? 2 : 1.1,
                ),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: AppColors.green.withValues(alpha: 0.22),
                          blurRadius: 12,
                          spreadRadius: 0,
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14.5),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Crisp light card mat so dark & transparent station logos always shine.
                    Container(
                      color: const Color(0xFFF3F6FA),
                      padding: const EdgeInsets.all(10),
                      child: _StationLogoImage(station: station),
                    ),
                    // Subtle bottom gradient scrim for legible frequency pill.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 36,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.0),
                                Colors.black.withValues(alpha: 0.65),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Frequency pill
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: active ? AppColors.green : Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          station.shortFrequency,
                          style: uStyle(
                            7.5,
                            weight: FontWeight.w800,
                            color: active ? AppColors.ink : Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                    // Favorite toggle top-right
                    Positioned(
                      top: 5,
                      right: 5,
                      child: GestureDetector(
                        onTap: onFavorite,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.58),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            size: 13,
                            color: favorite ? AppColors.red : Colors.white,
                          ),
                        ),
                      ),
                    ),
                    // Active playing equalizer or buffering spinner
                    if (active)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.ink.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.green, width: 1),
                          ),
                          child: buffering
                              ? const SizedBox(
                                  width: 11,
                                  height: 11,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: AppColors.green,
                                  ),
                                )
                              : _EqualizerBars(
                                  active: playing,
                                  color: AppColors.green,
                                  height: 10,
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            station.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: uStyle(
              11,
              weight: FontWeight.w800,
              color: active ? AppColors.green : AppColors.text,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            station.city.isNotEmpty ? station.city : 'Tanzania',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: uStyle(9, weight: FontWeight.w600, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _StationLogo extends StatelessWidget {
  const _StationLogo({required this.station, this.size = 44, this.radius = 12});

  final RadioStation station;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6FA),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: _StationLogoImage(station: station),
    );
  }
}

class _StationLogoImage extends StatelessWidget {
  const _StationLogoImage({required this.station});

  final RadioStation station;

  Widget _fallback() {
    final letters = station.name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(LucideIcons.radio, size: 18, color: AppColors.green),
          const SizedBox(height: 2),
          Text(
            letters.isEmpty ? 'FM' : letters,
            style: uStyle(11, weight: FontWeight.w800, color: Colors.white),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (station.logoUrl.isEmpty) return _fallback();
    return CachedNetworkImage(
      imageUrl: station.logoUrl,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      placeholder: (_, _) => Center(
        child: Icon(LucideIcons.radio, size: 20, color: AppColors.surface2.withValues(alpha: 0.4)),
      ),
      errorWidget: (_, _, _) => _fallback(),
    );
  }
}

class _EmptyRadio extends StatelessWidget {
  const _EmptyRadio({
    required this.isFavorites,
    required this.query,
    required this.onReset,
  });

  final bool isFavorites;
  final String query;
  final VoidCallback onReset;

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
              isFavorites ? LucideIcons.heart : LucideIcons.radio,
              color: AppColors.muted,
              size: 24,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isFavorites
                ? 'Huna redio pendwa bado'
                : query.isNotEmpty
                ? 'Hakuna redio inayolingana na "$query"'
                : 'Hakuna redio katika kundi hili',
            textAlign: TextAlign.center,
            style: uStyle(14, weight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            isFavorites
                ? 'Bonyeza alama ya moyo kwenye redio unayopenda ili uihifadhi hapa.'
                : 'Jaribu kutafuta jina lingine au rudi kwenye vituo vyote.',
            textAlign: TextAlign.center,
            style: uStyle(11.5, color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: 'Onyesha redio zote',
            expand: false,
            onTap: onReset,
          ),
        ],
      ),
    );
  }
}

/// Docked persistent mini radio player bar shown above the bottom nav bar.
class RadioMiniBar extends StatelessWidget {
  const RadioMiniBar({super.key, required this.radio});

  final RadioController radio;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: radio,
      builder: (context, _) {
        final station = radio.current;
        if (station == null) return const SizedBox.shrink();
        final subtitle = radio.error ??
            radio.nowPlaying ??
            (radio.buffering
                ? 'Inaunganisha mubashara...'
                : (station.meta.isNotEmpty ? station.meta : 'Mubashara • Tanzania'));

        return GestureDetector(
          onTap: () => showRadioPlayerSheet(context, radio),
          child: Container(
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF192B44), Color(0xFF122135)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: radio.error != null ? AppColors.red : AppColors.green.withValues(alpha: 0.7),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                _StationLogo(station: station, size: 42, radius: 10),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _EqualizerBars(
                            active: radio.playing && !radio.buffering && radio.error == null,
                            color: AppColors.green,
                            height: 10,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              station.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: uStyle(12.5, weight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uStyle(
                          10,
                          weight: FontWeight.w600,
                          color: radio.error != null ? AppColors.error : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Pressable(
                  onTap: () => radio.togglePlayPause(),
                  scale: 0.9,
                  semanticLabel: radio.playing ? 'Simamisha redio' : 'Cheza redio',
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: AppColors.green,
                      shape: BoxShape.circle,
                    ),
                    child: radio.buffering
                        ? const Padding(
                            padding: EdgeInsets.all(9),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.ink,
                            ),
                          )
                        : Icon(
                            radio.error != null
                                ? LucideIcons.rotateCw
                                : radio.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 21,
                            color: AppColors.ink,
                          ),
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    radio.stop();
                  },
                  behavior: HitTestBehavior.opaque,
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(LucideIcons.x, size: 17, color: AppColors.muted),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Opens the full interactive Tanzania Radio player sheet with sleep timer,
/// volume slider, live ICY track info, favorites, and prev/next switching.
void showRadioPlayerSheet(BuildContext context, RadioController radio) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _RadioPlayerSheet(radio: radio),
  );
}

class _RadioPlayerSheet extends StatefulWidget {
  const _RadioPlayerSheet({required this.radio});

  final RadioController radio;

  @override
  State<_RadioPlayerSheet> createState() => _RadioPlayerSheetState();
}

class _RadioPlayerSheetState extends State<_RadioPlayerSheet> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.radio.sleepEndsAt != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _pickSleepTimer() {
    const options = <(String, Duration?)>[
      ('Zima kipima muda', null),
      ('Dakika 15', Duration(minutes: 15)),
      ('Dakika 30', Duration(minutes: 30)),
      ('Dakika 45', Duration(minutes: 45)),
      ('Saa 1', Duration(hours: 1)),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Zima redio kiotomatiki',
                style: uStyle(15, weight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              for (final (label, dur) in options)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    dur == null ? LucideIcons.timerOff : LucideIcons.timer,
                    size: 18,
                    color: AppColors.green,
                  ),
                  title: Text(label, style: uStyle(13, weight: FontWeight.w700)),
                  onTap: () {
                    widget.radio.setSleepTimer(dur);
                    Navigator.of(ctx).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.radio,
      builder: (context, _) {
        final station = widget.radio.current;
        if (station == null) return const SizedBox.shrink();
        final fav = widget.radio.isFavorite(station.id);
        final sleep = widget.radio.sleepRemaining;

        return Container(
          decoration: const BoxDecoration(
            color: AppColors.sheet,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.line,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.red.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.red.withValues(alpha: 0.6)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const LiveDot(size: 6, ring: false),
                            const SizedBox(width: 6),
                            Text(
                              'REDIO MUBASHARA • BURE',
                              style: uStyle(9, weight: FontWeight.w800, color: AppColors.red),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (sleep != null && sleep > Duration.zero)
                        Container(
                          margin: const EdgeInsets.only(right: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.green.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '⏱ ${sleep.inMinutes}:${(sleep.inSeconds % 60).toString().padLeft(2, '0')}',
                            style: uStyle(10, weight: FontWeight.w800, color: AppColors.green),
                          ),
                        ),
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: const Icon(LucideIcons.chevronDown, size: 22, color: AppColors.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: widget.radio.playing
                            ? AppColors.green.withValues(alpha: 0.8)
                            : AppColors.line,
                        width: 2,
                      ),
                      boxShadow: widget.radio.playing
                          ? [
                              BoxShadow(
                                color: AppColors.green.withValues(alpha: 0.2),
                                blurRadius: 28,
                              ),
                            ]
                          : null,
                    ),
                    child: _StationLogo(station: station, size: 146, radius: 20),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    station.name,
                    textAlign: TextAlign.center,
                    style: uStyle(20, weight: FontWeight.w800, letterSpacing: -0.4),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    station.meta.isNotEmpty ? station.meta : 'Tanzania FM Live',
                    textAlign: TextAlign.center,
                    style: uStyle(12, weight: FontWeight.w600, color: AppColors.muted),
                  ),
                  if (widget.radio.nowPlaying != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.music, size: 13, color: AppColors.green),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              widget.radio.nowPlaying!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: uStyle(11, weight: FontWeight.w700, color: AppColors.text),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (widget.radio.error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      widget.radio.error!,
                      textAlign: TextAlign.center,
                      style: uStyle(11, weight: FontWeight.w700, color: AppColors.error),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircleIconButton(
                        icon: LucideIcons.skipBack,
                        label: 'Redio iliyopita',
                        onTap: () => widget.radio.previous(),
                      ),
                      const SizedBox(width: 22),
                      Pressable(
                        onTap: () => widget.radio.togglePlayPause(),
                        scale: 0.92,
                        semanticLabel: widget.radio.playing ? 'Simamisha' : 'Cheza',
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: AppColors.green,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.green.withValues(alpha: 0.35),
                                blurRadius: 18,
                              ),
                            ],
                          ),
                          child: widget.radio.buffering
                              ? const Padding(
                                  padding: EdgeInsets.all(20),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.6,
                                    color: AppColors.ink,
                                  ),
                                )
                              : Icon(
                                  widget.radio.error != null
                                      ? LucideIcons.rotateCw
                                      : widget.radio.playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 36,
                                  color: AppColors.ink,
                                ),
                        ),
                      ),
                      const SizedBox(width: 22),
                      CircleIconButton(
                        icon: LucideIcons.skipForward,
                        label: 'Redio inayofuata',
                        onTap: () => widget.radio.next(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  // Volume slider
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => widget.radio.toggleMute(),
                        child: Icon(
                          widget.radio.muted || widget.radio.volume == 0
                              ? LucideIcons.volumeX
                              : LucideIcons.volume2,
                          size: 18,
                          color: AppColors.muted,
                        ),
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3.5,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                            activeTrackColor: AppColors.green,
                            inactiveTrackColor: AppColors.surface2,
                            thumbColor: AppColors.green,
                            overlayColor: AppColors.green.withValues(alpha: 0.2),
                          ),
                          child: Slider(
                            value: widget.radio.muted ? 0 : widget.radio.volume,
                            onChanged: (v) => widget.radio.setVolume(v),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _SheetAction(
                        icon: fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: fav ? AppColors.red : AppColors.text,
                        label: fav ? 'Imependwa' : 'Penda',
                        onTap: () => widget.radio.toggleFavorite(station.id),
                      ),
                      _SheetAction(
                        icon: LucideIcons.timer,
                        color: sleep != null ? AppColors.green : AppColors.text,
                        label: 'Muda',
                        onTap: _pickSleepTimer,
                      ),
                      _SheetAction(
                        icon: LucideIcons.rotateCw,
                        color: AppColors.text,
                        label: 'Unganisha',
                        onTap: () => widget.radio.retry(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.92,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 5),
            Text(label, style: uStyle(10, weight: FontWeight.w700, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}

class _EqualizerBars extends StatefulWidget {
  const _EqualizerBars({
    required this.active,
    required this.color,
    this.height = 12,
  });

  final bool active;
  final Color color;
  final double height;

  @override
  State<_EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<_EqualizerBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _EqualizerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final v = widget.active ? _ctrl.value : 0.25;
        final h1 = (0.35 + 0.65 * v) * widget.height;
        final h2 = (0.95 - 0.55 * v) * widget.height;
        final h3 = (0.45 + 0.5 * ((v + 0.5) % 1.0)) * widget.height;
        return SizedBox(
          height: widget.height,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final h in [h1, h2, h3])
                Container(
                  width: 2.5,
                  height: h,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
