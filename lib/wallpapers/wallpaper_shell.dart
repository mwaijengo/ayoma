import 'dart:async';
import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';
import 'package:material_ui/material_ui.dart';

import '../services/screen_guard.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_restarter.dart';
import '../widgets/common.dart';
import 'wallpaper_model.dart';
import 'wallpaper_service.dart';
import 'wallpaper_viewer.dart';

/// Complete, standalone unlimited HD Wallpapers app shown whenever the admin
/// switches the app UI to Wallpapers-only mode. Contains zero channel, TV,
/// radio, schedule, or payment UI.
class WallpaperShell extends StatefulWidget {
  const WallpaperShell({super.key});

  @override
  State<WallpaperShell> createState() => _WallpaperShellState();
}

class _WallpaperShellState extends State<WallpaperShell> {
  WallpaperStore? _store;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    ScreenGuard.setSecure(false);
    WallpaperStore.load().then((store) {
      if (!mounted) {
        store.dispose();
        return;
      }
      setState(() => _store = store);
      store.loadMore();
    });
  }

  @override
  void dispose() {
    _store?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF080C12),
        body: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: AppColors.green,
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        return PopScope(
          canPop: _tab == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setState(() => _tab = 0);
          },
          child: Scaffold(
            backgroundColor: const Color(0xFF080C12),
            body: IndexedStack(
              index: _tab,
              children: [
                _ExploreWallpapersTab(store: store),
                _CollectionsTab(store: store),
                _FavoritesTab(
                  store: store,
                  onExplore: () => setState(() => _tab = 0),
                ),
                _WallpaperSettingsTab(store: store),
              ],
            ),
            bottomNavigationBar: _WallpaperBottomNav(
              index: _tab,
              favoritesCount: store.favorites.length,
              onSelect: (i) {
                if (i == _tab) return;
                HapticFeedback.selectionClick();
                setState(() => _tab = i);
              },
            ),
          ),
        );
      },
    );
  }
}

class _ExploreWallpapersTab extends StatefulWidget {
  const _ExploreWallpapersTab({required this.store});

  final WallpaperStore store;

  @override
  State<_ExploreWallpapersTab> createState() => _ExploreWallpapersTabState();
}

class _ExploreWallpapersTabState extends State<_ExploreWallpapersTab> {
  final _scroll = ScrollController();
  final _searchCtrl = TextEditingController();
  late final PageController _heroCtrl = PageController(viewportFraction: 0.84);

  String _category = wallpaperAllCategory;
  String _query = '';
  bool _searching = false;
  int _heroIndex = 0;
  Timer? _heroTimer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _heroTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_heroCtrl.hasClients || _searching) return;
      final featured = widget.store.featured;
      if (featured.isEmpty) return;
      final next = (_heroIndex + 1) % featured.length;
      _heroCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _scroll.dispose();
    _searchCtrl.dispose();
    _heroCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 420) {
      widget.store.loadMore(category: _category);
    }
  }

  List<WallpaperItem> _visibleItems() {
    if (_query.trim().isNotEmpty) return widget.store.search(_query);
    return widget.store.itemsForCategory(_category);
  }

  void _openSurprise(List<WallpaperItem> list) {
    if (list.isEmpty) return;
    HapticFeedback.mediumImpact();
    final idx = Random().nextInt(list.length);
    _openViewer(list, idx);
  }

  void _openViewer(List<WallpaperItem> list, int index) {
    openWallpaperViewer(
      context,
      store: widget.store,
      wallpapers: list,
      initialIndex: index,
      onLoadMore: () async {
        await widget.store.loadMore(category: _category);
        return _visibleItems();
      },
    );
  }

  Future<void> _refresh() async {
    HapticFeedback.mediumImpact();
    await Future.wait([
      widget.store.refresh(),
      AppScope.read(context).sync(force: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final items = _visibleItems();
    final featured = store.featured;
    final columns = store.gridColumns;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: AppColors.ink,
        backgroundColor: AppColors.green,
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFA8EF3A), Color(0xFF38BDF8)],
                        ),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_mosaic_rounded,
                        size: 20,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ayoma Wallpapers',
                            style: uStyle(
                              19,
                              weight: FontWeight.w800,
                              letterSpacing: -0.6,
                            ),
                          ),
                          Text(
                            'Unlimited 4K & AMOLED Wallpapers',
                            style: uStyle(10, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    _HeaderIconChip(
                      icon: LucideIcons.shuffle,
                      label: 'Surprise wallpaper',
                      onTap: () => _openSurprise(items),
                    ),
                    const SizedBox(width: 8),
                    _HeaderIconChip(
                      icon: _searching ? LucideIcons.x : LucideIcons.search,
                      label: 'Search wallpapers',
                      active: _searching,
                      onTap: () {
                        setState(() {
                          _searching = !_searching;
                          if (!_searching) {
                            _searchCtrl.clear();
                            _query = '';
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            // Animated Search Bar
            if (_searching)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF121925),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.green.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.search, size: 17, color: AppColors.green),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            autofocus: true,
                            onChanged: (v) => setState(() => _query = v),
                            style: uStyle(12.5, color: Colors.white),
                            decoration: InputDecoration(
                              isCollapsed: true,
                              border: InputBorder.none,
                              hintText: 'Search nature, space, neon, ocean...',
                              hintStyle: uStyle(12, color: AppColors.muted),
                            ),
                          ),
                        ),
                        if (_query.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                            child: const Icon(LucideIcons.x, size: 16, color: AppColors.muted),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            // Daily Picks Hero Carousel (hidden while searching)
            if (!_searching && _query.isEmpty)
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Daily Picks',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: uStyle(15, weight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.green.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AppColors.green.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Text(
                              '4K UHD',
                              style: uStyle(
                                8,
                                weight: FontWeight.w800,
                                color: AppColors.green,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < featured.length; i++)
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  margin: const EdgeInsets.only(left: 4),
                                  width: i == _heroIndex ? 14 : 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: i == _heroIndex
                                        ? AppColors.green
                                        : const Color(0xFF334155),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 290,
                      child: PageView.builder(
                        controller: _heroCtrl,
                        itemCount: featured.length,
                        onPageChanged: (i) => setState(() => _heroIndex = i),
                        itemBuilder: (context, i) {
                          final item = featured[i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: _HeroWallpaperCard(
                              item: item,
                              isFavorite: store.isFavorite(item.id),
                              onFavorite: () => store.toggleFavorite(item),
                              onTap: () => _openViewer(featured, i),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            // Category Pills
            if (_query.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 18, 0, 12),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        for (final cat in wallpaperCategories) ...[
                          if (cat != wallpaperAllCategory) const SizedBox(width: 8),
                          Pressable(
                            onTap: () {
                              setState(() => _category = cat);
                              store.loadMore(category: cat);
                            },
                            scale: 0.95,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: cat == _category
                                    ? AppColors.green
                                    : const Color(0xFF121925),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: cat == _category
                                      ? AppColors.green
                                      : const Color(0xFF233044),
                                ),
                              ),
                              child: Text(
                                cat,
                                style: uStyle(
                                  11,
                                  weight: FontWeight.w700,
                                  color: cat == _category
                                      ? AppColors.ink
                                      : AppColors.text,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            // Grid Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _query.isNotEmpty
                            ? 'Results for "${_query.trim()}"'
                            : _category == wallpaperAllCategory
                                ? 'Infinite Gallery'
                                : '$_category Wallpapers',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uStyle(16, weight: FontWeight.w800, letterSpacing: -0.3),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${items.length}+ walls',
                      style: uStyle(10.5, weight: FontWeight.w700, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ),
            // Infinite Portrait Grid
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: columns == 3 ? 0.58 : 0.62,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = items[index];
                    return _WallpaperGridTile(
                      item: item,
                      compact: columns == 3,
                      isFavorite: store.isFavorite(item.id),
                      onFavorite: () => store.toggleFavorite(item),
                      onTap: () => _openViewer(items, index),
                    );
                  },
                  childCount: items.length,
                ),
              ),
            ),
            // Load more footer
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),
                child: Center(
                  child: store.loadingMore
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: AppColors.green,
                          ),
                        )
                      : Pressable(
                          onTap: () => store.loadMore(category: _category),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF131B28),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: const Color(0xFF28374D)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.sparkles,
                                  size: 14,
                                  color: AppColors.green,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  'Load more wallpapers',
                                  style: uStyle(11.5, weight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollectionsTab extends StatelessWidget {
  const _CollectionsTab({required this.store});

  final WallpaperStore store;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
        children: [
          Text(
            'Collections',
            style: uStyle(26, weight: FontWeight.w800, letterSpacing: -0.8),
          ),
          const SizedBox(height: 4),
          Text(
            'Curated moods with unlimited high-resolution backdrops',
            style: uStyle(11.5, color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          for (final col in wallpaperCollections) ...[
            Pressable(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _CollectionFeedScreen(
                    store: store,
                    collection: col,
                  ),
                ),
              ),
              scale: 0.98,
              child: Container(
                height: 156,
                margin: const EdgeInsets.only(bottom: 14),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: col.accent.withValues(alpha: 0.45)),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: col.coverUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => const ColoredBox(color: Color(0xFF131B28)),
                      errorWidget: (_, _, _) => const ColoredBox(color: Color(0xFF131B28)),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                          colors: [Color(0xE8070B12), Color(0x40070B12)],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: col.accent,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'UNLIMITED',
                                  style: uStyle(
                                    8.5,
                                    weight: FontWeight.w900,
                                    color: AppColors.ink,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.black.withValues(alpha: 0.45),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: const Icon(
                                  LucideIcons.arrowUpRight,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            col.title,
                            style: uStyle(20, weight: FontWeight.w800, letterSpacing: -0.4),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            col.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: uStyle(11, color: const Color(0xFFD0D7DF)),
                          ),
                        ],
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
}

class _CollectionFeedScreen extends StatefulWidget {
  const _CollectionFeedScreen({required this.store, required this.collection});

  final WallpaperStore store;
  final WallpaperCollection collection;

  @override
  State<_CollectionFeedScreen> createState() => _CollectionFeedScreenState();
}

class _CollectionFeedScreenState extends State<_CollectionFeedScreen> {
  final _scroll = ScrollController();
  late final List<WallpaperItem> _items = [
    ...widget.store.itemsForCategory(widget.collection.category),
    ...widget.store.buildSeededBatch(
      category: widget.collection.category,
      seedPrefix: widget.collection.seedPrefix,
      startIndex: 0,
      count: 16,
    ),
  ];
  int _seedOffset = 16;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 380) {
        _appendMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<WallpaperItem> _appendMore() {
    final batch = widget.store.buildSeededBatch(
      category: widget.collection.category,
      seedPrefix: widget.collection.seedPrefix,
      startIndex: _seedOffset,
      count: 16,
    );
    _seedOffset += 16;
    setState(() => _items.addAll(batch));
    return _items;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final columns = widget.store.gridColumns;
        return Scaffold(
          backgroundColor: const Color(0xFF080C12),
          appBar: AppBar(
            backgroundColor: const Color(0xFF080C12),
            surfaceTintColor: Colors.transparent,
            title: Text(
              widget.collection.title,
              style: uStyle(18, weight: FontWeight.w800),
            ),
          ),
          body: GridView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: columns == 3 ? 0.58 : 0.62,
            ),
            itemCount: _items.length,
            itemBuilder: (context, index) {
              final item = _items[index];
              return _WallpaperGridTile(
                item: item,
                compact: columns == 3,
                isFavorite: widget.store.isFavorite(item.id),
                onFavorite: () => widget.store.toggleFavorite(item),
                onTap: () => openWallpaperViewer(
                  context,
                  store: widget.store,
                  wallpapers: _items,
                  initialIndex: index,
                  onLoadMore: () async => _appendMore(),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _FavoritesTab extends StatelessWidget {
  const _FavoritesTab({required this.store, required this.onExplore});

  final WallpaperStore store;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final favs = store.favorites;
    final columns = store.gridColumns;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Favorites',
                  style: uStyle(26, weight: FontWeight.w800, letterSpacing: -0.8),
                ),
                const SizedBox(width: 10),
                if (favs.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF151E2B),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFF29374C)),
                    ),
                    child: Text(
                      '${favs.length}',
                      style: uStyle(10.5, weight: FontWeight.w800, color: AppColors.green),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Your personal collection of saved wallpapers',
              style: uStyle(11.5, color: AppColors.muted),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: favs.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF121A26),
                              border: Border.all(color: const Color(0xFF253247)),
                            ),
                            child: const Icon(
                              LucideIcons.heart,
                              size: 28,
                              color: AppColors.green,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No favorites yet',
                            style: uStyle(17, weight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(
                              'Tap the heart on any wallpaper or double-tap in fullscreen to save it here.',
                              textAlign: TextAlign.center,
                              style: uStyle(11.5, color: AppColors.muted, height: 1.5),
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: 190,
                            child: AppButton(
                              label: 'Explore Wallpapers',
                              icon: LucideIcons.sparkles,
                              onTap: onExplore,
                            ),
                          ),
                        ],
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: columns == 3 ? 0.58 : 0.62,
                      ),
                      itemCount: favs.length,
                      itemBuilder: (context, index) {
                        final item = favs[index];
                        return _WallpaperGridTile(
                          item: item,
                          compact: columns == 3,
                          isFavorite: true,
                          onFavorite: () => store.toggleFavorite(item),
                          onTap: () => openWallpaperViewer(
                            context,
                            store: store,
                            wallpapers: favs,
                            initialIndex: index,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WallpaperSettingsTab extends StatelessWidget {
  const _WallpaperSettingsTab({required this.store});

  final WallpaperStore store;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
        children: [
          Text(
            'Settings',
            style: uStyle(26, weight: FontWeight.w800, letterSpacing: -0.8),
          ),
          const SizedBox(height: 4),
          Text(
            'Customize your gallery viewing experience',
            style: uStyle(11.5, color: AppColors.muted),
          ),
          const SizedBox(height: 22),
          _WallSettingLabel('DISPLAY & GALLERY'),
          _WallSettingGroup(
            children: [
              _WallSettingRow(
                icon: LucideIcons.layoutGrid,
                title: 'Grid density',
                subtitle: '${store.gridColumns} columns per row',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in const [2, 3]) ...[
                      if (c != 2) const SizedBox(width: 6),
                      _WallChoicePill(
                        label: '$c',
                        selected: store.gridColumns == c,
                        onTap: () => store.setGridColumns(c),
                      ),
                    ],
                  ],
                ),
              ),
              _WallSettingRow(
                icon: LucideIcons.playCircle,
                title: 'Slideshow speed',
                subtitle: 'Auto-advance every ${store.slideshowSeconds}s',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final sec in const [4, 6, 10]) ...[
                      if (sec != 4) const SizedBox(width: 5),
                      _WallChoicePill(
                        label: '${sec}s',
                        selected: store.slideshowSeconds == sec,
                        onTap: () => store.setSlideshowSeconds(sec),
                      ),
                    ],
                  ],
                ),
              ),
              _WallSettingRow(
                icon: LucideIcons.wifi,
                title: 'Data saver thumbnails',
                subtitle: 'Load lighter previews while scrolling',
                trailing: UToggle(value: state.dataSaver),
                onTap: () => state.setDataSaver(!state.dataSaver),
              ),
            ],
          ),
          _WallSettingLabel('STORAGE'),
          _WallSettingGroup(
            children: [
              _WallSettingRow(
                icon: LucideIcons.refreshCw,
                title: 'Refresh gallery',
                subtitle: 'Load fresh wallpapers and latest settings',
                trailing: const Icon(LucideIcons.chevronRight, size: 17, color: AppColors.muted),
                onTap: () async {
                  await Future.wait([
                    store.refresh(),
                    state.sync(force: true),
                  ]);
                  if (context.mounted) showAppToast(context, 'Gallery refreshed');
                },
              ),
              _WallSettingRow(
                icon: LucideIcons.trash2,
                title: 'Clear image cache',
                subtitle: 'Free up cached wallpaper previews',
                trailing: const Icon(LucideIcons.chevronRight, size: 17, color: AppColors.muted),
                onTap: () => AppRestarter.clearCacheAndRestart(context),
              ),
            ],
          ),
          _WallSettingLabel('ABOUT'),
          _WallSettingGroup(
            children: [
              _WallSettingRow(
                icon: LucideIcons.sparkles,
                title: 'Ayoma Wallpapers',
                subtitle: 'Version ${state.appVersion} • Unlimited 4K Wallpapers',
                trailing: const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroWallpaperCard extends StatelessWidget {
  const _HeroWallpaperCard({
    required this.item,
    required this.isFavorite,
    required this.onFavorite,
    required this.onTap,
  });

  final WallpaperItem item;
  final bool isFavorite;
  final VoidCallback onFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dataSaver = AppScope.of(context).dataSaver;
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: imageUrlFor(item.thumbUrl, dataSaver: dataSaver),
              fit: BoxFit.cover,
              placeholder: (_, _) => const ColoredBox(color: Color(0xFF131B28)),
              errorWidget: (_, _, _) => const ColoredBox(color: Color(0xFF131B28)),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  stops: [0, 0.55, 1],
                  colors: [Color(0xDD06090F), Color(0x1806090F), Color(0x3306090F)],
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                    ),
                    child: Text(
                      item.category.toUpperCase(),
                      style: uStyle(8.5, weight: FontWeight.w800, letterSpacing: 0.6),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onFavorite();
                    },
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.52),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                      ),
                      child: Icon(
                        isFavorite ? Icons.favorite_rounded : LucideIcons.heart,
                        size: 17,
                        color: isFavorite ? const Color(0xFFFF4D6D) : Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uStyle(18, weight: FontWeight.w800, letterSpacing: -0.3),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'By ${item.author}  •  ${item.resolution}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uStyle(10.5, color: const Color(0xFFD0D7DF)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WallpaperGridTile extends StatelessWidget {
  const _WallpaperGridTile({
    required this.item,
    required this.compact,
    required this.isFavorite,
    required this.onFavorite,
    required this.onTap,
  });

  final WallpaperItem item;
  final bool compact;
  final bool isFavorite;
  final VoidCallback onFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dataSaver = AppScope.of(context).dataSaver;
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      semanticLabel: item.title,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(compact ? 14 : 18),
          color: const Color(0xFF121925),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: imageUrlFor(item.thumbUrl, dataSaver: dataSaver),
              fit: BoxFit.cover,
              fadeInDuration: const Duration(milliseconds: 220),
              placeholder: (_, _) => const ColoredBox(color: Color(0xFF131C2A)),
              errorWidget: (_, _, _) => const ColoredBox(
                color: Color(0xFF131C2A),
                child: Center(
                  child: Icon(LucideIcons.image, size: 22, color: AppColors.faint),
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  stops: [0, 0.42, 1],
                  colors: [Color(0xCC06090F), Color(0x0006090F), Color(0x0006090F)],
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onFavorite();
                },
                child: Container(
                  width: compact ? 28 : 32,
                  height: compact ? 28 : 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.5),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                  ),
                  child: Icon(
                    isFavorite ? Icons.favorite_rounded : LucideIcons.heart,
                    size: compact ? 13 : 15,
                    color: isFavorite ? const Color(0xFFFF4D6D) : Colors.white,
                  ),
                ),
              ),
            ),
            if (!compact)
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uStyle(11.5, weight: FontWeight.w800),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      item.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uStyle(9, color: const Color(0xFFBAC5D1)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconChip extends StatelessWidget {
  const _HeaderIconChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.92,
      semanticLabel: label,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: active ? AppColors.green : const Color(0xFF131B28),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? AppColors.green : const Color(0xFF253348),
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: active ? AppColors.ink : Colors.white,
        ),
      ),
    );
  }
}

class _WallpaperBottomNav extends StatelessWidget {
  const _WallpaperBottomNav({
    required this.index,
    required this.favoritesCount,
    required this.onSelect,
  });

  final int index;
  final int favoritesCount;
  final ValueChanged<int> onSelect;

  static const _tabs = [
    ('Explore', LucideIcons.sparkles, LucideIcons600.sparkles),
    ('Collections', LucideIcons.layoutGrid, LucideIcons600.layoutGrid),
    ('Favorites', LucideIcons.heart, LucideIcons600.heart),
    ('Settings', LucideIcons.slidersHorizontal, LucideIcons600.slidersHorizontal),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      height: 68 + bottom,
      padding: EdgeInsets.only(bottom: bottom),
      decoration: const BoxDecoration(
        color: Color(0xFF0D131D),
        border: Border(top: BorderSide(color: Color(0xFF1F2B3D))),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(i),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          i == index ? _tabs[i].$3 : _tabs[i].$2,
                          size: 20,
                          color: i == index ? AppColors.green : AppColors.navInactive,
                        ),
                        if (i == 2 && favoritesCount > 0)
                          Positioned(
                            right: -7,
                            top: -4,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFFFF4D6D),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _tabs[i].$1,
                      style: uStyle(
                        9.5,
                        weight: FontWeight.w700,
                        color: i == index ? AppColors.green : AppColors.navInactive,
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

class _WallChoicePill extends StatelessWidget {
  const _WallChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.94,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.green : const Color(0xFF192334),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? AppColors.green : const Color(0xFF29384F),
          ),
        ),
        child: Text(
          label,
          style: uStyle(
            10.5,
            weight: FontWeight.w800,
            color: selected ? AppColors.ink : AppColors.text,
          ),
        ),
      ),
    );
  }
}

class _WallSettingLabel extends StatelessWidget {
  const _WallSettingLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 9),
      child: Text(
        text,
        style: uStyle(
          9.5,
          weight: FontWeight.w800,
          color: AppColors.dim,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

class _WallSettingGroup extends StatelessWidget {
  const _WallSettingGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF111824),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF223045)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFF223045)),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _WallSettingRow extends StatelessWidget {
  const _WallSettingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF192334),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 18, color: AppColors.green),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: uStyle(12.5, weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: uStyle(9.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}
