import 'package:flutter/painting.dart';

class WallpaperItem {
  const WallpaperItem({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    required this.thumbUrl,
    required this.fullUrl,
    this.resolution = '1440 × 2560',
    this.palette = const [
      Color(0xFF0E1726),
      Color(0xFF1F3354),
      Color(0xFF38BDF8),
      Color(0xFFA8EF3A),
    ],
    this.featured = false,
  });

  factory WallpaperItem.fromJson(Map<String, dynamic> j) {
    final rawPalette = (j['palette'] as List?) ?? const [];
    final colors = <Color>[
      for (final c in rawPalette)
        if (c is int) Color(c),
    ];
    return WallpaperItem(
      id: '${j['id'] ?? ''}',
      title: '${j['title'] ?? 'Untitled'}',
      author: '${j['author'] ?? 'Curated Artist'}',
      category: '${j['category'] ?? 'Nature'}',
      thumbUrl: '${j['thumbUrl'] ?? ''}',
      fullUrl: '${j['fullUrl'] ?? ''}',
      resolution: '${j['resolution'] ?? '1440 × 2560'}',
      palette: colors.isEmpty
          ? const [
              Color(0xFF0E1726),
              Color(0xFF1F3354),
              Color(0xFF38BDF8),
              Color(0xFFA8EF3A),
            ]
          : colors,
      featured: j['featured'] == true,
    );
  }

  final String id;
  final String title;
  final String author;
  final String category;
  final String thumbUrl;
  final String fullUrl;
  final String resolution;
  final List<Color> palette;
  final bool featured;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'category': category,
    'thumbUrl': thumbUrl,
    'fullUrl': fullUrl,
    'resolution': resolution,
    'palette': [for (final c in palette) c.toARGB32()],
    'featured': featured,
  };
}

class WallpaperCollection {
  const WallpaperCollection({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.coverUrl,
    required this.accent,
    required this.seedPrefix,
  });

  final String id;
  final String title;
  final String subtitle;
  final String category;
  final String coverUrl;
  final Color accent;
  final String seedPrefix;
}

const wallpaperAllCategory = 'All';

const wallpaperCategories = <String>[
  wallpaperAllCategory,
  'Nature',
  'AMOLED',
  'Space',
  'Architecture',
  'Ocean',
  'Minimal',
  'Abstract',
  'City',
  'Mountains',
];
