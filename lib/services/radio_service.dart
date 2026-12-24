import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class RadioStation {
  const RadioStation({
    required this.id,
    required this.name,
    required this.streamUrl,
    required this.logoUrl,
    required this.meta,
    this.pageUrl = '',
    this.city = '',
    this.frequency = '',
  });

  factory RadioStation.fromMeta({
    required String id,
    required String name,
    required String streamUrl,
    required String logoUrl,
    required String meta,
    String pageUrl = '',
  }) {
    final parts = meta.split('·').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    final city = parts.isNotEmpty ? parts.first : 'Tanzania';
    final freq = parts.length > 1 ? parts.sublist(1).join(' · ') : '';
    return RadioStation(
      id: id,
      name: name,
      streamUrl: streamUrl,
      logoUrl: logoUrl,
      meta: meta,
      pageUrl: pageUrl,
      city: city,
      frequency: freq,
    );
  }

  factory RadioStation.fromJson(Map<String, dynamic> j) => RadioStation(
    id: '${j['id'] ?? ''}',
    name: '${j['name'] ?? ''}',
    streamUrl: '${j['streamUrl'] ?? ''}',
    logoUrl: '${j['logoUrl'] ?? ''}',
    meta: '${j['meta'] ?? ''}',
    pageUrl: '${j['pageUrl'] ?? ''}',
    city: '${j['city'] ?? ''}',
    frequency: '${j['frequency'] ?? ''}',
  );

  final String id;
  final String name;
  final String streamUrl;
  final String logoUrl;
  final String meta;
  final String pageUrl;
  final String city;
  final String frequency;

  String get shortFrequency {
    if (frequency.isEmpty) return 'LIVE';
    return frequency.split(',').first.trim();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'streamUrl': streamUrl,
    'logoUrl': logoUrl,
    'meta': meta,
    'pageUrl': pageUrl,
    'city': city,
    'frequency': frequency,
  };
}

class RadioFilter {
  const RadioFilter({
    required this.id,
    required this.label,
    this.path,
    this.cityMatch,
  });

  final String id;
  final String label;

  /// Relative path on `radio-tanzania.com` when fetching a genre/city page.
  final String? path;

  /// Local city substring match when filtering the full loaded station list.
  final String? cityMatch;
}

const radioFilters = <RadioFilter>[
  RadioFilter(id: 'all', label: 'Zote'),
  RadioFilter(id: 'favorites', label: 'Pendwa'),
  RadioFilter(id: 'dar', label: 'Dar es Salaam', cityMatch: 'dar es salaam'),
  RadioFilter(id: 'arusha', label: 'Arusha', cityMatch: 'arusha'),
  RadioFilter(id: 'zanzibar', label: 'Zanzibar', cityMatch: 'zanzibar'),
  RadioFilter(id: 'mwanza', label: 'Mwanza', cityMatch: 'mwanza'),
  RadioFilter(id: 'dodoma', label: 'Dodoma', cityMatch: 'dodoma'),
  RadioFilter(id: 'mbeya', label: 'Mbeya', cityMatch: 'mbeya'),
  RadioFilter(id: 'sports', label: 'Michezo', path: 'genre/sports'),
  RadioFilter(id: 'news', label: 'Habari', path: 'genre/news'),
  RadioFilter(id: 'gospel', label: 'Injili', path: 'genre/gospel'),
  RadioFilter(id: 'african', label: 'Bongo & Afrika', path: 'genre/african-music'),
  RadioFilter(id: 'talk', label: 'Mazungumzo', path: 'genre/talk'),
];

/// Fetches live Tanzanian radio stations from `https://radio-tanzania.com/`
/// with local caching and a curated built-in fallback list.
class RadioService {
  RadioService({http.Client? client}) : _http = client ?? http.Client();

  static const baseUrl = 'https://radio-tanzania.com';
  static const _kCache = 'ayoma.radio.stations.v1';
  static const _kCacheAt = 'ayoma.radio.stationsAt.v1';
  static const _cacheTtl = Duration(hours: 6);
  static const _timeout = Duration(seconds: 12);
  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) '
        'Chrome/124.0.0.0 Mobile Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml',
    'Accept-Language': 'en-GB,en;q=0.9,sw;q=0.8',
  };

  static final RadioService instance = RadioService();

  final http.Client _http;
  List<RadioStation>? _memoryAll;
  final Map<String, List<RadioStation>> _genreCache = {};

  /// Returns immediately available stations (memory -> prefs cache -> built-in).
  Future<List<RadioStation>> loadCached() async {
    if (_memoryAll != null && _memoryAll!.isNotEmpty) return _memoryAll!;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCache);
      if (raw != null && raw.isNotEmpty) {
        final decoded = (jsonDecode(raw) as List)
            .map((e) => RadioStation.fromJson((e as Map).cast<String, dynamic>()))
            .where((s) => s.streamUrl.isNotEmpty && s.name.isNotEmpty)
            .toList();
        if (decoded.isNotEmpty) {
          _memoryAll = decoded;
          return decoded;
        }
      }
    } catch (_) {}
    return builtInStations;
  }

  /// Fetches ALL paginated stations from `radio-tanzania.com/stations`.
  /// Calls [onPartial] as soon as page 1 arrives so the UI updates quickly.
  Future<List<RadioStation>> fetchAll({
    bool force = false,
    void Function(List<RadioStation> stations)? onPartial,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (!force) {
      final at = prefs.getInt(_kCacheAt);
      if (at != null &&
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(at)) < _cacheTtl) {
        final cached = await loadCached();
        if (cached.length > builtInStations.length) return cached;
      }
    }

    try {
      final first = await _fetchPageRaw('$baseUrl/stations');
      final page1 = first.stations;
      if (page1.isNotEmpty) {
        _memoryAll = page1;
        onPartial?.call(page1);
      }

      final detectedMax = first.maxPage < 5 ? 5 : first.maxPage;
      final rest = await Future.wait([
        for (var p = 2; p <= detectedMax; p++)
          _fetchPage('$baseUrl/stations?page=$p').catchError((_) => const <RadioStation>[]),
      ]);

      final allPages = <List<RadioStation>>[page1, ...rest];
      // If the highest fetched page was still full, keep probing subsequent pages.
      var nextPage = detectedMax + 1;
      while (allPages.last.length >= 40 && nextPage <= _maxPagesCap) {
        final extra = await _fetchPage('$baseUrl/stations?page=$nextPage')
            .catchError((_) => const <RadioStation>[]);
        if (extra.isEmpty) break;
        allPages.add(extra);
        nextPage++;
      }

      final merged = _dedupe(allPages);
      if (merged.isNotEmpty) {
        _memoryAll = merged;
        await prefs.setString(_kCache, jsonEncode(merged.map((s) => s.toJson()).toList()));
        await prefs.setInt(_kCacheAt, DateTime.now().millisecondsSinceEpoch);
        return merged;
      }
    } catch (_) {}

    return loadCached();
  }

  /// Fetches a specific genre or city page on `radio-tanzania.com`, including all pages.
  Future<List<RadioStation>> fetchPath(String path, {bool force = false}) async {
    if (!force && _genreCache.containsKey(path)) return _genreCache[path]!;
    final first = await _fetchPageRaw('$baseUrl/$path');
    final pages = <List<RadioStation>>[first.stations];
    if (first.maxPage > 1) {
      final rest = await Future.wait([
        for (var p = 2; p <= first.maxPage; p++)
          _fetchPage('$baseUrl/$path?page=$p').catchError((_) => const <RadioStation>[]),
      ]);
      pages.addAll(rest);
    }
    final merged = _dedupe(pages);
    if (merged.isNotEmpty) _genreCache[path] = merged;
    return merged;
  }

  static const _maxPagesCap = 20;
  static final _pageLinkRe = RegExp(r'[?&]page=(\d+)', caseSensitive: false);

  /// Discovers the highest page number linked in a `radio-tanzania.com` HTML page.
  static int parseMaxPage(String html) {
    var maxPage = 1;
    for (final m in _pageLinkRe.allMatches(html)) {
      final n = int.tryParse(m.group(1) ?? '');
      if (n != null && n > maxPage && n <= _maxPagesCap) {
        maxPage = n;
      }
    }
    return maxPage;
  }

  static List<RadioStation> _dedupe(List<List<RadioStation>> pages) {
    final seen = <String>{};
    final merged = <RadioStation>[];
    for (final list in pages) {
      for (final s in list) {
        final key = s.id.isNotEmpty ? s.id : s.streamUrl;
        if (seen.add(key)) merged.add(s);
      }
    }
    return merged;
  }

  Future<({List<RadioStation> stations, int maxPage})> _fetchPageRaw(String url) async {
    final res = await _http.get(Uri.parse(url), headers: _headers).timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return (stations: const <RadioStation>[], maxPage: 1);
    }
    return (
      stations: parseStationsHtml(res.body),
      maxPage: parseMaxPage(res.body),
    );
  }

  Future<List<RadioStation>> _fetchPage(String url) async => (await _fetchPageRaw(url)).stations;

  static final _cardArtRe = RegExp(r'<div\s+class="scard-art"([\s\S]*?)>', caseSensitive: false);
  static final _attrCache = <String, RegExp>{};

  static String _attr(String block, String name) {
    final re = _attrCache.putIfAbsent(name, () => RegExp('data-$name="([^"]*)"', caseSensitive: false));
    final raw = re.firstMatch(block)?.group(1) ?? '';
    return _decodeHtml(raw).trim();
  }

  /// Parses `.scard-art` elements directly from `radio-tanzania.com` HTML.
  static List<RadioStation> parseStationsHtml(String html) {
    final out = <RadioStation>[];
    final seen = <String>{};
    for (final match in _cardArtRe.allMatches(html)) {
      final block = match.group(1) ?? '';
      final stream = _attr(block, 'stream-url');
      final title = _attr(block, 'title');
      if (stream.isEmpty || title.isEmpty) continue;
      final id = _attr(block, 'id');
      final key = id.isNotEmpty ? id : stream;
      if (!seen.add(key)) continue;
      out.add(
        RadioStation.fromMeta(
          id: key,
          name: title,
          streamUrl: stream,
          logoUrl: _attr(block, 'logo'),
          meta: _attr(block, 'meta'),
          pageUrl: _attr(block, 'href'),
        ),
      );
    }
    return out;
  }

  static String _decodeHtml(String input) {
    if (!input.contains('&')) return input;
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&middot;', '·')
        .replaceAll('&nbsp;', ' ');
  }

  /// Curated top Tanzanian stations from `radio-tanzania.com` for instant first paint.
  static final List<RadioStation> builtInStations = [
    RadioStation.fromMeta(
      id: '35938',
      name: 'Clouds FM',
      streamUrl: 'http://eu6.fastcast4u.com:5306/;',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/clouds-fm.webp?v=1793381956',
      meta: 'Dar es Salaam · 88.5 FM',
      pageUrl: 'https://radio-tanzania.com/311-clouds-fm.html',
    ),
    RadioStation.fromMeta(
      id: '36062',
      name: 'Radio Free Africa',
      streamUrl: 'https://s3.radio.co/s8df0149e0/listen',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/radio-free-africa.webp?v=1793382418',
      meta: 'Dar es Salaam · 89.3 FM',
      pageUrl: 'https://radio-tanzania.com/566-radio-free-africa.html',
    ),
    RadioStation.fromMeta(
      id: '35936',
      name: 'East Africa Radio',
      streamUrl: 'https://eatv.radioca.st/stream',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/east-africa-radio.webp?v=1793381901',
      meta: 'Dar es Salaam · 88.1 FM',
      pageUrl: 'https://radio-tanzania.com/307-east-africa-radio.html',
    ),
    RadioStation.fromMeta(
      id: '35953',
      name: 'Wasafi FM',
      streamUrl: 'https://radio.wasafimedia.co.tz/wasafi',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/wasafi-fm.webp?v=1793382152',
      meta: 'Dar es Salaam · 88.9 FM',
      pageUrl: 'https://radio-tanzania.com/336-wasafi-fm.html',
    ),
    RadioStation.fromMeta(
      id: '35943',
      name: 'RadioOne',
      streamUrl: 'https://radioonetanzania.radioca.st/stream',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/radio-one.webp?v=1793381891',
      meta: 'Dar es Salaam · 89.7 FM',
      pageUrl: 'https://radio-tanzania.com/317-radioone.html',
    ),
    RadioStation.fromMeta(
      id: '52385',
      name: 'E-FM Radio',
      streamUrl: 'https://efmradio-atunwadigital.streamguys1.com/efmradio',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/e-fm-radio.webp?v=1793383289',
      meta: 'Dar es Salaam · 93.7 FM',
      pageUrl: 'https://radio-tanzania.com/319-e-fm-radio.html',
    ),
    RadioStation.fromMeta(
      id: '61018',
      name: 'TBC Taifa',
      streamUrl: 'https://a7.asurahosting.com/listen/tbc_taifa/radio.mp3',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/tbc-taifa.webp?v=1793643060',
      meta: 'Dar es Salaam · 94.6 FM',
      pageUrl: 'https://radio-tanzania.com/61018-tbc-taifa.html',
    ),
    RadioStation.fromMeta(
      id: '36020',
      name: 'ZBC Radio',
      streamUrl: 'http://102.214.45.109:8000/stream',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/zbc-radio.webp?v=1793383493',
      meta: 'Zanzibar · 90.5 FM',
      pageUrl: 'https://radio-tanzania.com/478-zbc-radio.html',
    ),
    RadioStation.fromMeta(
      id: '35942',
      name: 'Times FM',
      streamUrl: 'https://stream.zeno.fm/3aorzyvpaymuv',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/timesfm-1.webp?v=1793383270',
      meta: 'Dar es Salaam · 100.5 FM',
      pageUrl: 'https://radio-tanzania.com/316-timesfm.html',
    ),
    RadioStation.fromMeta(
      id: '35956',
      name: 'Kiss FM Tanzania',
      streamUrl: 'https://s3.radio.co/sbe50ddddb/listen',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/kiss-fm-tanzania.webp?v=1793381962',
      meta: 'Dar es Salaam · 98.9 FM',
      pageUrl: 'https://radio-tanzania.com/345-kiss-fm-tanzania.html',
    ),
    RadioStation.fromMeta(
      id: '36037',
      name: 'Bongo FM',
      streamUrl: 'https://a7.asurahosting.com/listen/bongo_fm/radio.mp3',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/tbc-bongo-fm.webp?v=1793382941',
      meta: 'Dar es Salaam · 90.0 FM',
      pageUrl: 'https://radio-tanzania.com/519-bongo-fm.html',
    ),
    RadioStation.fromMeta(
      id: '36065',
      name: 'UFM Radio',
      streamUrl: 'https://stream.zeno.fm/6n5d3a3un0hvv',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/ufm-radio.webp?v=1793384095',
      meta: 'Dar es Salaam · 107.3 FM',
      pageUrl: 'https://radio-tanzania.com/572-ufm-radio.html',
    ),
    RadioStation.fromMeta(
      id: '35959',
      name: 'TFF Radio',
      streamUrl: 'https://edge.mixlr.com/channel/ofrkn',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/tff-radio.webp?v=1791194402',
      meta: 'Dar es Salaam',
      pageUrl: 'https://radio-tanzania.com/351-tff-radio.html',
    ),
    RadioStation.fromMeta(
      id: '35955',
      name: 'Jembe FM',
      streamUrl: 'https://cast3.asurahosting.com/proxy/jembemed/stream',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/jembe-fm.webp?v=1791194402',
      meta: 'Mwanza · 93.7 FM',
      pageUrl: 'https://radio-tanzania.com/344-jembe-fm.html',
    ),
    RadioStation.fromMeta(
      id: '36066',
      name: 'Radio Safina FM',
      streamUrl: 'https://s9.myradiostream.com:46284/;',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/radio-safina.webp?v=1793384153',
      meta: 'Arusha · 92.5 FM',
      pageUrl: 'https://radio-tanzania.com/573-radio-safina.html',
    ),
    RadioStation.fromMeta(
      id: '35935',
      name: 'Radio Maria Tanzania',
      streamUrl: 'https://dreamsiteradiocp2.com/proxy/rmtanzania2?mp=/stream',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/radio-maria.webp?v=1793643002',
      meta: 'Dar es Salaam · 89.1 FM',
      pageUrl: 'https://radio-tanzania.com/306-radio-maria.html',
    ),
    RadioStation.fromMeta(
      id: '52395',
      name: 'Capital Radio',
      streamUrl: 'https://capitalradio.radioca.st/stream',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/capital-radio.webp?v=1796209013',
      meta: 'Dar es Salaam · 101.3 FM',
      pageUrl: 'https://radio-tanzania.com/570-capital-radio.html',
    ),
    RadioStation.fromMeta(
      id: '61022',
      name: 'Sibuka FM',
      streamUrl: 'https://cast1.my-control-panel.com/proxy/sibukafm/sibuka',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/sibuka-fm-945-fm.webp?v=1793808826',
      meta: 'Dar es Salaam · 94.5 FM',
      pageUrl: 'https://radio-tanzania.com/61022-sibuka-fm-945-fm.html',
    ),
    RadioStation.fromMeta(
      id: '36016',
      name: 'Jambo FM',
      streamUrl: 'https://cast3.asurahosting.com/proxy/jambocom/stream',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/jambo-fm.webp?v=1793382195',
      meta: 'Shinyanga · 92.7 FM',
      pageUrl: 'https://radio-tanzania.com/468-jambo-fm.html',
    ),
    RadioStation.fromMeta(
      id: '35965',
      name: 'Banana FM',
      streamUrl: 'https://bananafm.radioca.st/stream',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/banana-fm.webp?v=1791194402',
      meta: 'Moshi · 98.7 FM',
      pageUrl: 'https://radio-tanzania.com/362-banana-fm.html',
    ),
    RadioStation.fromMeta(
      id: '36067',
      name: 'Radio Mwangaza',
      streamUrl: 'https://stream-153.zeno.fm/qgcx35clpmdvv',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/radio-mwangaza.webp?v=1791194402',
      meta: 'Dodoma · 90.8 FM',
      pageUrl: 'https://radio-tanzania.com/574-radio-mwangaza.html',
    ),
    RadioStation.fromMeta(
      id: '61014',
      name: 'Mega FM',
      streamUrl: 'https://stream.zeno.fm/dr0goum2tnjuv',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/mega-fm.webp?v=1791194402',
      meta: 'Arusha · 92.9 FM',
      pageUrl: 'https://radio-tanzania.com/61014-mega-fm.html',
    ),
    RadioStation.fromMeta(
      id: '35944',
      name: 'Morning Star Radio',
      streamUrl: 'https://stream.zeno.fm/cumarh23pvduv',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/morning-star-radio.webp?v=1793382397',
      meta: 'Dar es Salaam · 105.3 FM',
      pageUrl: 'https://radio-tanzania.com/318-morning-star-radio.html',
    ),
    RadioStation.fromMeta(
      id: '35937',
      name: 'Radio Kwizera FM',
      streamUrl: 'https://uk4-vn.mixstream.net/:8052/;listen.mp3',
      logoUrl: 'https://cdn.radoxo.com/images/tanzania/radio-kwizera.webp?v=1793808862',
      meta: 'Ngara · 97.7 FM',
      pageUrl: 'https://radio-tanzania.com/308-radio-kwizera.html',
    ),
  ];
}
