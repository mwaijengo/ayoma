import 'dart:convert';

import 'package:http/http.dart' as http;

enum MatchState { live, upcoming, finished }

class LeagueSpec {
  const LeagueSpec(
    this.slug,
    this.name,
    this.priority, {
    this.shortName,
    this.logoUrl = '',
    this.hasStandings = true,
  });

  final String slug;
  final String name;
  final int priority;
  final String? shortName;
  final String logoUrl;
  final bool hasStandings;

  String get displayShort => shortName ?? name;
}

class TeamInfo {
  const TeamInfo({
    required this.id,
    required this.name,
    required this.shortName,
    required this.abbreviation,
    required this.logoUrl,
    this.colorHex = '',
    this.record = '',
    this.form = '',
  });

  final String id;
  final String name;
  final String shortName;
  final String abbreviation;
  final String logoUrl;
  final String colorHex;
  final String record;
  final String form;

  String get effectiveLogoUrl {
    if (logoUrl.isNotEmpty && !logoUrl.contains('default-team-logo')) return logoUrl;
    if (id.isNotEmpty && RegExp(r'^\d+$').hasMatch(id)) {
      return 'https://a.espncdn.com/i/teamlogos/soccer/500/$id.png';
    }
    return '';
  }
}

enum MatchEventKind { goal, penalty, ownGoal, yellowCard, redCard, sub, info }

class MatchEventItem {
  const MatchEventItem({
    required this.minute,
    required this.kind,
    required this.playerName,
    required this.teamId,
    this.assistName = '',
    this.text = '',
  });

  final String minute;
  final MatchEventKind kind;
  final String playerName;
  final String teamId;
  final String assistName;
  final String text;
}

class FootballMatch {
  const FootballMatch({
    required this.id,
    required this.leagueSlug,
    required this.leagueName,
    required this.leagueLogo,
    required this.leaguePriority,
    required this.startTime,
    required this.state,
    required this.statusDetail,
    required this.displayClock,
    required this.home,
    required this.away,
    this.homeScore,
    this.awayScore,
    this.venue = '',
    this.headline = '',
    this.goals = const [],
    this.homeRedCards = 0,
    this.awayRedCards = 0,
  });

  final String id;
  final String leagueSlug;
  final String leagueName;
  final String leagueLogo;
  final int leaguePriority;
  final DateTime startTime;
  final MatchState state;
  final String statusDetail;
  final String displayClock;
  final TeamInfo home;
  final TeamInfo away;
  final int? homeScore;
  final int? awayScore;
  final String venue;
  final String headline;
  final List<MatchEventItem> goals;
  final int homeRedCards;
  final int awayRedCards;

  bool get isLive => state == MatchState.live;
  bool get isFinished => state == MatchState.finished;
  bool get isUpcoming => state == MatchState.upcoming;

  bool get isHalfTime => statusDetail.toUpperCase() == 'HT';

  String get liveBadgeText {
    if (isHalfTime) return 'HT';
    if (displayClock.isNotEmpty && displayClock != "0'") return displayClock;
    return statusDetail.isNotEmpty ? statusDetail : 'LIVE';
  }
}

class MatchStat {
  const MatchStat({
    required this.label,
    required this.homeValue,
    required this.awayValue,
  });

  final String label;
  final String homeValue;
  final String awayValue;
}

class LineupPlayer {
  const LineupPlayer({
    required this.name,
    required this.jersey,
    required this.position,
    required this.starter,
  });

  final String name;
  final String jersey;
  final String position;
  final bool starter;
}

class StandingRow {
  const StandingRow({
    required this.rank,
    required this.teamId,
    required this.teamName,
    required this.teamLogo,
    required this.played,
    required this.won,
    required this.drawn,
    required this.lost,
    required this.goalDiff,
    required this.points,
    this.abbreviation = '',
    this.colorHex = '',
    this.noteColorHex = '',
    this.noteDescription = '',
  });

  final int rank;
  final String teamId;
  final String teamName;
  final String teamLogo;
  final int played;
  final int won;
  final int drawn;
  final int lost;
  final String goalDiff;
  final int points;
  final String abbreviation;
  final String colorHex;
  final String noteColorHex;
  final String noteDescription;

  TeamInfo get asTeamInfo => TeamInfo(
    id: teamId,
    name: teamName,
    shortName: teamName,
    abbreviation: abbreviation.isNotEmpty ? abbreviation : RatibaService.initialsOf(teamName),
    logoUrl: teamLogo,
    colorHex: colorHex,
  );
}

class StandingGroup {
  const StandingGroup({
    required this.name,
    required this.rows,
  });

  final String name;
  final List<StandingRow> rows;
}

class LiveFeedEvent {
  const LiveFeedEvent({
    required this.match,
    required this.event,
    required this.minuteValue,
  });

  final FootballMatch match;
  final MatchEventItem event;
  final int minuteValue;
}

class MatchDetail {
  const MatchDetail({
    this.events = const [],
    this.stats = const [],
    this.homeStarters = const [],
    this.homeSubs = const [],
    this.awayStarters = const [],
    this.awaySubs = const [],
    this.standingGroups = const [],
    this.venue = '',
    this.attendance = 0,
  });

  final List<MatchEventItem> events;
  final List<MatchStat> stats;
  final List<LineupPlayer> homeStarters;
  final List<LineupPlayer> homeSubs;
  final List<LineupPlayer> awayStarters;
  final List<LineupPlayer> awaySubs;
  final List<StandingGroup> standingGroups;
  final String venue;
  final int attendance;

  List<StandingRow> get standings => [for (final g in standingGroups) ...g.rows];
}

class LeagueGroup {
  const LeagueGroup({
    required this.slug,
    required this.name,
    required this.logoUrl,
    required this.priority,
    required this.matches,
  });

  final String slug;
  final String name;
  final String logoUrl;
  final int priority;
  final List<FootballMatch> matches;

  int get liveCount => matches.where((m) => m.isLive).length;
}

/// Fetches real-time football fixtures, live scores, official team crests,
/// match statistics, lineups, and standings from ESPN's public soccer endpoints.
class RatibaService {
  RatibaService({http.Client? client}) : _http = client ?? http.Client();

  static final RatibaService instance = RatibaService();

  static const _base = 'https://site.api.espn.com/apis/site/v2/sports/soccer';
  static const _standingsBase = 'https://site.web.api.espn.com/apis/v2/sports/soccer';
  static const _timeout = Duration(seconds: 12);
  static const _cacheTtl = Duration(seconds: 25);

  static const List<LeagueSpec> priorityLeagues = [
    LeagueSpec(
      'caf.champions',
      'CAF Champions League',
      1,
      shortName: 'CAF CL',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/2391.png',
    ),
    LeagueSpec('caf.confed', 'CAF Confederation Cup', 2, shortName: 'CAF CC'),
    LeagueSpec(
      'caf.nations',
      'Africa Cup of Nations',
      3,
      shortName: 'AFCON',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/76.png',
    ),
    LeagueSpec(
      'uefa.champions',
      'UEFA Champions League',
      4,
      shortName: 'UCL',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/2.png',
    ),
    LeagueSpec(
      'eng.1',
      'English Premier League',
      5,
      shortName: 'Premier League',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/23.png',
    ),
    LeagueSpec(
      'esp.1',
      'Spanish La Liga',
      6,
      shortName: 'La Liga',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/15.png',
    ),
    LeagueSpec(
      'ita.1',
      'Italian Serie A',
      7,
      shortName: 'Serie A',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/12.png',
    ),
    LeagueSpec(
      'ger.1',
      'German Bundesliga',
      8,
      shortName: 'Bundesliga',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/10.png',
    ),
    LeagueSpec(
      'fra.1',
      'French Ligue 1',
      9,
      shortName: 'Ligue 1',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/9.png',
    ),
    LeagueSpec(
      'uefa.europa',
      'UEFA Europa League',
      10,
      shortName: 'Europa',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/2310.png',
    ),
    LeagueSpec('uefa.europa.conf', 'UEFA Conference League', 11, shortName: 'Conference'),
    LeagueSpec('eng.fa', 'English FA Cup', 12, shortName: 'FA Cup', hasStandings: false),
    LeagueSpec('eng.league_cup', 'Carabao Cup', 13, shortName: 'Carabao', hasStandings: false),
    LeagueSpec('rsa.1', 'South African Premiership', 14, shortName: 'PSL'),
    LeagueSpec('ken.1', 'Kenyan Premier League', 15, shortName: 'Kenya PL'),
    LeagueSpec('uga.1', 'Ugandan Premier League', 16, shortName: 'Uganda PL'),
    LeagueSpec(
      'ksa.1',
      'Saudi Pro League',
      17,
      shortName: 'Saudi PL',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/2488.png',
    ),
    LeagueSpec(
      'eng.2',
      'EFL Championship',
      18,
      shortName: 'Championship',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/24.png',
    ),
    LeagueSpec(
      'ned.1',
      'Dutch Eredivisie',
      19,
      shortName: 'Eredivisie',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/11.png',
    ),
    LeagueSpec(
      'por.1',
      'Portuguese Primeira Liga',
      20,
      shortName: 'Liga Portugal',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/14.png',
    ),
    LeagueSpec(
      'tur.1',
      'Turkish Super Lig',
      21,
      shortName: 'Super Lig',
      logoUrl: 'https://a.espncdn.com/i/leaguelogos/soccer/500/18.png',
    ),
    LeagueSpec('fifa.worldq.caf', 'CAF World Cup Qualifiers', 22, shortName: 'CAF WCQ'),
  ];

  static List<LeagueSpec> get standingsLeagues =>
      priorityLeagues.where((l) => l.hasStandings).toList(growable: false);

  static LeagueSpec? specForSlug(String slug) {
    for (final spec in priorityLeagues) {
      if (spec.slug == slug) return spec;
    }
    return null;
  }

  final http.Client _http;
  final Map<String, ({DateTime at, List<FootballMatch> matches})> _dayCache = {};
  final Map<String, ({DateTime at, List<StandingGroup> groups})> _standingsCache = {};

  static String formatApiDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  List<FootballMatch>? cachedForDate(DateTime date) => _dayCache[formatApiDate(date)]?.matches;

  /// Fetches all fixtures and live scores for [date].
  Future<List<FootballMatch>> fetchMatchesForDate(
    DateTime date, {
    bool force = false,
  }) async {
    final key = formatApiDate(date);
    final cached = _dayCache[key];
    if (!force && cached != null && DateTime.now().difference(cached.at) < _cacheTtl) {
      return cached.matches;
    }

    final byId = <String, FootballMatch>{};

    // Fetch curated priority leagues + the global `all` scoreboard in parallel.
    final futures = <Future<List<FootballMatch>>>[
      for (final spec in priorityLeagues)
        _fetchLeagueScoreboard(spec, key).catchError((_) => const <FootballMatch>[]),
      _fetchGlobalScoreboard(key).catchError((_) => const <FootballMatch>[]),
    ];

    final results = await Future.wait(futures);
    for (var i = 0; i < results.length; i++) {
      final isGlobal = i == results.length - 1;
      for (final match in results[i]) {
        if (!isGlobal) {
          byId[match.id] = match;
        } else {
          byId.putIfAbsent(match.id, () => match);
        }
      }
    }

    final list = byId.values.toList()..sort(_compareMatches);
    if (list.isNotEmpty || cached == null) {
      _dayCache[key] = (at: DateTime.now(), matches: list);
    }
    return list;
  }

  Future<List<FootballMatch>> _fetchLeagueScoreboard(LeagueSpec spec, String dateKey) async {
    final url = Uri.parse('$_base/${spec.slug}/scoreboard?dates=$dateKey&limit=100');
    final res = await _http.get(url).timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) return const [];
    final json = jsonDecode(res.body);
    if (json is! Map<String, dynamic>) return const [];
    return parseScoreboardJson(json, spec: spec);
  }

  Future<List<FootballMatch>> _fetchGlobalScoreboard(String dateKey) async {
    final url = Uri.parse('$_base/all/scoreboard?dates=$dateKey&limit=200');
    final res = await _http.get(url).timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) return const [];
    final json = jsonDecode(res.body);
    if (json is! Map<String, dynamic>) return const [];
    return parseScoreboardJson(json);
  }

  /// Parses an ESPN scoreboard JSON payload into [FootballMatch] objects.
  static List<FootballMatch> parseScoreboardJson(
    Map<String, dynamic> json, {
    LeagueSpec? spec,
  }) {
    final leagues = (json['leagues'] as List?) ?? const [];
    final leagueObj = leagues.isNotEmpty && leagues.first is Map
        ? (leagues.first as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final leagueLogos = (leagueObj['logos'] as List?) ?? const [];
    final rawDefaultLogo = leagueLogos.isNotEmpty && leagueLogos.first is Map
        ? '${(leagueLogos.first as Map)['href'] ?? ''}'
        : '';
    final defaultLogo = rawDefaultLogo.contains('default-team-logo')
        ? (spec?.logoUrl ?? '')
        : (rawDefaultLogo.isNotEmpty ? rawDefaultLogo : (spec?.logoUrl ?? ''));
    final defaultLeagueName = spec?.name ?? '${leagueObj['name'] ?? ''}';
    final defaultSlug = spec?.slug ?? '${leagueObj['slug'] ?? 'all'}';
    final defaultPriority = spec?.priority ?? 60;

    final events = (json['events'] as List?) ?? const [];
    final out = <FootballMatch>[];

    for (final raw in events) {
      if (raw is! Map) continue;
      final event = raw.cast<String, dynamic>();
      final comps = (event['competitions'] as List?) ?? const [];
      if (comps.isEmpty || comps.first is! Map) continue;
      final comp = (comps.first as Map).cast<String, dynamic>();
      final competitors = (comp['competitors'] as List?) ?? const [];
      if (competitors.length < 2) continue;

      Map<String, dynamic>? homeRaw;
      Map<String, dynamic>? awayRaw;
      for (final c in competitors) {
        if (c is! Map) continue;
        final m = c.cast<String, dynamic>();
        if (m['homeAway'] == 'home') {
          homeRaw = m;
        } else if (m['homeAway'] == 'away') {
          awayRaw = m;
        }
      }
      homeRaw ??= (competitors[0] as Map).cast<String, dynamic>();
      awayRaw ??= (competitors[1] as Map).cast<String, dynamic>();

      final home = _parseTeam(homeRaw);
      final away = _parseTeam(awayRaw);
      final status = (comp['status'] as Map?)?.cast<String, dynamic>() ??
          (event['status'] as Map?)?.cast<String, dynamic>() ??
          const {};
      final statusType = (status['type'] as Map?)?.cast<String, dynamic>() ?? const {};
      final rawState = '${statusType['state'] ?? 'pre'}'.toLowerCase();
      final state = switch (rawState) {
        'in' => MatchState.live,
        'post' => MatchState.finished,
        _ => MatchState.upcoming,
      };
      final detail = '${statusType['shortDetail'] ?? statusType['detail'] ?? ''}'.trim();
      final clock = '${status['displayClock'] ?? ''}'.trim();

      final startDateStr = '${comp['startDate'] ?? comp['date'] ?? event['date'] ?? ''}';
      final startTime = DateTime.tryParse(startDateStr)?.toLocal() ?? DateTime.now();

      final homeScore = state == MatchState.upcoming
          ? null
          : int.tryParse('${homeRaw['score'] ?? ''}');
      final awayScore = state == MatchState.upcoming
          ? null
          : int.tryParse('${awayRaw['score'] ?? ''}');

      final venueObj = (comp['venue'] as Map?)?.cast<String, dynamic>() ?? const {};
      final venueName = '${venueObj['fullName'] ?? venueObj['displayName'] ?? ''}'.trim();

      final headlines = (comp['headlines'] as List?) ?? const [];
      final headline = headlines.isNotEmpty && headlines.first is Map
          ? '${(headlines.first as Map)['shortLinkText'] ?? (headlines.first as Map)['description'] ?? ''}'
              .trim()
          : '';

      // Parse goals & red cards from competition `details`.
      final goals = <MatchEventItem>[];
      var homeReds = 0;
      var awayReds = 0;
      final details = (comp['details'] as List?) ?? const [];
      for (final d in details) {
        if (d is! Map) continue;
        final dm = d.cast<String, dynamic>();
        final dTeamId = '${(dm['team'] as Map?)?['id'] ?? ''}';
        final clockVal = '${(dm['clock'] as Map?)?['displayValue'] ?? ''}'.trim();
        final athletes = (dm['athletesInvolved'] as List?) ?? const [];
        final player = athletes.isNotEmpty && athletes.first is Map
            ? '${(athletes.first as Map)['shortName'] ?? (athletes.first as Map)['displayName'] ?? ''}'
                .trim()
            : '';
        if (dm['redCard'] == true) {
          if (dTeamId == home.id) homeReds++;
          if (dTeamId == away.id) awayReds++;
        }
        if (dm['scoringPlay'] == true) {
          final isOwn = dm['ownGoal'] == true;
          final isPen = dm['penaltyKick'] == true;
          goals.add(
            MatchEventItem(
              minute: clockVal,
              kind: isOwn
                  ? MatchEventKind.ownGoal
                  : isPen
                  ? MatchEventKind.penalty
                  : MatchEventKind.goal,
              playerName: player,
              teamId: dTeamId,
            ),
          );
        }
      }

      // Derive league name & slug when coming from `/all/scoreboard`.
      var resolvedLeagueName = defaultLeagueName;
      var resolvedSlug = defaultSlug;
      if (resolvedLeagueName.isEmpty) {
        final altNote = '${comp['altGameNote'] ?? ''}'.trim();
        final seasonSlug = '${(event['season'] as Map?)?['slug'] ?? ''}'.trim();
        resolvedLeagueName = altNote.isNotEmpty ? altNote : _humanizeSeasonSlug(seasonSlug);
      }
      if (resolvedSlug == 'all') {
        final links = (event['links'] as List?) ?? const [];
        for (final l in links) {
          if (l is! Map) continue;
          final href = '${l['href'] ?? ''}';
          final m = RegExp(r'/league/([a-z0-9._-]+)').firstMatch(href);
          if (m != null) {
            resolvedSlug = m.group(1)!;
            break;
          }
        }
      }

      out.add(
        FootballMatch(
          id: '${event['id'] ?? comp['id'] ?? ''}',
          leagueSlug: resolvedSlug,
          leagueName: resolvedLeagueName.isEmpty ? 'Mechi za Kimataifa' : resolvedLeagueName,
          leagueLogo: defaultLogo,
          leaguePriority: defaultPriority,
          startTime: startTime,
          state: state,
          statusDetail: detail,
          displayClock: clock,
          home: home,
          away: away,
          homeScore: homeScore,
          awayScore: awayScore,
          venue: venueName,
          headline: headline,
          goals: goals,
          homeRedCards: homeReds,
          awayRedCards: awayReds,
        ),
      );
    }

    return out;
  }

  static TeamInfo _parseTeam(Map<String, dynamic> comp) {
    final team = (comp['team'] as Map?)?.cast<String, dynamic>() ?? const {};
    final id = '${team['id'] ?? comp['id'] ?? ''}';
    final name = '${team['displayName'] ?? team['name'] ?? ''}'.trim();
    final shortName = '${team['shortDisplayName'] ?? name}'.trim();
    final abbr = '${team['abbreviation'] ?? ''}'.trim();
    var logo = '${team['logo'] ?? ''}'.trim();
    if (logo.isEmpty) {
      final logos = (team['logos'] as List?) ?? const [];
      if (logos.isNotEmpty && logos.first is Map) {
        logo = '${(logos.first as Map)['href'] ?? ''}'.trim();
      }
    }
    final records = (comp['records'] as List?) ?? const [];
    final record = records.isNotEmpty && records.first is Map
        ? '${(records.first as Map)['summary'] ?? ''}'.trim()
        : '';
    return TeamInfo(
      id: id,
      name: name,
      shortName: shortName,
      abbreviation: abbr.isNotEmpty ? abbr : _initials(shortName),
      logoUrl: logo,
      colorHex: '${team['color'] ?? ''}'.trim(),
      record: record,
      form: '${comp['form'] ?? ''}'.trim(),
    );
  }

  static String initialsOf(String name) => _initials(name);

  static String _initials(String name) {
    final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return 'FC';
    if (words.length == 1) {
      return words.first.substring(0, words.first.length.clamp(0, 3)).toUpperCase();
    }
    return words.take(3).map((w) => w[0].toUpperCase()).join();
  }

  static String _humanizeSeasonSlug(String slug) {
    if (slug.isEmpty) return 'Mechi Nyingine';
    final cleaned = slug
        .replaceFirst(RegExp(r'^\d{4}(-\d{2})?-'), '')
        .replaceAll('-', ' ')
        .trim();
    if (cleaned.isEmpty) return 'Mechi Nyingine';
    return cleaned
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static int _compareMatches(FootballMatch a, FootballMatch b) {
    if (a.leaguePriority != b.leaguePriority) {
      return a.leaguePriority.compareTo(b.leaguePriority);
    }
    if (a.state != b.state) {
      return a.state.index.compareTo(b.state.index);
    }
    return a.startTime.compareTo(b.startTime);
  }

  /// Groups matches by league, lifting leagues with live games first within priority.
  static List<LeagueGroup> groupByLeague(List<FootballMatch> matches) {
    final map = <String, List<FootballMatch>>{};
    final meta = <String, ({String name, String logo, int priority})>{};
    for (final m in matches) {
      final key = m.leagueSlug != 'all' ? m.leagueSlug : m.leagueName;
      map.putIfAbsent(key, () => []).add(m);
      final existing = meta[key];
      if (existing == null || (existing.logo.isEmpty && m.leagueLogo.isNotEmpty)) {
        meta[key] = (name: m.leagueName, logo: m.leagueLogo, priority: m.leaguePriority);
      }
    }

    final groups = [
      for (final entry in map.entries)
        LeagueGroup(
          slug: entry.key,
          name: meta[entry.key]!.name,
          logoUrl: meta[entry.key]!.logo,
          priority: meta[entry.key]!.priority,
          matches: entry.value,
        ),
    ];

    groups.sort((a, b) {
      final aLive = a.liveCount > 0 ? 0 : 1;
      final bLive = b.liveCount > 0 ? 0 : 1;
      if (aLive != bLive) return aLive.compareTo(bLive);
      if (a.priority != b.priority) return a.priority.compareTo(b.priority);
      return a.name.compareTo(b.name);
    });
    return groups;
  }

  /// Fetches full match detail (timeline, statistics, lineups, standings).
  Future<MatchDetail> fetchMatchDetail(FootballMatch match) async {
    final slug = match.leagueSlug.isEmpty ? 'all' : match.leagueSlug;
    final url = Uri.parse('$_base/$slug/summary?event=${match.id}');
    final res = await _http.get(url).timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return const MatchDetail();
    }
    final raw = jsonDecode(res.body);
    if (raw is! Map<String, dynamic>) return const MatchDetail();
    return _parseMatchDetail(raw, match);
  }

  MatchDetail _parseMatchDetail(Map<String, dynamic> j, FootballMatch match) {
    // 1. Key events (goals, cards, subs, etc.)
    final events = <MatchEventItem>[];
    final keyEvents = (j['keyEvents'] as List?) ?? const [];
    for (final raw in keyEvents) {
      if (raw is! Map) continue;
      final e = raw.cast<String, dynamic>();
      final typeObj = (e['type'] as Map?)?.cast<String, dynamic>() ?? const {};
      final typeStr = '${typeObj['type'] ?? ''}'.toLowerCase();
      final typeText = '${typeObj['text'] ?? ''}'.toLowerCase();
      final minute = '${(e['clock'] as Map?)?['displayValue'] ?? ''}'.trim();
      final teamId = '${(e['team'] as Map?)?['id'] ?? ''}';
      final participants = (e['participants'] as List?) ?? const [];
      String participantAt(int idx) {
        if (idx >= participants.length || participants[idx] is! Map) return '';
        final p = (participants[idx] as Map)['athlete'];
        if (p is! Map) return '';
        return '${p['displayName'] ?? p['shortName'] ?? ''}'.trim();
      }

      MatchEventKind kind;
      if (e['scoringPlay'] == true || typeStr.contains('goal')) {
        if (typeStr.contains('own') || typeText.contains('own goal')) {
          kind = MatchEventKind.ownGoal;
        } else if (typeStr.contains('penalty') || typeText.contains('penalty')) {
          kind = MatchEventKind.penalty;
        } else {
          kind = MatchEventKind.goal;
        }
      } else if (typeStr.contains('red') || typeText.contains('red card')) {
        kind = MatchEventKind.redCard;
      } else if (typeStr.contains('yellow') || typeText.contains('yellow card')) {
        kind = MatchEventKind.yellowCard;
      } else if (typeStr.contains('sub') || typeText.contains('substitution')) {
        kind = MatchEventKind.sub;
      } else {
        kind = MatchEventKind.info;
      }

      final shortText = '${e['shortText'] ?? ''}'.trim();
      final fullText = '${e['text'] ?? ''}'.trim();
      final player = participantAt(0);
      final assist = participantAt(1);
      if (minute.isEmpty && kind == MatchEventKind.info && shortText.isEmpty && fullText.isEmpty) {
        continue;
      }
      events.add(
        MatchEventItem(
          minute: minute,
          kind: kind,
          playerName: player.isNotEmpty ? player : shortText,
          assistName: assist,
          teamId: teamId,
          text: fullText.isNotEmpty ? fullText : shortText,
        ),
      );
    }

    // 2. Boxscore team statistics
    final stats = <MatchStat>[];
    final boxTeams = ((j['boxscore'] as Map?)?['teams'] as List?) ?? const [];
    if (boxTeams.length >= 2 && boxTeams[0] is Map && boxTeams[1] is Map) {
      Map<String, dynamic> t0 = (boxTeams[0] as Map).cast<String, dynamic>();
      Map<String, dynamic> t1 = (boxTeams[1] as Map).cast<String, dynamic>();
      // Align home vs away with match.home.id
      if ('${(t1['team'] as Map?)?['id'] ?? ''}' == match.home.id) {
        final tmp = t0;
        t0 = t1;
        t1 = tmp;
      }
      final s0 = (t0['statistics'] as List?) ?? const [];
      final s1 = (t1['statistics'] as List?) ?? const [];
      final awayByName = <String, String>{};
      for (final item in s1) {
        if (item is! Map) continue;
        awayByName['${item['name'] ?? item['label'] ?? ''}'] = '${item['displayValue'] ?? '0'}';
      }
      const statOrder = <String, String>{
        'possessionPct': 'Umiliki wa Mpira (%)',
        'totalShots': 'Mashuti Yote',
        'shotsOnTarget': 'Mashuti Lengwa',
        'wonCorners': 'Kona',
        'foulsCommitted': 'Faulo',
        'offsides': 'Ofaidi',
        'saves': 'Kuokoa Kipa',
        'yellowCards': 'Kadi za Njano',
        'redCards': 'Kadi Nyekundu',
      };
      final added = <String>{};
      for (final entry in statOrder.entries) {
        for (final item in s0) {
          if (item is! Map) continue;
          final key = '${item['name'] ?? ''}';
          if (key != entry.key) continue;
          added.add(key);
          stats.add(
            MatchStat(
              label: entry.value,
              homeValue: '${item['displayValue'] ?? '0'}',
              awayValue: awayByName[key] ?? '0',
            ),
          );
        }
      }
      for (final item in s0) {
        if (item is! Map) continue;
        final key = '${item['name'] ?? ''}';
        if (key.isEmpty || added.contains(key)) continue;
        final label = '${item['label'] ?? key}'.trim();
        if (label.isEmpty) continue;
        stats.add(
          MatchStat(
            label: label,
            homeValue: '${item['displayValue'] ?? '0'}',
            awayValue: awayByName[key] ?? '0',
          ),
        );
      }
    }

    // 3. Rosters / Lineups
    final homeStarters = <LineupPlayer>[];
    final homeSubs = <LineupPlayer>[];
    final awayStarters = <LineupPlayer>[];
    final awaySubs = <LineupPlayer>[];
    final rosters = (j['rosters'] as List?) ?? const [];
    for (final raw in rosters) {
      if (raw is! Map) continue;
      final r = raw.cast<String, dynamic>();
      final isHome = r['homeAway'] == 'home' || '${(r['team'] as Map?)?['id'] ?? ''}' == match.home.id;
      final players = (r['roster'] as List?) ?? const [];
      for (final pRaw in players) {
        if (pRaw is! Map) continue;
        final p = pRaw.cast<String, dynamic>();
        final athlete = (p['athlete'] as Map?)?.cast<String, dynamic>() ?? const {};
        final name = '${athlete['displayName'] ?? athlete['shortName'] ?? ''}'.trim();
        if (name.isEmpty) continue;
        final player = LineupPlayer(
          name: name,
          jersey: '${p['jersey'] ?? ''}'.trim(),
          position: '${(p['position'] as Map?)?['abbreviation'] ?? ''}'.trim(),
          starter: p['starter'] == true,
        );
        if (isHome) {
          (player.starter ? homeStarters : homeSubs).add(player);
        } else {
          (player.starter ? awayStarters : awaySubs).add(player);
        }
      }
    }

    // 4. Standings embedded in summary
    final standingGroups = parseStandingGroups((j['standings'] as Map?)?['groups'] as List?);

    final gameInfo = (j['gameInfo'] as Map?)?.cast<String, dynamic>() ?? const {};
    final venue = '${(gameInfo['venue'] as Map?)?['fullName'] ?? match.venue}'.trim();
    final attendance = (gameInfo['attendance'] as num?)?.toInt() ?? 0;

    return MatchDetail(
      events: events,
      stats: stats,
      homeStarters: homeStarters,
      homeSubs: homeSubs,
      awayStarters: awayStarters,
      awaySubs: awaySubs,
      standingGroups: standingGroups,
      venue: venue,
      attendance: attendance,
    );
  }

  List<StandingGroup>? cachedStandingGroups(String slug) => _standingsCache[slug]?.groups;

  /// Fetches full standings groups (supports both single-table leagues and
  /// multi-group competitions like CAF Champions League / AFCON).
  Future<List<StandingGroup>> fetchLeagueStandingGroups(
    String slug, {
    bool force = false,
  }) async {
    if (slug.isEmpty || slug == 'all') return const [];
    final cached = _standingsCache[slug];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.at) < const Duration(minutes: 10)) {
      return cached.groups;
    }
    try {
      final res = await _http.get(Uri.parse('$_standingsBase/$slug/standings')).timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return const [];
      final raw = jsonDecode(res.body);
      if (raw is! Map<String, dynamic>) return const [];
      final groups = parseStandingGroups(raw['children'] as List?);
      if (groups.isNotEmpty) {
        _standingsCache[slug] = (at: DateTime.now(), groups: groups);
      }
      return groups;
    } catch (_) {
      return const [];
    }
  }

  /// Fetches flattened standings rows for a given ESPN league slug.
  Future<List<StandingRow>> fetchLeagueStandings(String slug, {bool force = false}) async {
    final groups = await fetchLeagueStandingGroups(slug, force: force);
    return [for (final g in groups) ...g.rows];
  }

  /// Parses all standings groups (Group A, B, C... or single league table) with real team logos.
  static List<StandingGroup> parseStandingGroups(List? groups) {
    if (groups == null || groups.isEmpty) return const [];
    final out = <StandingGroup>[];
    for (final g in groups) {
      if (g is! Map) continue;
      final gm = g.cast<String, dynamic>();
      final standings = (gm['standings'] as Map?)?.cast<String, dynamic>();
      final entries = (standings?['entries'] as List?) ?? const [];
      if (entries.isEmpty) continue;
      final rows = <StandingRow>[];
      for (var i = 0; i < entries.length; i++) {
        final raw = entries[i];
        if (raw is! Map) continue;
        final e = raw.cast<String, dynamic>();
        final team = (e['team'] as Map?)?.cast<String, dynamic>() ?? const {};
        final teamId = '${team['id'] ?? ''}';
        final logos = (team['logos'] as List?) ?? const [];
        var logo = '${team['logo'] ?? ''}'.trim();
        if (logo.isEmpty && logos.isNotEmpty && logos.first is Map) {
          logo = '${(logos.first as Map)['href'] ?? ''}'.trim();
        }
        if (logo.contains('default-team-logo')) logo = '';
        if (logo.isEmpty && RegExp(r'^\d+$').hasMatch(teamId)) {
          logo = 'https://a.espncdn.com/i/teamlogos/soccer/500/$teamId.png';
        }
        final statsMap = <String, String>{};
        for (final s in (e['stats'] as List?) ?? const []) {
          if (s is! Map) continue;
          final name = '${s['name'] ?? s['abbreviation'] ?? ''}';
          statsMap[name] = '${s['displayValue'] ?? s['value'] ?? '0'}';
        }
        int numStat(List<String> keys) {
          for (final k in keys) {
            final v = statsMap[k];
            if (v != null) {
              final parsed = int.tryParse(v) ?? double.tryParse(v)?.round();
              if (parsed != null) return parsed;
            }
          }
          return 0;
        }

        final note = (e['note'] as Map?)?.cast<String, dynamic>();
        final rank = numStat(['rank']) > 0 ? numStat(['rank']) : i + 1;
        rows.add(
          StandingRow(
            rank: rank,
            teamId: teamId,
            teamName: '${team['shortDisplayName'] ?? team['displayName'] ?? ''}'.trim(),
            teamLogo: logo,
            played: numStat(['gamesPlayed', 'GP']),
            won: numStat(['wins', 'W']),
            drawn: numStat(['ties', 'D']),
            lost: numStat(['losses', 'L']),
            goalDiff: statsMap['pointDifferential'] ?? statsMap['GD'] ?? '0',
            points: numStat(['points', 'P']),
            abbreviation: '${team['abbreviation'] ?? ''}'.trim(),
            colorHex: '${team['color'] ?? ''}'.trim(),
            noteColorHex: '${note?['color'] ?? ''}'.trim(),
            noteDescription: '${note?['description'] ?? ''}'.trim(),
          ),
        );
      }
      if (rows.isEmpty) continue;
      rows.sort((a, b) => a.rank.compareTo(b.rank));
      final rawName = '${gm['shortName'] ?? gm['name'] ?? standings?['displayName'] ?? ''}'.trim();
      final cleanName = _cleanGroupName(rawName);
      out.add(StandingGroup(name: cleanName, rows: rows));
    }
    return out;
  }

  static String _cleanGroupName(String raw) {
    if (raw.isEmpty) return '';
    final idx = raw.lastIndexOf(' - ');
    if (idx != -1 && idx + 3 < raw.length) {
      return raw.substring(idx + 3).trim();
    }
    return raw;
  }

  static int parseMinuteValue(String minute) {
    final m = RegExp(r'(\d+)').firstMatch(minute);
    if (m == null) return 0;
    final base = int.tryParse(m.group(1)!) ?? 0;
    final plus = RegExp(r'\+(\d+)').firstMatch(minute);
    return base * 10 + (plus != null ? (int.tryParse(plus.group(1)!) ?? 0) : 0);
  }

  /// Builds a unified, reverse-chronological live events feed from matches and
  /// fetched match details (goals, penalties, cards, substitutions).
  static List<LiveFeedEvent> buildLiveEventsFeed(
    List<FootballMatch> matches,
    Map<String, MatchDetail> detailsByMatchId,
  ) {
    final feed = <LiveFeedEvent>[];
    for (final match in matches) {
      final detail = detailsByMatchId[match.id];
      final source = (detail != null && detail.events.isNotEmpty) ? detail.events : match.goals;
      for (final ev in source) {
        if (ev.kind == MatchEventKind.info && ev.playerName.isEmpty) continue;
        feed.add(
          LiveFeedEvent(
            match: match,
            event: ev,
            minuteValue: parseMinuteValue(ev.minute),
          ),
        );
      }
    }
    feed.sort((a, b) {
      final aLive = a.match.isLive ? 0 : 1;
      final bLive = b.match.isLive ? 0 : 1;
      if (aLive != bLive) return aLive.compareTo(bLive);
      if (a.minuteValue != b.minuteValue) return b.minuteValue.compareTo(a.minuteValue);
      return a.match.leaguePriority.compareTo(b.match.leaguePriority);
    });
    return feed;
  }
}
