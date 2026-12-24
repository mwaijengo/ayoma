import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'wallpaper_model.dart';

String _unsplash(String photoId, {int w = 720, int q = 80}) =>
    'https://images.unsplash.com/$photoId?auto=format&fit=crop&w=$w&q=$q';

WallpaperItem _curated({
  required String id,
  required String photoId,
  required String title,
  required String author,
  required String category,
  required List<Color> palette,
  bool featured = false,
}) {
  return WallpaperItem(
    id: 'curated_$id',
    title: title,
    author: author,
    category: category,
    thumbUrl: _unsplash(photoId, w: 720, q: 80),
    fullUrl: _unsplash(photoId, w: 1800, q: 92),
    resolution: '4K UHD',
    palette: palette,
    featured: featured,
  );
}

final List<WallpaperItem> _curatedWallpapers = [
  _curated(
    id: '01',
    photoId: 'photo-1506744038136-46273834b3fb',
    title: 'Emerald Valley Dusk',
    author: 'Bailey Zindel',
    category: 'Nature',
    palette: const [Color(0xFF0C1F24), Color(0xFF1F4E5F), Color(0xFF5FA8D3), Color(0xFFF3C677)],
    featured: true,
  ),
  _curated(
    id: '02',
    photoId: 'photo-1462331940025-496dfbfc7564',
    title: 'Deep Nebula Drift',
    author: 'NASA Archive',
    category: 'Space',
    palette: const [Color(0xFF090B1A), Color(0xFF2B1B4D), Color(0xFF7B2CBF), Color(0xFFFF9E7D)],
    featured: true,
  ),
  _curated(
    id: '03',
    photoId: 'photo-1519681393784-d120267933ba',
    title: 'Starlight Ridge',
    author: 'Benjamin Voros',
    category: 'Mountains',
    palette: const [Color(0xFF0A1026), Color(0xFF1E2D52), Color(0xFF5472A8), Color(0xFFD9E6F7)],
    featured: true,
  ),
  _curated(
    id: '04',
    photoId: 'photo-1518837695005-2083093ee35b',
    title: 'Midnight Pacific Swell',
    author: 'Matt Hardy',
    category: 'Ocean',
    palette: const [Color(0xFF061621), Color(0xFF0B3C5D), Color(0xFF328CC1), Color(0xFFB5E2FA)],
    featured: true,
  ),
  _curated(
    id: '05',
    photoId: 'photo-1550684848-fac1c5b4e853',
    title: 'Obsidian Neon Flow',
    author: 'Pawel Czerwinski',
    category: 'AMOLED',
    palette: const [Color(0xFF050508), Color(0xFF1A1423), Color(0xFF6B2D5C), Color(0xFFF0386B)],
    featured: true,
  ),
  _curated(
    id: '06',
    photoId: 'photo-1486406146926-c627a92ad1ab',
    title: 'Glass Monolith',
    author: 'Sean Pollock',
    category: 'Architecture',
    palette: const [Color(0xFF0D1B2A), Color(0xFF1B263B), Color(0xFF415A77), Color(0xFFE0E1DD)],
    featured: true,
  ),
  _curated(
    id: '07',
    photoId: 'photo-1507525428034-b723cf961d3e',
    title: 'Golden Tide Horizon',
    author: 'Sean Oulashin',
    category: 'Ocean',
    palette: const [Color(0xFF1B3B4B), Color(0xFF3D7A8A), Color(0xFFE8A87C), Color(0xFFFDE2B8)],
  ),
  _curated(
    id: '08',
    photoId: 'photo-1511884642898-4c92249e20b6',
    title: 'Nordic Pine Mist',
    author: 'Lukasz Szmigiel',
    category: 'Nature',
    palette: const [Color(0xFF0F1E19), Color(0xFF234235), Color(0xFF567D6B), Color(0xFFC8DCD3)],
  ),
  _curated(
    id: '09',
    photoId: 'photo-1534796636912-3b95b3ab5986',
    title: 'Velvet Starfield',
    author: 'Jeremy Thomas',
    category: 'AMOLED',
    palette: const [Color(0xFF04050B), Color(0xFF121833), Color(0xFF3A4F7A), Color(0xFFE8EEF7)],
  ),
  _curated(
    id: '10',
    photoId: 'photo-1514565131-fce0801e5785',
    title: 'Cyberpunk Skyline',
    author: 'Jacek Dylag',
    category: 'City',
    palette: const [Color(0xFF0D0E1B), Color(0xFF252850), Color(0xFFE63946), Color(0xFFFFB703)],
  ),
  _curated(
    id: '11',
    photoId: 'photo-1470071459604-3b5ec3a7fe05',
    title: 'Highland Cloud Sea',
    author: 'v2osk',
    category: 'Mountains',
    palette: const [Color(0xFF132028), Color(0xFF2E4A59), Color(0xFF7B9EB0), Color(0xFFEAF0F2)],
  ),
  _curated(
    id: '12',
    photoId: 'photo-1557682250-33bd709cbe85',
    title: 'Prism Gradient Silk',
    author: 'Codioful Studio',
    category: 'Abstract',
    palette: const [Color(0xFF1A0B2E), Color(0xFF531CB3), Color(0xFFA06CD5), Color(0xFFFF758F)],
  ),
  _curated(
    id: '13',
    photoId: 'photo-1494438639946-1ebd1d20bf85',
    title: 'Warm Lamp Minimal',
    author: 'David van Dijk',
    category: 'Minimal',
    palette: const [Color(0xFF18181A), Color(0xFF333338), Color(0xFFB8A99A), Color(0xFFF4EDE4)],
  ),
  _curated(
    id: '14',
    photoId: 'photo-1451187580459-43490279c0fa',
    title: 'Orbital Night Lights',
    author: 'NASA Earth',
    category: 'Space',
    palette: const [Color(0xFF030712), Color(0xFF0D2149), Color(0xFF38BDF8), Color(0xFFFACC15)],
  ),
  _curated(
    id: '15',
    photoId: 'photo-1513694203232-719a280e022f',
    title: 'Concrete Sunlight',
    author: 'R Architecture',
    category: 'Architecture',
    palette: const [Color(0xFF1F2227), Color(0xFF4A5059), Color(0xFFA9B1BC), Color(0xFFECEFF4)],
  ),
  _curated(
    id: '16',
    photoId: 'photo-1477959858617-67f85cf4f1df',
    title: 'Downtown Twilight',
    author: 'Pedro Lastra',
    category: 'City',
    palette: const [Color(0xFF0B132B), Color(0xFF1C2541), Color(0xFF5BC0BE), Color(0xFFF6AE2D)],
  ),
  _curated(
    id: '17',
    photoId: 'photo-1509198397868-475647b2a1e5',
    title: 'Noir Geometry',
    author: 'Florian Olivo',
    category: 'AMOLED',
    palette: const [Color(0xFF050608), Color(0xFF141821), Color(0xFF2E384D), Color(0xFFA8EF3A)],
  ),
  _curated(
    id: '18',
    photoId: 'photo-1518173946687-a4c8892bbd9f',
    title: 'Raindrop Canopy',
    author: 'Eberhard Grossgasteiger',
    category: 'Nature',
    palette: const [Color(0xFF0B1D13), Color(0xFF1B4332), Color(0xFF40916C), Color(0xFFB7E4C7)],
  ),
  _curated(
    id: '19',
    photoId: 'photo-1541701494587-cb58502866ab',
    title: 'Liquid Acrylic Bloom',
    author: 'Lucas Benjamin',
    category: 'Abstract',
    palette: const [Color(0xFF101820), Color(0xFF005F73), Color(0xFFEE9B00), Color(0xFFCA6702)],
  ),
  _curated(
    id: '20',
    photoId: 'photo-1507608616759-54f48f0af0ee',
    title: 'Silent Drift Balloons',
    author: 'Ian Dooley',
    category: 'Minimal',
    palette: const [Color(0xFF1E3246), Color(0xFF4F759B), Color(0xFFD99B82), Color(0xFFF7E1D7)],
  ),
  _curated(
    id: '21',
    photoId: 'photo-1464822759023-fed622ff2c3b',
    title: 'Alpenglow Summit',
    author: 'Kalen Emsley',
    category: 'Mountains',
    palette: const [Color(0xFF141B24), Color(0xFF2D4059), Color(0xFFEA5455), Color(0xFFF07B3F)],
  ),
  _curated(
    id: '22',
    photoId: 'photo-1505118380757-91f5f5632de0',
    title: 'Turquoise Reef Line',
    author: 'Shifaaz Shamoon',
    category: 'Ocean',
    palette: const [Color(0xFF022B3A), Color(0xFF0A6C74), Color(0xFF2EC4B6), Color(0xFFCBF3F0)],
  ),
  _curated(
    id: '23',
    photoId: 'photo-1519501025264-65ba15a82390',
    title: 'Rainy Tokyo Alley',
    author: 'Andre Benz',
    category: 'City',
    palette: const [Color(0xFF090B14), Color(0xFF1D2440), Color(0xFF00BBF9), Color(0xFFF15BB5)],
  ),
  _curated(
    id: '24',
    photoId: 'photo-1543722530-d2c3201371e7',
    title: 'Lunar Eclipse Halo',
    author: 'Aldebaran S',
    category: 'Space',
    palette: const [Color(0xFF050507), Color(0xFF1C1F2E), Color(0xFF8D99AE), Color(0xFFEDF2F4)],
  ),
];

final List<WallpaperCollection> wallpaperCollections = [
  WallpaperCollection(
    id: 'amoled',
    title: 'Midnight AMOLED',
    subtitle: 'True blacks & electric highlights crafted for OLED displays',
    category: 'AMOLED',
    coverUrl: _unsplash('photo-1550684848-fac1c5b4e853', w: 1000, q: 82),
    accent: const Color(0xFFF0386B),
    seedPrefix: 'amoled-dark',
  ),
  WallpaperCollection(
    id: 'nature',
    title: 'Serene Nature',
    subtitle: 'Misty forests, golden meadows and calm wilderness',
    category: 'Nature',
    coverUrl: _unsplash('photo-1506744038136-46273834b3fb', w: 1000, q: 82),
    accent: const Color(0xFFA8EF3A),
    seedPrefix: 'serene-nature',
  ),
  WallpaperCollection(
    id: 'space',
    title: 'Cosmic Horizons',
    subtitle: 'Deep space nebulae, starfields and orbital vistas',
    category: 'Space',
    coverUrl: _unsplash('photo-1462331940025-496dfbfc7564', w: 1000, q: 82),
    accent: const Color(0xFF8B5CF6),
    seedPrefix: 'cosmic-space',
  ),
  WallpaperCollection(
    id: 'ocean',
    title: 'Oceanic Calm',
    subtitle: 'Deep Pacific blues, coastal waves and glowing horizons',
    category: 'Ocean',
    coverUrl: _unsplash('photo-1518837695005-2083093ee35b', w: 1000, q: 82),
    accent: const Color(0xFF38BDF8),
    seedPrefix: 'ocean-calm',
  ),
  WallpaperCollection(
    id: 'mountains',
    title: 'Alpine Peaks',
    subtitle: 'Dramatic mountain ridges above the clouds',
    category: 'Mountains',
    coverUrl: _unsplash('photo-1519681393784-d120267933ba', w: 1000, q: 82),
    accent: const Color(0xFF60A5FA),
    seedPrefix: 'alpine-peaks',
  ),
  WallpaperCollection(
    id: 'city',
    title: 'Urban Neon',
    subtitle: 'After-dark skylines, rain reflections and city energy',
    category: 'City',
    coverUrl: _unsplash('photo-1519501025264-65ba15a82390', w: 1000, q: 82),
    accent: const Color(0xFFF59E0B),
    seedPrefix: 'urban-neon',
  ),
  WallpaperCollection(
    id: 'architecture',
    title: 'Modern Geometry',
    subtitle: 'Glass facades, clean concrete lines and light interplay',
    category: 'Architecture',
    coverUrl: _unsplash('photo-1486406146926-c627a92ad1ab', w: 1000, q: 82),
    accent: const Color(0xFF94A3B8),
    seedPrefix: 'modern-arch',
  ),
  WallpaperCollection(
    id: 'abstract',
    title: 'Liquid Abstract',
    subtitle: 'Fluid pigments, silk gradients and tactile textures',
    category: 'Abstract',
    coverUrl: _unsplash('photo-1557682250-33bd709cbe85', w: 1000, q: 82),
    accent: const Color(0xFFEC4899),
    seedPrefix: 'liquid-art',
  ),
];

const _titleAdjectives = [
  'Velvet',
  'Luminous',
  'Silent',
  'Nordic',
  'Obsidian',
  'Golden',
  'Cobalt',
  'Solar',
  'Misty',
  'Crystal',
  'Amber',
  'Lunar',
  'Arctic',
  'Emerald',
  'Crimson',
  'Prism',
];

const _titleNouns = [
  'Horizon',
  'Drift',
  'Echo',
  'Sanctuary',
  'Pulse',
  'Monolith',
  'Canopy',
  'Wave',
  'Summit',
  'Mirage',
  'Nocturne',
  'Bloom',
  'Radiance',
  'Cascade',
  'Silhouette',
  'Vistas',
];

const _categoryPalettes = <String, List<Color>>{
  'Nature': [Color(0xFF0C1F17), Color(0xFF1E4631), Color(0xFF52B788), Color(0xFFD8F3DC)],
  'AMOLED': [Color(0xFF040507), Color(0xFF141822), Color(0xFF38BDF8), Color(0xFFA8EF3A)],
  'Space': [Color(0xFF070815), Color(0xFF241645), Color(0xFF8B5CF6), Color(0xFFF472B6)],
  'Architecture': [Color(0xFF111827), Color(0xFF334155), Color(0xFF94A3B8), Color(0xFFF1F5F9)],
  'Ocean': [Color(0xFF031926), Color(0xFF0B4F6C), Color(0xFF38BDF8), Color(0xFFBAE6FD)],
  'Minimal': [Color(0xFF171717), Color(0xFF404040), Color(0xFFA3A3A3), Color(0xFFF5F5F5)],
  'Abstract': [Color(0xFF180A29), Color(0xFF6D28D9), Color(0xFFEC4899), Color(0xFFFDBA74)],
  'City': [Color(0xFF0C1022), Color(0xFF1E293B), Color(0xFFF43F5E), Color(0xFFFACC15)],
  'Mountains': [Color(0xFF0F172A), Color(0xFF1E3A5F), Color(0xFF60A5FA), Color(0xFFE2E8F0)],
};

/// Manages unlimited wallpaper feeds, favorites, and user display preferences.
class WallpaperStore extends ChangeNotifier {
  WallpaperStore._(this._prefs, {http.Client? client})
    : _http = client ?? http.Client(),
      _gridColumns = _prefs.getInt(_kColumns) ?? 2,
      _slideshowSeconds = _prefs.getInt(_kSlideshowSec) ?? 5 {
    _loadFavorites();
    _items.addAll(_curatedWallpapers);
  }

  static const _kFavorites = 'ayoma.walls.favorites';
  static const _kColumns = 'ayoma.walls.columns';
  static const _kSlideshowSec = 'ayoma.walls.slideshowSec';

  static Future<WallpaperStore> load({http.Client? client}) async {
    final prefs = await SharedPreferences.getInstance();
    return WallpaperStore._(prefs, client: client);
  }

  final SharedPreferences _prefs;
  final http.Client _http;
  final List<WallpaperItem> _items = [];
  final Map<String, WallpaperItem> _favorites = {};
  final Set<String> _seenIds = {for (final w in _curatedWallpapers) w.id};

  int _picsumPage = 1;
  int _seedBatch = 1;
  bool _loadingMore = false;
  bool _picsumExhausted = false;
  int _gridColumns;
  int _slideshowSeconds;

  List<WallpaperItem> get items => List.unmodifiable(_items);
  List<WallpaperItem> get featured =>
      _curatedWallpapers.where((w) => w.featured).toList(growable: false);
  List<WallpaperItem> get favorites => _favorites.values.toList(growable: false);
  bool get loadingMore => _loadingMore;
  int get gridColumns => _gridColumns;
  int get slideshowSeconds => _slideshowSeconds;

  bool isFavorite(String id) => _favorites.containsKey(id);

  List<WallpaperItem> itemsForCategory(String category) {
    if (category == wallpaperAllCategory) return items;
    final matched = _items.where((w) => w.category == category).toList();
    if (matched.length < 10) {
      return [
        ...matched,
        ...buildSeededBatch(category: category, startIndex: matched.length, count: 14),
      ];
    }
    return matched;
  }

  List<WallpaperItem> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return items;
    final matched = _items
        .where(
          (w) =>
              w.title.toLowerCase().contains(q) ||
              w.author.toLowerCase().contains(q) ||
              w.category.toLowerCase().contains(q),
        )
        .toList();
    if (matched.length < 8) {
      final slug = q.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
      matched.addAll(
        buildSeededBatch(
          category: 'Abstract',
          seedPrefix: 'search-$slug',
          titlePrefix: query.trim(),
          startIndex: 0,
          count: 12,
        ),
      );
    }
    return matched;
  }

  /// Generates endless high-resolution portrait wallpapers for any category or collection.
  List<WallpaperItem> buildSeededBatch({
    required String category,
    String? seedPrefix,
    String? titlePrefix,
    int startIndex = 0,
    int count = 16,
  }) {
    final prefix = seedPrefix ?? category.toLowerCase().replaceAll(' ', '-');
    final palette = _categoryPalettes[category] ?? _categoryPalettes['Nature']!;
    final result = <WallpaperItem>[];
    for (var i = 0; i < count; i++) {
      final n = startIndex + i + 1;
      final seed = 'ayoma-$prefix-$n';
      final adj = _titleAdjectives[(n * 7 + prefix.length) % _titleAdjectives.length];
      final noun = _titleNouns[(n * 11 + prefix.codeUnitAt(0)) % _titleNouns.length];
      final label = titlePrefix != null && titlePrefix.isNotEmpty
          ? '${titlePrefix[0].toUpperCase()}${titlePrefix.substring(1)} #$n'
          : '$adj $noun';
      result.add(
        WallpaperItem(
          id: 'seed_${prefix}_$n',
          title: label,
          author: 'Studio Collection',
          category: category,
          thumbUrl: 'https://picsum.photos/seed/$seed/640/960',
          fullUrl: 'https://picsum.photos/seed/$seed/1440/2560',
          resolution: '1440 × 2560',
          palette: palette,
        ),
      );
    }
    return result;
  }

  /// Loads another page of real photography from Picsum, seamlessly falling back
  /// to infinite seeded high-res wallpapers so browsing never stops.
  Future<void> loadMore({String category = wallpaperAllCategory}) async {
    if (_loadingMore) return;
    _loadingMore = true;
    notifyListeners();

    try {
      var added = 0;
      if (!_picsumExhausted && category == wallpaperAllCategory) {
        try {
          final uri = Uri.parse(
            'https://picsum.photos/v2/list?page=$_picsumPage&limit=24',
          );
          final res = await _http.get(uri).timeout(const Duration(seconds: 8));
          if (res.statusCode == 200) {
            final list = jsonDecode(res.body) as List;
            if (list.isEmpty) {
              _picsumExhausted = true;
            } else {
              _picsumPage++;
              final cats = wallpaperCategories.where((c) => c != wallpaperAllCategory).toList();
              for (final raw in list) {
                final m = raw as Map<String, dynamic>;
                final picId = '${m['id'] ?? ''}';
                if (picId.isEmpty) continue;
                final id = 'picsum_$picId';
                if (!_seenIds.add(id)) continue;
                final numId = int.tryParse(picId) ?? added;
                final cat = cats[numId % cats.length];
                final adj = _titleAdjectives[numId % _titleAdjectives.length];
                final noun = _titleNouns[(numId ~/ 3) % _titleNouns.length];
                _items.add(
                  WallpaperItem(
                    id: id,
                    title: '$adj $noun',
                    author: '${m['author'] ?? 'Featured Photographer'}',
                    category: cat,
                    thumbUrl: 'https://picsum.photos/id/$picId/640/960',
                    fullUrl: 'https://picsum.photos/id/$picId/1440/2560',
                    resolution: '1440 × 2560',
                    palette: _categoryPalettes[cat] ?? _categoryPalettes['Nature']!,
                  ),
                );
                added++;
              }
            }
          }
        } catch (_) {
          // Network hiccup or test environment: fall through to seeded batch.
        }
      }

      if (added == 0) {
        final targetCategory = category == wallpaperAllCategory
            ? wallpaperCategories[(_seedBatch % (wallpaperCategories.length - 1)) + 1]
            : category;
        final batch = buildSeededBatch(
          category: targetCategory,
          seedPrefix: '${targetCategory.toLowerCase()}-b$_seedBatch',
          startIndex: 0,
          count: 18,
        );
        _seedBatch++;
        for (final item in batch) {
          if (_seenIds.add(item.id)) {
            _items.add(item);
          }
        }
      }
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    _picsumPage = 1 + Random().nextInt(6);
    _picsumExhausted = false;
    await loadMore();
  }

  Future<void> toggleFavorite(WallpaperItem item) async {
    if (_favorites.containsKey(item.id)) {
      _favorites.remove(item.id);
    } else {
      _favorites[item.id] = item;
    }
    notifyListeners();
    await _saveFavorites();
  }

  Future<void> setGridColumns(int columns) async {
    final clamped = columns.clamp(2, 3);
    if (_gridColumns == clamped) return;
    _gridColumns = clamped;
    notifyListeners();
    await _prefs.setInt(_kColumns, clamped);
  }

  Future<void> setSlideshowSeconds(int seconds) async {
    if (_slideshowSeconds == seconds) return;
    _slideshowSeconds = seconds;
    notifyListeners();
    await _prefs.setInt(_kSlideshowSec, seconds);
  }

  void _loadFavorites() {
    final raw = _prefs.getString(_kFavorites);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw) as List;
      for (final entry in list) {
        final item = WallpaperItem.fromJson((entry as Map).cast<String, dynamic>());
        if (item.id.isNotEmpty) _favorites[item.id] = item;
      }
    } catch (_) {
      _prefs.remove(_kFavorites);
    }
  }

  Future<void> _saveFavorites() async {
    final payload = [for (final item in _favorites.values) item.toJson()];
    await _prefs.setString(_kFavorites, jsonEncode(payload));
  }
}
