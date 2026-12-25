import 'dart:convert';

import 'package:ayoma/data/catalog.dart';
import 'package:ayoma/main.dart';
import 'package:ayoma/screens/radio_screen.dart';
import 'package:ayoma/screens/ratiba_screen.dart';
import 'package:ayoma/screens/splash_screen.dart';
import 'package:ayoma/services/radio_service.dart';
import 'package:ayoma/services/ratiba_service.dart';
import 'package:ayoma/state/app_state.dart';
import 'package:ayoma/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpPastSplash(WidgetTester tester) async {
  await tester.pump(SplashGate.duration);
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _switchTab(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pump();
  await _pumpPastSplash(tester);
}

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  test('RadioService parses radio-tanzania.com station cards cleanly', () {
    const sampleHtml = '''
      <div class="scard" data-station-id="35938">
        <div class="scard-art" role="button" tabindex="0" data-act="play"
          data-id="35938"
          data-stream-url="http://eu6.fastcast4u.com:5306/;"
          data-stream-id="15067"
          data-title="Clouds FM"
          data-logo="https://cdn.radoxo.com/images/tanzania/clouds-fm.webp"
          data-meta="Dar es Salaam &middot; 88.5 FM"
          data-href="https://radio-tanzania.com/311-clouds-fm.html">
        </div>
      </div>
      <div class="scard" data-station-id="35953">
        <div class="scard-art"
          data-id="35953"
          data-stream-url="https://radio.wasafimedia.co.tz/wasafi"
          data-title="Wasafi FM &amp; TV"
          data-logo="https://cdn.radoxo.com/images/tanzania/wasafi-fm.webp"
          data-meta="Dar es Salaam · 88.9 FM"
          data-href="https://radio-tanzania.com/336-wasafi-fm.html">
        </div>
      </div>
    ''';

    final stations = RadioService.parseStationsHtml(sampleHtml);
    expect(stations, hasLength(2));
    expect(stations[0].name, 'Clouds FM');
    expect(stations[0].streamUrl, 'http://eu6.fastcast4u.com:5306/;');
    expect(stations[0].city, 'Dar es Salaam');
    expect(stations[0].frequency, '88.5 FM');
    expect(stations[1].name, 'Wasafi FM & TV');
    expect(stations[1].shortFrequency, '88.9 FM');
  });

  test('RadioService dynamically fetches all paginated pages from radio-tanzania.com', () async {
    String pageHtml(int page, List<int> linkedPages) {
      final links = linkedPages.map((p) => '<a href="/stations?page=$p">$p</a>').join();
      return '''
        $links
        <div class="scard-art"
          data-id="id-$page-a"
          data-stream-url="https://stream.example.com/$page/a"
          data-title="Station $page A"
          data-logo="https://cdn.radoxo.com/images/tanzania/s-$page-a.webp"
          data-meta="Dar es Salaam · 9$page.1 FM">
        </div>
        <div class="scard-art"
          data-id="id-$page-b"
          data-stream-url="https://stream.example.com/$page/b"
          data-title="Station $page B"
          data-logo="https://cdn.radoxo.com/images/tanzania/s-$page-b.webp"
          data-meta="Arusha · 9$page.5 FM">
        </div>
      ''';
    }

    final client = MockClient((req) async {
      final p = int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
      if (p <= 6) {
        return http.Response(pageHtml(p, [2, 3, 6]), 200);
      }
      return http.Response('<html></html>', 200);
    });

    final service = RadioService(client: client);
    expect(RadioService.parseMaxPage('<a href="/stations?page=2">2</a><a href="/stations?page=7">7</a>'), 7);
    final all = await service.fetchAll(force: true);
    expect(all, hasLength(12));
    expect(all.first.name, 'Station 1 A');
    expect(all.last.name, 'Station 6 B');
  });

  test('RatibaService parses multi-group standings with real team logos and zone notes', () {
    final groupsJson = jsonDecode('''
    [
      {
        "name": "2026-27 CAF Champions League - Group A",
        "standings": {
          "entries": [
            {
              "team": {
                "id": "8377",
                "shortDisplayName": "Esperance",
                "abbreviation": "EST",
                "logos": [{"href": "https://a.espncdn.com/i/teamlogos/soccer/500/8377.png"}]
              },
              "note": {"color": "#81D6AC", "description": "Knockout Stage"},
              "stats": [
                {"name": "rank", "displayValue": "1"},
                {"name": "gamesPlayed", "displayValue": "4"},
                {"name": "wins", "displayValue": "3"},
                {"name": "ties", "displayValue": "1"},
                {"name": "losses", "displayValue": "0"},
                {"name": "pointDifferential", "displayValue": "+5"},
                {"name": "points", "displayValue": "10"}
              ]
            }
          ]
        }
      },
      {
        "name": "2026-27 CAF Champions League - Group B",
        "standings": {
          "entries": [
            {
              "team": {
                "id": "7085",
                "shortDisplayName": "Orlando Pirates",
                "abbreviation": "ORL"
              },
              "stats": [
                {"name": "rank", "displayValue": "1"},
                {"name": "gamesPlayed", "displayValue": "4"},
                {"name": "wins", "displayValue": "2"},
                {"name": "ties", "displayValue": "2"},
                {"name": "losses", "displayValue": "0"},
                {"name": "pointDifferential", "displayValue": "+3"},
                {"name": "points", "displayValue": "8"}
              ]
            }
          ]
        }
      }
    ]
    ''') as List;

    final groups = RatibaService.parseStandingGroups(groupsJson);
    expect(groups, hasLength(2));
    expect(groups[0].name, 'Group A');
    expect(groups[0].rows.first.teamName, 'Esperance');
    expect(groups[0].rows.first.asTeamInfo.effectiveLogoUrl,
        'https://a.espncdn.com/i/teamlogos/soccer/500/8377.png');
    expect(groups[0].rows.first.noteDescription, 'Knockout Stage');
    expect(groups[1].name, 'Group B');
    expect(groups[1].rows.first.asTeamInfo.effectiveLogoUrl,
        'https://a.espncdn.com/i/teamlogos/soccer/500/7085.png');
  });

  test('RatibaService parses live scoreboard events with official team logos and goals', () {
    final payload = jsonDecode('''
    {
      "leagues": [{
        "name": "English Premier League",
        "slug": "eng.1",
        "logos": [{"href": "https://a.espncdn.com/i/leaguelogos/soccer/500/23.png"}]
      }],
      "events": [{
        "id": "999001",
        "date": "2026-12-19T15:00Z",
        "competitions": [{
          "id": "999001",
          "startDate": "2026-12-19T15:00Z",
          "venue": {"fullName": "Emirates Stadium"},
          "status": {
            "displayClock": "67'",
            "type": {"state": "in", "shortDetail": "67'"}
          },
          "competitors": [
            {
              "id": "359",
              "homeAway": "home",
              "score": "2",
              "form": "WWWDW",
              "team": {
                "id": "359",
                "displayName": "Arsenal",
                "shortDisplayName": "Arsenal",
                "abbreviation": "ARS",
                "logo": "https://a.espncdn.com/i/teamlogos/soccer/500/359.png"
              }
            },
            {
              "id": "363",
              "homeAway": "away",
              "score": "1",
              "form": "WLDDW",
              "team": {
                "id": "363",
                "displayName": "Chelsea",
                "shortDisplayName": "Chelsea",
                "abbreviation": "CHE",
                "logo": ""
              }
            }
          ],
          "details": [
            {
              "scoringPlay": true,
              "clock": {"displayValue": "24'"},
              "team": {"id": "359"},
              "athletesInvolved": [{"shortName": "B. Saka"}]
            }
          ]
        }]
      }]
    }
    ''') as Map<String, dynamic>;

    final matches = RatibaService.parseScoreboardJson(
      payload,
      spec: const LeagueSpec('eng.1', 'English Premier League', 5),
    );
    expect(matches, hasLength(1));
    final m = matches.first;
    expect(m.isLive, isTrue);
    expect(m.liveBadgeText, "67'");
    expect(m.home.shortName, 'Arsenal');
    expect(m.home.effectiveLogoUrl, 'https://a.espncdn.com/i/teamlogos/soccer/500/359.png');
    expect(m.away.effectiveLogoUrl, 'https://a.espncdn.com/i/teamlogos/soccer/500/363.png');
    expect(m.homeScore, 2);
    expect(m.awayScore, 1);
    expect(m.goals, hasLength(1));
    expect(m.goals.first.playerName, 'B. Saka');
  });

  testWidgets('Ratiba and 3-per-row Redio tabs render and persist playback across tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final state = await AppState.load();
    await tester.pumpWidget(AyomaApp(state: state));
    await _pumpPastSplash(tester);

    // Switch to Ratiba tab
    await _switchTab(tester, find.text('Ratiba'));
    expect(find.text('Mechi'), findsOneWidget);
    expect(find.text('Msimamo'), findsOneWidget);
    expect(find.text('Matukio'), findsOneWidget);
    expect(find.text('LEO'), findsOneWidget);
    expect(find.text('JANA'), findsOneWidget);
    expect(find.text('KESHO'), findsOneWidget);

    // Switch to Msimamo (Table) view inside Ratiba — Tanzania PL is first!
    await tester.tap(find.text('Msimamo'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Tanzania PL'), findsOneWidget);
    expect(find.text('CAF CL'), findsOneWidget);
    expect(find.text('Premier League'), findsOneWidget);

    // Switch to Matukio (Live Events) view inside Ratiba
    await tester.tap(find.text('Matukio'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.textContaining('Matukio ya Mechi'), findsOneWidget);

    // Switch to Redio tab (all radios are 100% free, even for unsubscribed users)
    expect(state.isSubscribed, isFalse);
    await _switchTab(tester, find.text('Redio'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('BURE'), findsOneWidget);
    expect(find.text('TANZANIA FM'), findsOneWidget);
    expect(find.text('Clouds FM'), findsOneWidget);
    expect(find.text('Wasafi FM'), findsOneWidget);

    // Verify 3-per-row SliverGrid layout
    final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
    final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);

    // Tap a station -> plays immediately without payment sheet, mini player survives switching tabs
    await tester.tap(find.text('Clouds FM').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Lipia sasa'), findsNothing);
    expect(find.byType(RadioMiniBar), findsOneWidget);
    expect(state.radio.current?.name, 'Clouds FM');
    expect(state.radio.playing, isTrue);

    await _switchTab(tester, find.text('Ratiba'));
    expect(find.byType(RadioMiniBar), findsOneWidget);
    expect(find.text('Clouds FM'), findsOneWidget);

    state.dispose();
  });

  testWidgets('Home Fungua Chaneli zote routes to Malipo with step-by-step guide for free users', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final state = await AppState.load();
    await tester.pumpWidget(AyomaApp(state: state));
    await _pumpPastSplash(tester);

    // Prominent CTA below carousel before Chagua chaneli
    expect(find.text('Fungua Chaneli zote'), findsOneWidget);

    // Tapping it navigates directly to the Malipo tab
    await _switchTab(tester, find.text('Fungua Chaneli zote'));
    expect(find.text('Chagua kifurushi'), findsOneWidget);
    expect(find.text('Jinsi ya kulipia'), findsOneWidget);
    expect(find.text('Mwongozo wa Kulipia'), findsNothing);

    // Tapping "Jinsi ya kulipia" opens the auto-playing payment video guide
    await tester.tap(find.text('Jinsi ya kulipia').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('VIDEO YA MALIPO'), findsOneWidget);
    expect(find.text('Hatua 1/4'), findsOneWidget);

    // Advances automatically to step 2 after scene 1 (5s) finishes
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Hatua 2/4'), findsOneWidget);

    // Advances automatically to step 3 after scene 2 (6s) finishes
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Hatua 3/4'), findsOneWidget);

    // Advances automatically to step 4 after scene 3 (6s) finishes
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Hatua 4/4'), findsOneWidget);

    state.dispose();
  });

  test('RatibaService parses LiveScore Tanzania, CAF, Europe & sorts Tanzania first', () {
    final payload = jsonDecode('''
    {
      "Stages": [
        {
          "Ccd": "england",
          "Cnm": "England",
          "Scd": "premier-league",
          "Snm": "Premier League",
          "Events": [{
            "Eid": "2001",
            "Epr": 0,
            "Eps": "NS",
            "Esd": 20261226180000,
            "T1": [{"ID": "10", "Nm": "Arsenal", "Abr": "ARS", "Img": "enet/ars.png"}],
            "T2": [{"ID": "11", "Nm": "Chelsea", "Abr": "CHE", "Img": "enet/che.png"}]
          }]
        },
        {
          "Ccd": "caf",
          "Cnm": "Africa",
          "Scd": "champions-league",
          "Snm": "CAF Champions League",
          "Events": [{
            "Eid": "2002",
            "Epr": 1,
            "Eps": "55'",
            "Tr1": "1",
            "Tr2": "0",
            "Esd": 20261225190000,
            "T1": [{"ID": "20", "Nm": "Simba SC", "Abr": "SIM", "Img": "enet/165086.png"}],
            "T2": [{"ID": "21", "Nm": "Al Ahly", "Abr": "AHL", "Img": "enet/ahl.png"}]
          }]
        },
        {
          "Ccd": "tanzania",
          "Cnm": "Tanzania",
          "Scd": "premier-league",
          "Snm": "Premier League",
          "Events": [{
            "Eid": "2003",
            "Epr": 2,
            "Eps": "FT",
            "Tr1": "0",
            "Tr2": "3",
            "Esd": 20261225160000,
            "T1": [{"ID": "100278", "Nm": "Singida Black Stars", "Abr": "SIN", "Img": "enet/1171766.png"}],
            "T2": [{"ID": "267314", "Nm": "TRA United", "Abr": "TRA", "Img": "enet/1524586.png"}]
          }]
        }
      ]
    }
    ''') as Map<String, dynamic>;

    final matches = RatibaService.parseLiveScoreStagesJson(payload);
    expect(matches, hasLength(3));

    final groups = RatibaService.groupByLeague(matches);
    expect(groups.map((g) => g.name).toList(), [
      'NBC Premier League (Tanzania)',
      'CAF Champions League',
      'English Premier League',
    ]);
    expect(groups[0].matches.first.home.effectiveLogoUrl,
        'https://lsm-static-prod.livescore.com/medium/enet/1171766.png');
    expect(groups[1].matches.first.isLive, isTrue);
    expect(groups[1].matches.first.liveBadgeText, "55'");
  });

  test('RatibaService parses LiveScore Tanzania standings table and incidents', () {
    final tableJson = jsonDecode('''
    {
      "Stages": [{
        "Snm": "Premier League",
        "LeagueTable": {
          "L": [{
            "Tables": [{
              "LTT": 1,
              "team": [
                {"rnk": 1, "Tid": "4546", "Tnm": "Young Africans", "pld": 13, "win": 11, "drw": 1, "lst": 1, "gd": 32, "pts": 34, "Img": "enet/165084.png"},
                {"rnk": 2, "Tid": "4545", "Tnm": "Simba SC", "pld": 12, "win": 11, "drw": 1, "lst": 0, "gd": 18, "pts": 34, "Img": "enet/165086.png"}
              ]
            }]
          }]
        }
      }]
    }
    ''') as Map<String, dynamic>;

    final groups = RatibaService.parseLiveScoreLeagueTable(tableJson);
    expect(groups, hasLength(1));
    expect(groups.first.rows, hasLength(2));
    expect(groups.first.rows.first.teamName, 'Young Africans');
    expect(groups.first.rows.first.points, 34);
    expect(groups.first.rows.first.goalDiff, '+32');

    final match = FootballMatch(
      id: '1861038',
      leagueSlug: 'tanzania/premier-league',
      leagueName: 'NBC Premier League (Tanzania)',
      leagueLogo: '',
      leaguePriority: 1,
      startTime: DateTime.now(),
      state: MatchState.live,
      statusDetail: "64'",
      displayClock: "64'",
      home: const TeamInfo(id: '1', name: 'Singida', shortName: 'Singida', abbreviation: 'SIN', logoUrl: ''),
      away: const TeamInfo(id: '2', name: 'TRA United', shortName: 'TRA United', abbreviation: 'TRA', logoUrl: ''),
      source: MatchSource.livescore,
      countryCode: 'tanzania',
    );
    final incJson = jsonDecode('''
    {
      "Incs": {
        "1": [{"Min": 4, "Nm": 2, "Pn": "Ani Elijah", "IT": 36}],
        "2": [{"Min": 85, "Nm": 1, "Pn": "Player X", "IT": 45}]
      }
    }
    ''') as Map<String, dynamic>;
    final events = RatibaService.parseLiveScoreIncidents(incJson, match);
    expect(events, hasLength(2));
    expect(events[0].kind, MatchEventKind.goal);
    expect(events[0].playerName, 'Ani Elijah');
    expect(events[0].minute, "4'");
    expect(events[1].kind, MatchEventKind.redCard);
  });

  test('RatibaChannelMatcher ranks Tanzania & European sports channels appropriately', () {
    const channels = [
      Channel(id: 1, name: 'Cinema One', category: 'Filamu', image: '', premium: true),
      Channel(id: 2, name: 'SuperSport Premier League', category: 'Mpira', image: '', premium: true),
      Channel(id: 3, name: 'Azam Sports 1 HD', category: 'Mpira', image: '', premium: true),
    ];
    final tzMatch = FootballMatch(
      id: '1',
      leagueSlug: 'tanzania/premier-league',
      leagueName: 'NBC Premier League (Tanzania)',
      leagueLogo: '',
      leaguePriority: 1,
      startTime: DateTime.now(),
      state: MatchState.live,
      statusDetail: "40'",
      displayClock: "40'",
      home: const TeamInfo(id: '1', name: 'Simba SC', shortName: 'Simba', abbreviation: 'SIM', logoUrl: ''),
      away: const TeamInfo(id: '2', name: 'Yanga SC', shortName: 'Yanga', abbreviation: 'YAN', logoUrl: ''),
      countryCode: 'tanzania',
    );
    final eplMatch = FootballMatch(
      id: '2',
      leagueSlug: 'england/premier-league',
      leagueName: 'English Premier League',
      leagueLogo: '',
      leaguePriority: 14,
      startTime: DateTime.now(),
      state: MatchState.live,
      statusDetail: "40'",
      displayClock: "40'",
      home: const TeamInfo(id: '1', name: 'Arsenal', shortName: 'Arsenal', abbreviation: 'ARS', logoUrl: ''),
      away: const TeamInfo(id: '2', name: 'Liverpool', shortName: 'Liverpool', abbreviation: 'LIV', logoUrl: ''),
      countryCode: 'england',
    );

    final tzMatched = RatibaChannelMatcher.forMatch(tzMatch, channels);
    expect(tzMatched.first.name, 'Azam Sports 1 HD');
    expect(tzMatched.any((c) => c.name == 'Cinema One'), isFalse);

    final eplMatched = RatibaChannelMatcher.forMatch(eplMatch, channels);
    expect(eplMatched.first.name, 'SuperSport Premier League');
  });

  testWidgets('Ratiba Watch Live checks subscription via channels list', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final fakeClient = MockClient((req) async {
      if (req.url.host.contains('livescore.com') && req.url.path.contains('/date/')) {
        return http.Response(
          jsonEncode({
            'Stages': [
              {
                'Ccd': 'tanzania',
                'Cnm': 'Tanzania',
                'Scd': 'premier-league',
                'Snm': 'Premier League',
                'Events': [
                  {
                    'Eid': '777',
                    'Epr': 1,
                    'Eps': "62'",
                    'Tr1': '2',
                    'Tr2': '1',
                    'Esd': 20261225160000,
                    'T1': [
                      {'ID': '1', 'Nm': 'Simba SC', 'Abr': 'SIM'}
                    ],
                    'T2': [
                      {'ID': '2', 'Nm': 'Young Africans', 'Abr': 'YAN'}
                    ],
                  }
                ],
              }
            ],
          }),
          200,
        );
      }
      return http.Response('{}', 200);
    });

    final service = RatibaService(client: fakeClient);
    final state = await AppState.load();
    Channel? selected;

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          home: Scaffold(
            body: RatibaScreen(
              service: service,
              onPlayChannel: (c) => selected = c,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('NBC Premier League (Tanzania)'), findsWidgets);
    expect(find.text('Simba SC'), findsWidgets);
    // Built-in catalog has both Goal Arena (free) and Sport Max (premium) in Mpira category.
    await tester.tap(find.text('Tazama').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Sport Max'), findsOneWidget);
    expect(find.text('Goal Arena'), findsOneWidget);
    // For free user, Sport Max shows "Lipia" lock while Goal Arena shows "Tazama".
    expect(find.text('Lipia'), findsOneWidget);

    await tester.tap(find.text('Sport Max'));
    await tester.pump();
    expect(selected?.name, 'Sport Max');
    expect(state.canWatch(selected!), isFalse);

    // Once subscribed, Sport Max is unlocked!
    await state.activate(state.catalog.recommendedPlan, name: 'Test User', phone: '0712345678');
    expect(state.canWatch(selected!), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets('Settings defaults channel grid to 3 per row, switches to 2, saves and refreshes app', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final state = await AppState.load();
    expect(state.channelColumns, 3);

    await tester.pumpWidget(AyomaApp(state: state));
    await _pumpPastSplash(tester);

    // Home defaults to 3-per-row (compact ChannelCards)
    expect(tester.widgetList<ChannelCard>(find.byType(ChannelCard)).every((c) => c.compact), isTrue);

    // Open Settings tab
    await _switchTab(tester, find.text('Settings'));
    expect(find.text('Mpangilio wa chaneli'), findsOneWidget);
    expect(find.text('2 kwa mstari'), findsOneWidget);
    expect(find.text('3 kwa mstari'), findsOneWidget);
    expect(find.text('Hifadhi na Sasisha App'), findsNothing);

    // Select 2 per row -> Save & Refresh button appears
    await tester.ensureVisible(find.text('2 kwa mstari'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 kwa mstari'));
    await tester.pumpAndSettle();
    expect(find.text('Hifadhi na Sasisha App'), findsOneWidget);

    // Tap Save & Refresh -> saves preference and restarts app onto Home with 2-per-row
    await tester.ensureVisible(find.text('Hifadhi na Sasisha App'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hifadhi na Sasisha App'));
    await tester.pump();
    await _pumpPastSplash(tester);

    expect(state.channelColumns, 2);
    expect(find.text('Chagua chaneli'), findsOneWidget);
    expect(tester.widgetList<ChannelCard>(find.byType(ChannelCard)).every((c) => !c.compact), isTrue);

    // Verify persisted in SharedPreferences
    final reloaded = await AppState.load();
    expect(reloaded.channelColumns, 2);

    reloaded.dispose();
    state.dispose();
  });
}
