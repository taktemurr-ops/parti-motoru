// Köylüler ve Gölgeler: gizli roller sunucuda (studio-core golgeAct).
// Sahte sunucu bu dosyada GolgeGame ile aynı protokolü uygular: masaya
// koltuk -1 'G{json}' özeti yazar, her koltuğa yalnız kendi özel bilgisini döner.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parti_motoru/parti_motoru.dart';
import 'package:parti_motoru/src/kinds/golge.dart';
import 'package:parti_motoru/src/kinds/golge_logic.dart';
import 'package:parti_motoru/src/kinds/golge_view.dart';
import 'package:parti_motoru/src/kinds/narrator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/core/game_rules.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/core/rng.dart';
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

const _order = [11, 3, 7, 0, 9, 1, 5, 10, 2, 8, 6, 4];

String _pub(GolgeGame g) => 'G${jsonEncode(publicJson(g))}';

/// studio-core firebase/functions/src/golge.ts publicView'ün aynısı.
Map<String, Object?> publicJson(GolgeGame g) => {
      'ph': g.phase.name,
      'nt': g.night,
      'al': [for (final a in g.alive) a ? 1 : 0],
      'vt': g.phase == GPhase.day ? [for (final e in g.votes.entries) [e.key, e.value]] : const [],
      'hu': g.hunter,
      'w': g.winner,
      'ev': [for (final e in g.log) [e.kind, e.seat, e.night]],
      'rv': {
        for (var i = 0; i < g.count; i++)
          if (g.phase == GPhase.over || !g.alive[i]) '$i': g.roles[i].index
      },
    };

/// golge.ts privateView'ün aynısı.
Map<String, Object?> privateJson(GolgeGame g, int s) {
  final role = g.roles[s];
  final mates = [for (var i = 0; i < g.count; i++) if (i != s && g.roles[i] == GRole.golge) i];
  return {
    'seat': s,
    'role': role.index,
    'night': g.night,
    'ph': g.phase.name,
    'acted': g.phase == GPhase.night && g.nightActs.containsKey(s),
    if (role == GRole.golge) 'mates': mates,
    if (role == GRole.golge)
      'picks': g.phase == GPhase.night ? [for (final m in mates) if (g.nightActs[m] != null) [m, g.nightActs[m]]] : const [],
    if (role == GRole.falci) 'seen': [for (final e in g.seen.entries) [e.key, e.value]],
    if (role == GRole.ebe) 'lastHealed': g.lastHealed,
  };
}

/// Sunucunun yerine: koltuk insanlardan sonra bot; gece botlar hemen, gündüz tick başına bir oy.
class FakeGolgeServer {
  final OnlineTestTable t;
  final GolgeGame g;
  final int humans;
  bool started = false;
  int published = 0;
  final ops = <String>[];
  FakeGolgeServer(this.t, int seats, this.humans) : g = GolgeGame.deal(seats, _order);

  bool _bots({required bool day}) {
    var changed = false;
    for (var guard = 0; guard < 100; guard++) {
      var moved = false;
      for (var s = humans; s < g.count && !moved; s++) {
        if (!g.owes(s) || (g.phase == GPhase.day && !day)) continue;
        final mv = g.botMove(s, SeededRandom(mixSeed([g.night, s, g.phase.index, g.votes.length, 5])));
        if (mv != null && g.apply(s, mv)) moved = true;
      }
      if (!moved) break;
      changed = true;
      if (g.phase == GPhase.day) break;
    }
    return changed;
  }

  Future<Object?> call(String name, Map<String, Object?> d) async {
    if (name != 'golgeAct') throw const ServerRejected('not-found');
    final op = d['op'] as String, seat = d['seat'] as int;
    ops.add('$seat:$op${d['target'] ?? ''}');
    var changed = false;
    if (!started) {
      started = true;
      changed = true;
    }
    bool? ok;
    if (op == 'n' || op == 'v' || op == 'h') {
      ok = g.apply(seat, '$op:${d['target']}');
      changed |= ok;
    }
    if (g.phase != GPhase.over && _bots(day: op == 'tick')) changed = true;
    if (changed) {
      t.serverMove(_pub(g));
      published++;
    }
    return {'me': privateJson(g, seat), if (ok != null) 'ok': ok};
  }
}

void main() {
  setUp(() {
    Narrator.enabled = false;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    ServerApi.debugUse(null);
    GolgeDealGate.retryWait = const Duration(milliseconds: 1500);
  });

  Future<(OnlineTestTable, GeneratedLevel, PartiRules)> open({int seats = 6, int humans = 3}) async {
    final rules = partiRulesFor('oyun-koylu-vampir', 'koylu-vampir');
    final t = await OnlineTestTable.open(gameId: rules.gameId, seats: seats, humans: humans, names: const ['Ayşe', 'Ali', 'Ken']);
    final gl = rules.build(LevelPlanner(gameId: rules.gameId, optionalMechanics: const []).run(GameModeId.online, t.seed, difficulty: 4));
    return (t, gl, rules);
  }

  test('dağıtım sunucuyla aynı (golge.ts birim testindeki ortak örnek)', () {
    expect(GolgeGame.deal(6, _order).roles, [GRole.ebe, GRole.falci, GRole.koylu, GRole.golge, GRole.koylu, GRole.koylu]);
  });

  test('koltuk görünümü: yalnız kendi rolü ve ölenlerin rolü bilinir; ekranda muhtarın oyu da bir sayılır', () {
    final g = GolgeGame([GRole.golge, GRole.golge, GRole.ebe, GRole.falci, GRole.avci, GRole.deli, GRole.muhtar, GRole.koylu, GRole.koylu, GRole.koylu]);
    final v = ServerSeatView(3, 10)..applyPrivate(privateJson(g, 3));
    expect(v.applyPublic(_pub(g)), isTrue);
    expect(v.myRole, GRole.falci);
    for (var i = 0; i < 10; i++) {
      expect(v.roleOf(i), i == 3 ? GRole.falci : null, reason: 'koltuk $i');
    }
    expect(v.mates, isEmpty);
    expect(v.needsNight, isTrue);
    expect(v.nightTargets, [0, 1, 2, 4, 5, 6, 7, 8, 9]);
    // Falcı 0'a bakar: sonucu yalnız kendi yanıtında.
    g.nightAct(3, 0);
    v.sent('n', 0);
    expect(v.needsNight, isFalse);
    v.applyPrivate(privateJson(g, 3));
    expect(v.seen, {0: true});
    expect(v.actedTonight, isTrue);
    // Gölge: ortağı ve seçimi; başka bilgi yok.
    final gv = ServerSeatView(1, 10)..applyPrivate(privateJson(g, 1));
    g.nightAct(0, 7);
    gv
      ..applyPrivate(privateJson(g, 1))
      ..applyPublic(_pub(g));
    expect(gv.mates, [0]);
    expect(gv.matePick(0), 7);
    expect(gv.nightTargets, [2, 3, 4, 5, 6, 7, 8, 9]);
    expect(gv.seen, isEmpty);
    // Gece biter: kurbanın rolü açılır, yaşayanlarınki açılmaz.
    g.nightAct(1, 7);
    g.nightAct(2, 2);
    expect(g.phase, GPhase.day);
    v.applyPublic(_pub(g));
    expect(v.roleOf(7), GRole.koylu);
    expect(v.roleOf(0), isNull);
    expect(v.alive[7], isFalse);
    expect(v.log.map((e) => '$e'), ['dawn:7@1']);
    // Muhtar (6) ve bir köylü (8) aynı kişiye: ekranda 2, sunucuda 3.
    g.vote(6, 5);
    g.vote(8, 5);
    v.applyPublic(_pub(g));
    expect(v.tally, {5: 2});
    expect(g.tally, {5: 3});
    expect(v.needsVote, isTrue);
    v.sent('v', 0);
    expect(v.needsVote, isFalse);
    expect(v.votes[3], 0);
    v.unsent();
    expect(v.needsVote, isTrue);
    // Bozuk özet yok sayılır.
    expect(v.applyPublic('G{bozuk'), isFalse);
    expect(v.applyPublic('n:3'), isFalse);
    expect(ServerSeatView.isPublic(2, 'G{}'), isFalse, reason: 'yalnız koltuk -1 sunucudur');
  });

  test('ebe yeni gecede dün koruduğunu seçemez; özel bilgi o gece için tazelenmeden seçim açılmaz', () {
    final h = GolgeGame.deal(6, _order); // 0 ebe, 1 falcı, 3 gölge
    final w = ServerSeatView(0, 6)..applyPrivate(privateJson(h, 0));
    w.applyPublic(_pub(h));
    expect(w.needsNight, isTrue);
    h.nightAct(0, 2);
    h.nightAct(1, 4);
    h.nightAct(3, 5);
    for (final s in [0, 1, 2, 3, 4]) {
      h.vote(s, -1);
    }
    expect(h.phase, GPhase.night);
    expect(h.night, 2);
    w.applyPublic(_pub(h));
    expect(w.privateFresh, isFalse);
    expect(w.needsNight, isFalse, reason: 'önce o gecenin özel bilgisi alınır');
    w.applyPrivate(privateJson(h, 0));
    expect(w.needsNight, isTrue);
    expect(w.nightTargets.contains(2), isFalse);
    expect(w.roleOf(5), GRole.koylu, reason: 'ölenin rolü açık');
  });

  for (final lang in const ['tr', 'ar']) {
    testWidgets('sunucu modu ($lang): 3 cihaz yalnız kendi rolünü görür, masaya yalnız sunucu yazar, oyun biter', (tester) async {
      GolgeOnline.autoplay = true;
      addTearDown(() => GolgeOnline.autoplay = false);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1260, 900);
      addTearDown(tester.view.reset);
      final (t, gl, rules) = await open();
      final srv = FakeGolgeServer(t, 6, 3);
      ServerApi.debugUse(srv.call);
      final links = [for (var i = 0; i < 3; i++) t.link(i)];
      final outs = [<RoundResult>[], <RoundResult>[], <RoundResult>[]];
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          child: Row(children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                key: ValueKey('c$i'),
                child: Scaffold(body: PartiStage(ctx: _ctx(gl, lang, outs[i], link: links[i]), rules: rules)),
              ),
          ]),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final tables = tester.widgetList<GolgeOnline>(find.byType(GolgeOnline)).toList();
      expect(tables.length, 3);
      for (final w in tables) {
        expect(w.server, isNotNull, reason: 'sunucu modu');
      }
      Iterable<RoleToken> tokens(int i) =>
          tester.widgetList<RoleToken>(find.descendant(of: find.byKey(ValueKey('c$i')), matching: find.byType(RoleToken)));
      // Her cihazda tek rol kartı ve o koltuğun rolü.
      for (var i = 0; i < 3; i++) {
        expect(tokens(i).map((e) => e.role), [srv.g.roles[i]], reason: 'cihaz $i');
      }
      for (var ms = 0; ms < 600000 && srv.g.phase != GPhase.over; ms += 500) {
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        if (srv.g.phase != GPhase.over) {
          for (var i = 0; i < 3; i++) {
            for (final tk in tokens(i)) {
              expect(tk.role, srv.g.roles[i], reason: 'cihaz $i yalnız kendi rolünü gösterir');
            }
          }
        }
      }
      expect(srv.g.phase, GPhase.over, reason: srv.ops.join(' '));
      await tester.pump(const Duration(seconds: 3));
      // Masaya yalnız sunucu yazdı: istemciler 'n:'/'v:'/'h:' göndermedi.
      expect(t.moveCount, srv.published);
      expect(t.rejected, isEmpty);
      expect(find.byIcon(Icons.flag), findsNWidgets(3));
      // Bitişte bütün roller herkese açılır.
      expect(find.text(gt(lang, 'gr_golge')), findsNWidgets(3));
      expect(srv.ops.where((o) => o.contains('tick')), isNotEmpty, reason: 'ev sahibi botların sırasını bildirir');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('işlev yoksa cihaz içi moda döner; masada sunucu özeti varsa ulaşana kadar dener', (tester) async {
    GolgeDealGate.retryWait = Duration.zero;
    final (t, gl, rules) = await open();
    var n = 0;
    ServerApi.debugUse((name, data) async {
      n++;
      throw const ServerRejected('not-found');
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PartiStage(ctx: _ctx(gl, 'tr', [], link: t.link(0)), rules: rules))));
    for (var k = 0; k < 6; k++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(n, 4, reason: 'birkaç deneme');
    expect(tester.widget<GolgeOnline>(find.byType(GolgeOnline)).server, isNull, reason: 'cihaz içi mod');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));

    // İkinci cihaz: masada sunucu özeti var, işlev önce ulaşılamaz sonra yanıt verir.
    final srv = FakeGolgeServer(t, 6, 3);
    await srv.call('golgeAct', {'op': 'join', 'seat': 0});
    var fails = 6;
    ServerApi.debugUse((name, data) async {
      if (fails-- > 0) throw const ServerRejected('unavailable');
      return srv.call(name, data);
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PartiStage(ctx: _ctx(gl, 'tr', [], link: t.link(1)), rules: rules))));
    // Önce cihaz içi masa kurulabilir; masaya gelen sunucu özetini görünce sunucu moduna geçer.
    bool serverMode() {
      final f = find.byType(GolgeOnline);
      return f.evaluate().isNotEmpty && tester.widget<GolgeOnline>(f).server != null;
    }

    for (var k = 0; k < 60 && !serverMode(); k++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(serverMode(), isTrue, reason: 'sunucu moduna geçmedi');
    expect(fails, lessThan(0), reason: 'ulaşılamayınca yeniden denendi');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  test('istemci katılımda koltuk ipucunu gönderir; işlev kapalıysa null', () async {
    final (t, _, _) = await open();
    final link = t.link(1);
    expect(await golgeServerJoin(link), isNull, reason: 'işlev kapalı');
    final seen = <Map<String, Object?>>[];
    ServerApi.debugUse((name, data) async {
      seen.add(data);
      return {
        'me': {'seat': 1, 'role': 3, 'night': 1, 'ph': 'night', 'acted': false}
      };
    });
    final me = await golgeServerJoin(link);
    expect(me?['role'], 3);
    expect(seen.single, {'matchId': t.matchId, 'op': 'join', 'seat': 1});
  });
}
