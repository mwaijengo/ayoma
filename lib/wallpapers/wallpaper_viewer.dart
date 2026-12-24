import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'wallpaper_model.dart';
import 'wallpaper_service.dart';

Future<void> openWallpaperViewer(
  BuildContext context, {
  required WallpaperStore store,
  required List<WallpaperItem> wallpapers,
  required int initialIndex,
  Future<List<WallpaperItem>> Function()? onLoadMore,
}) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => WallpaperViewerScreen(
        store: store,
        wallpapers: wallpapers,
        initialIndex: initialIndex,
        onLoadMore: onLoadMore,
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class WallpaperViewerScreen extends StatefulWidget {
  const WallpaperViewerScreen({
    super.key,
    required this.store,
    required this.wallpapers,
    required this.initialIndex,
    this.onLoadMore,
  });

  final WallpaperStore store;
  final List<WallpaperItem> wallpapers;
  final int initialIndex;
  final Future<List<WallpaperItem>> Function()? onLoadMore;

  @override
  State<WallpaperViewerScreen> createState() => _WallpaperViewerScreenState();
}

class _WallpaperViewerScreenState extends State<WallpaperViewerScreen> {
  late List<WallpaperItem> _list = List<WallpaperItem>.of(widget.wallpapers);
  late final PageController _pageController = PageController(
    initialPage: widget.initialIndex.clamp(0, _list.length - 1),
  );
  late int _index = widget.initialIndex.clamp(0, _list.length - 1);

  bool _chromeVisible = true;
  bool _lockPreview = false;
  bool _slideshow = false;
  bool _loadingMore = false;
  Timer? _slideshowTimer;

  WallpaperItem get _current => _list[_index];

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    _slideshowTimer?.cancel();
    widget.store.removeListener(_onStoreChanged);
    _pageController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _maybeLoadMore(int index) async {
    if (_loadingMore || widget.onLoadMore == null) return;
    if (index < _list.length - 4) return;
    _loadingMore = true;
    try {
      final updated = await widget.onLoadMore!();
      if (mounted && updated.length > _list.length) {
        setState(() => _list = List<WallpaperItem>.of(updated));
      }
    } finally {
      _loadingMore = false;
    }
  }

  void _toggleSlideshow() {
    HapticFeedback.selectionClick();
    setState(() {
      _slideshow = !_slideshow;
      if (_slideshow) _lockPreview = false;
    });
    _slideshowTimer?.cancel();
    if (_slideshow) {
      showAppToast(
        context,
        'Slideshow ON • ${widget.store.slideshowSeconds}s',
      );
      _slideshowTimer = Timer.periodic(
        Duration(seconds: widget.store.slideshowSeconds),
        (_) {
          if (!mounted || !_pageController.hasClients) return;
          final next = _index + 1;
          if (next < _list.length) {
            _pageController.animateToPage(
              next,
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeOutCubic,
            );
          } else {
            _maybeLoadMore(_index);
          }
        },
      );
    } else {
      showAppToast(context, 'Slideshow paused');
    }
  }

  void _toggleLockPreview() {
    HapticFeedback.selectionClick();
    setState(() {
      _lockPreview = !_lockPreview;
      if (_lockPreview) _chromeVisible = false;
    });
  }

  Future<void> _downloadWallpaper() async {
    HapticFeedback.mediumImpact();
    final uri = Uri.tryParse(_current.fullUrl);
    var opened = false;
    if (uri != null) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        opened = false;
      }
    }
    if (!mounted) return;
    if (opened) {
      showAppToast(context, 'Opening 4K wallpaper...');
    } else {
      await Clipboard.setData(ClipboardData(text: _current.fullUrl));
      if (mounted) showAppToast(context, 'HD wallpaper link copied');
    }
  }

  void _showInfoSheet() {
    HapticFeedback.selectionClick();
    final item = _current;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _WallpaperInfoSheet(item: item),
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final isFav = widget.store.isFavorite(_current.id);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _list.length,
            onPageChanged: (i) {
              setState(() => _index = i);
              _maybeLoadMore(i);
            },
            itemBuilder: (context, i) {
              final item = _list[i];
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    if (_lockPreview) {
                      _lockPreview = false;
                      _chromeVisible = true;
                    } else {
                      _chromeVisible = !_chromeVisible;
                    }
                  });
                },
                onDoubleTap: () {
                  HapticFeedback.mediumImpact();
                  widget.store.toggleFavorite(item);
                },
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 3.5,
                  child: CachedNetworkImage(
                    imageUrl: item.fullUrl,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    filterQuality: FilterQuality.high,
                    fadeInDuration: const Duration(milliseconds: 220),
                    placeholder: (_, _) => Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl: item.thumbUrl,
                          fit: BoxFit.cover,
                        ),
                        const Center(
                          child: SizedBox(
                            width: 34,
                            height: 34,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.6,
                              color: AppColors.green,
                            ),
                          ),
                        ),
                      ],
                    ),
                    errorWidget: (_, _, _) => const ColoredBox(
                      color: Color(0xFF0E141D),
                      child: Center(
                        child: Icon(
                          LucideIcons.imageOff,
                          color: AppColors.muted,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          // Subtle top/bottom contrast gradients when controls are visible.
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _chromeVisible ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: const Column(
                children: [
                  SizedBox(
                    height: 130,
                    width: double.infinity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xC8000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                  Spacer(),
                  SizedBox(
                    height: 210,
                    width: double.infinity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0xDD000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Lock Screen Live Preview Overlay
          if (_lockPreview) _LockScreenPreviewOverlay(onExit: _toggleLockPreview),
          // Top bar
          Positioned(
            top: padding.top + 12,
            left: 16,
            right: 16,
            child: IgnorePointer(
              ignoring: !_chromeVisible,
              child: AnimatedOpacity(
                opacity: _chromeVisible ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                child: Row(
                  children: [
                    _GlassCircleButton(
                      icon: LucideIcons.chevronLeft,
                      label: 'Back',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _current.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: uStyle(14, weight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_current.author}  •  ${_current.category}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: uStyle(10.5, color: const Color(0xFFD0D7DF)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Text(
                        _current.resolution,
                        style: uStyle(9, weight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Bottom Floating Glass Dock
          Positioned(
            left: 18,
            right: 18,
            bottom: padding.bottom + 18,
            child: IgnorePointer(
              ignoring: !_chromeVisible,
              child: AnimatedOpacity(
                opacity: _chromeVisible ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Swipe left or right to watch unlimited wallpapers  •  ${_index + 1} / ${_list.length}+',
                      style: uStyle(
                        10,
                        weight: FontWeight.w600,
                        color: const Color(0xFFC8D1DC),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC0D131C),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Row(
                        children: [
                          _DockIconAction(
                            icon: isFav ? Icons.favorite_rounded : LucideIcons.heart,
                            label: isFav ? 'Saved' : 'Save',
                            active: isFav,
                            activeColor: const Color(0xFFFF4D6D),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.store.toggleFavorite(_current);
                            },
                          ),
                          _DockIconAction(
                            icon: _slideshow ? LucideIcons.pause : LucideIcons.play,
                            label: _slideshow ? 'Pause' : 'Watch',
                            active: _slideshow,
                            activeColor: AppColors.green,
                            onTap: _toggleSlideshow,
                          ),
                          _DockIconAction(
                            icon: LucideIcons.smartphone,
                            label: 'Preview',
                            active: _lockPreview,
                            activeColor: const Color(0xFF38BDF8),
                            onTap: _toggleLockPreview,
                          ),
                          _DockIconAction(
                            icon: LucideIcons.palette,
                            label: 'Info',
                            onTap: _showInfoSheet,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Pressable(
                              onTap: _downloadWallpaper,
                              scale: 0.96,
                              child: Container(
                                height: 46,
                                decoration: BoxDecoration(
                                  color: AppColors.green,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          LucideIcons.download,
                                          size: 16,
                                          color: AppColors.ink,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Open HD',
                                          style: uStyle(
                                            12,
                                            weight: FontWeight.w800,
                                            color: AppColors.ink,
                                          ),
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
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassCircleButton extends StatelessWidget {
  const _GlassCircleButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.92,
      semanticLabel: label,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: 0.55),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Icon(icon, size: 20, color: Colors.white),
      ),
    );
  }
}

class _DockIconAction extends StatelessWidget {
  const _DockIconAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeColor = AppColors.green,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final color = active ? activeColor : Colors.white;
    return Pressable(
      onTap: onTap,
      scale: 0.92,
      semanticLabel: label,
      child: SizedBox(
        width: 46,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              style: uStyle(
                8.5,
                weight: FontWeight.w700,
                color: active ? activeColor : const Color(0xFFB5C0CD),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LockScreenPreviewOverlay extends StatelessWidget {
  const _LockScreenPreviewOverlay({required this.onExit});

  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final dateText = '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
    final padding = MediaQuery.paddingOf(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onExit,
      child: Stack(
        children: [
          Positioned(
            top: padding.top + 56,
            left: 0,
            right: 0,
            child: Column(
              children: [
                const Icon(LucideIcons.lock, size: 18, color: Colors.white),
                const SizedBox(height: 10),
                Text(
                  dateText,
                  style: uStyle(
                    15,
                    weight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.92),
                  ),
                ),
                Text(
                  '$hh:$mm',
                  style: uStyle(
                    74,
                    weight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -3,
                    height: 1.05,
                  ).copyWith(
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: padding.bottom + 24,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                ),
                child: Text(
                  'Tap anywhere to exit Lock Screen preview',
                  style: uStyle(10.5, weight: FontWeight.w700, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WallpaperInfoSheet extends StatelessWidget {
  const _WallpaperInfoSheet({required this.item});

  final WallpaperItem item;

  String _hex(Color c) {
    final v = c.toARGB32() & 0xFFFFFF;
    return '#${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 22 + bottom),
      decoration: const BoxDecoration(
        color: Color(0xFF101620),
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(
          top: BorderSide(color: Color(0xFF253244)),
          left: BorderSide(color: Color(0xFF253244)),
          right: BorderSide(color: Color(0xFF253244)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: const Color(0xFF394658),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          Text(item.title, style: uStyle(20, weight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            'Photo by ${item.author}',
            style: uStyle(12, color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _MetaChip(icon: LucideIcons.sparkles, label: item.category),
              const SizedBox(width: 8),
              _MetaChip(icon: LucideIcons.maximize2, label: item.resolution),
              const SizedBox(width: 8),
              const _MetaChip(icon: LucideIcons.check, label: 'Free HD'),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'COLOR PALETTE',
            style: uStyle(
              9.5,
              weight: FontWeight.w800,
              color: AppColors.muted,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final color in item.palette) ...[
                Expanded(
                  child: Pressable(
                    onTap: () {
                      final hex = _hex(color);
                      Clipboard.setData(ClipboardData(text: hex));
                      Navigator.of(context).pop();
                      showAppToast(context, 'Copied color $hex');
                    },
                    child: Container(
                      height: 54,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      alignment: Alignment.bottomCenter,
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _hex(color),
                          style: uStyle(8, weight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF182231),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFF29374C)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.green),
          const SizedBox(width: 6),
          Text(label, style: uStyle(10.5, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}
