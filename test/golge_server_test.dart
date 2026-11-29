import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parti_motoru/parti_motoru.dart';
import 'package:parti_motoru/src/kinds/golge.dart';
import 'package:parti_motoru/src/kinds/golge_logic.dart';
import 'package:parti_motoru/src/kinds/narrator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/core/game_rules.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/online/online_service.dart';
import 'package:studio_core/online/online_testing.dart';
import 'package:studio_core/online/server_api.dart';

PlayContext _ctx(GeneratedLevel gl, String lang, List<RoundResult> out, {OnlineMatchLink? link}) => PlayContext(
      spec: gl.spec,
      generated: gl,
      resume: const {},
      pieceColors: const [Color(0xFF3E6FB0), Color(0xFFC8553D)],
      background: const [Color(0xFF203040), Color(0xFF304050)],
      colorBlind: false,
      reducedMotion: true,
      leftHanded: false,
      lang: lang,
      t: (k, [p = const {}]) => p.isEmpty ? k : '$k ${p.values.join(' ')}',
      finish: out.add,
      saveResume: (_) {},
      requestHint: () async => false,
      requestBooster: () async => false,
      requestContinue: () async => false,
      sfx: (_) {},
      seats: link == null
          ? const []
          : [
              for (var i = 0; i < link.names.length; i++)
                i == link.mySeat ? SeatRole.local : (link.names[i].isEmpty ? SeatRole.ai : SeatRole.remote)
            ],
      match: link,
    );

const _server = [11, 3, 7, 0, 9, 1, 5, 10, 2, 8, 6, 4];

void main() {
  setUp(() {
    Narrator.enabled = false;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ServerApi.debugUse(null));

  Future<(OnlineTestTable, GeneratedLevel, PartiRules)> open() async {
    final rules = partiRulesFor('oyun-koylu-vampir', 'koylu-vampir');
    final t = await OnlineTestTable.open(gameId: rules.gameId, seats: 6, humans: 3, names: const ['Ayşe', 'Ali', 'Ken']);
    final gl = rules.build(LevelPlanner(gameId: rules.gameId, optionalMechanics: const []).run(GameModeId.online, t.seed, difficulty: 4));
    return (t, gl, rules);
  }

  test('sunucu sırası: kapalıyken null; geçerli sıra alınır; bozuk/ret/ulaşılamaz → tohumlu dağıtım', () async {
    final (t, _, _) = await open();
    final link = t.link(0);
    expect(await golgeServerOrder(link), isNull, reason: 'işlev kapalı');
    final calls = <String>[];
    ServerApi.debugUse((name, data) async {
      calls.add('$name ${data['matchId']}');
      return {'order': _server};
    });
    expect(await golgeServerOrder(link), _server);
    expect(calls.single, 'golgeDealRoles ${t.matchId}');
    ServerApi.debugUse((name, data) async => {'order': [0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]});
    expect(await golgeServerOrder(link), isNull, reason: 'permütasyon değil');
    ServerApi.debugUse((name, data) async => throw const ServerRejected('permission-denied'));
    expect(await golgeServerOrder(link), isNull);
    var n = 0;
    ServerApi.debugUse((name, data) async {
      n++;
      throw const ServerRejected('unavailable');
    });
    expect(await golgeServerOrder(link, wait: Duration.zero), isNull);
    expect(n, 4, reason: 'ulaşılamayınca birkaç kez denenir');
    // Sunucu sırasıyla dağıtım: herkes aynı rolleri görür, tohumdan bağımsız.
    final a = GolgeGame.deal(6, _server), b = GolgeGame.deal(6, _server);
    expect(a.roles, b.roles);
  });

  testWidgets('üç cihaz sunucudan aynı sırayı alır ve aynı masayı kurar', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1260, 900);
    addTearDown(tester.view.reset);
    var calls = 0;
    ServerApi.debugUse((name, data) async {
      calls++;
      return {'order': _server};
    });
    final (t, gl, rules) = await open();
    final links = [for (var i = 0; i < 3; i++) t.link(i)];
    final outs = [<RoundResult>[], <RoundResult>[], <RoundResult>[]];
    await tester.pumpWidget(MaterialApp(
      home: Row(children: [
        for (var i = 0; i < 3; i++) Expanded(child: Scaffold(body: PartiStage(ctx: _ctx(gl, 'tr', outs[i], link: links[i]), rules: rules))),
      ]),
    ));
    expect(find.byType(GolgeDealGate), findsNWidgets(3));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    final tables = tester.widgetList<GolgeOnline>(find.byType(GolgeOnline)).toList();
    expect(tables.length, 3);
    for (final w in tables) {
      expect(w.order, _server);
    }
    expect(calls, 3);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
