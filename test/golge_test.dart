// Köylüler ve Gölgeler: kurallar, aynı telefonda anlatıcılı akış ve
// çok istemcili çevrimiçi masa.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parti_motoru/parti_motoru.dart';
import 'package:parti_motoru/src/kinds/golge.dart';
import 'package:parti_motoru/src/kinds/golge_logic.dart';
import 'package:parti_motoru/src/kinds/golge_texts.dart';
import 'package:parti_motoru/src/kinds/narrator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/core/game_rules.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/core/rng.dart';
import 'package:studio_core/online/online.dart';
import 'package:studio_core/online/online_service.dart';
import 'package:studio_core/online/online_testing.dart';

GolgeGame _game(List<GRole> r) => GolgeGame(r);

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

void main() {
  setUp(() {
    Narrator.enabled = false;
    SharedPreferences.setMockInitialValues({});
  });

  test('33 dilde metinler eksiksiz', () {
    for (final e in kGolgeTexts.entries) {
      expect(e.value.length, 33, reason: e.key);
      expect(e.value.every((s) => s.trim().isNotEmpty), isTrue, reason: e.key);
      if (e.value.first.contains('{n}')) expect(e.value.every((s) => s.contains('{n}')), isTrue, reason: e.key);
    }
  });

  test('rol dağılımı: 5–12 kişi, gölgeler azınlıkta, özel roller kademeli', () {
    for (var n = 5; n <= 12; n++) {
      final r = golgeRoles(n);
      expect(r.length, n);
      final sh = r.where((x) => x == GRole.golge).length;
      expect(sh * 2 < n, isTrue);
      expect(r.contains(GRole.ebe), isTrue);
      expect(r.contains(GRole.falci), n >= 6);
      expect(r.contains(GRole.avci), n >= 7);
      expect(r.contains(GRole.deli), n >= 8);
      expect(r.contains(GRole.muhtar), n >= 10);
    }
    final order = [3, 0, 11, 5, 1, 9, 2, 8, 4, 10, 6, 7];
    final g = GolgeGame.deal(8, order);
    expect(g.roles.length, 8);
    expect(g.roles.where((x) => x == GRole.golge).length, 2);
  });

  test('ebe korursa kimse gitmez; aynı kişiyi art arda koruyamaz', () {
    final g = _game([GRole.golge, GRole.ebe, GRole.falci, GRole.koylu, GRole.koylu, GRole.koylu]);
    expect(g.nightAct(0, 3), isTrue);
    expect(g.nightAct(1, 3), isTrue);
    expect(g.nightAct(2, 0), isTrue);
    expect(g.seen[0], isTrue);
    expect(g.phase, GPhase.day);
    expect(g.alive[3], isTrue);
    expect(g.log.map((e) => e.kind), containsAll(['saved', 'dawn']));
    for (final s in g.living) {
      g.vote(s, -1);
    }
    expect(g.phase, GPhase.night);
    expect(g.nightTargets(1), isNot(contains(3)));
    expect(g.nightAct(1, 3), isFalse);
  });

  test('avcı giderken birini götürür; deli oylamayla çıkarsa tek başına kazanır', () {
    final g = _game([GRole.golge, GRole.ebe, GRole.avci, GRole.koylu, GRole.koylu, GRole.koylu, GRole.koylu]);
    g.nightAct(0, 2);
    g.nightAct(1, 1);
    expect(g.phase, GPhase.hunter);
    expect(g.hunter, 2);
    expect(g.shoot(2, 0), isTrue);
    expect(g.winner, 0);

    final d = _game([GRole.golge, GRole.ebe, GRole.deli, GRole.koylu, GRole.koylu, GRole.koylu, GRole.koylu, GRole.koylu]);
    d.nightAct(0, 3);
    d.nightAct(1, 4);
    expect(d.phase, GPhase.day);
    d.decide(2);
    expect(d.winner, 2);
    expect(d.won(2), isTrue);
    expect(d.won(0), isFalse);
  });

  test('muhtarın oyu iki sayılır; eşitlikte kimse gitmez', () {
    final g = _game([GRole.golge, GRole.muhtar, GRole.koylu, GRole.koylu, GRole.koylu, GRole.ebe]);
    g.nightAct(0, 2);
    g.nightAct(5, 3);
    expect(g.phase, GPhase.day);
    // 2 öldü. Muhtar 0'a (2 oy), 3 ve 4 de 1'e (2 oy): eşitlik.
    g.vote(1, 0);
    g.vote(3, 1);
    g.vote(4, 1);
    expect(g.voteLeader, -1);
    g.vote(0, 3);
    g.vote(5, 0);
    expect(g.log.last.kind, 'win');
    expect(g.winner, 0);
  });

  test('botlar 5–12 kişide oyunu bitirir; çevrimiçi hamle kodlaması aynı sonucu verir', () {
    for (var n = 5; n <= 12; n++) {
      for (var k = 0; k < 30; k++) {
        final r = SeededRandom(mixSeed([n, k, 77]));
        final order = [for (var i = 0; i < 12; i++) i];
        r.shuffle(order);
        final a = GolgeGame.deal(n, order);
        final b = GolgeGame.deal(n, order);
        final moves = <(int, String)>[];
        var guard = 0;
        while (a.phase != GPhase.over && guard++ < 400) {
          final s = [for (var i = 0; i < n; i++) if (a.owes(i)) i].first;
          final mv = a.botMove(s, r)!;
          expect(a.apply(s, mv), isTrue, reason: '$n $k $s $mv');
          moves.add((s, mv));
        }
        expect(a.phase, GPhase.over, reason: 'n=$n k=$k');
        for (final (s, mv) in moves) {
          b.apply(s, mv);
          // Eski/tekrarlanan hamle durumu bozmaz.
          b.apply(s, mv);
        }
        expect(b.winner, a.winner);
        expect(b.alive, a.alive);
      }
    }
  });

  testWidgets('aynı telefonda: biçim seçilir, roller görülür, gece ve gündüz akar', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final rules = partiRulesFor('oyun-koylu-vampir', 'koylu-vampir');
    expect(rules.modes, contains(GameModeId.online));
    expect(rules.onlineSeatChoices, [5, 6, 7, 8, 9, 10, 11, 12]);
    final gl = rules.build(LevelPlanner(gameId: rules.gameId, optionalMechanics: const []).spec(3));
    final out = <RoundResult>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SafeArea(child: PartiStage(ctx: _ctx(gl, 'tr', out), rules: rules)))));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('mode-shadows')));
    await tester.pump();
    expect(find.text(kGolgeTexts['g_modeNote']!.first), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump(const Duration(milliseconds: 300));
    // Herkes rolüne bakar.
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byIcon(Icons.visibility).first);
      await tester.pump();
      expect(find.byType(RoleToken), findsOneWidget);
      final hide = find.byIcon(Icons.arrow_forward);
      await tester.ensureVisible(hide);
      await tester.tap(hide);
      await tester.pump();
    }
    expect(tester.takeException(), isNull);
    // Oyun bitene dek: ileri düğmesi, seçilebilir ilk oyuncu ya da süre.
    for (var step = 0; step < 300 && out.isEmpty; step++) {
      final flag = find.byIcon(Icons.flag);
      if (flag.evaluate().isNotEmpty) {
        await tester.ensureVisible(flag);
        await tester.tap(flag);
        await tester.pump();
        break;
      }
      final picker = find.descendant(of: find.byType(SeatPicker), matching: find.byType(InkWell));
      final enabled = picker.evaluate().where((e) => (e.widget as InkWell).onTap != null).toList();
      final next = find.byIcon(Icons.arrow_forward);
      final vote = find.byIcon(Icons.how_to_vote);
      if (enabled.isNotEmpty) {
        final f = find.byWidget(enabled.first.widget);
        await tester.ensureVisible(f);
        await tester.tap(f);
      } else if (next.evaluate().isNotEmpty) {
        await tester.ensureVisible(next.first);
        await tester.tap(next.first);
      } else if (vote.evaluate().isNotEmpty) {
        await tester.pump(const Duration(seconds: 1));
      } else {
        await tester.pump(const Duration(seconds: 5));
      }
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    }
    expect(out, isNotEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  for (final lang in const ['tr', 'ar']) {
    testWidgets('çevrimiçi ($lang): 3 kişi + 4 bot aynı sonucu görür, yeniden bağlanınca durum geçmişten kurulur', (tester) async {
      GolgeOnline.autoplay = true;
      addTearDown(() => GolgeOnline.autoplay = false);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1260, 900);
      addTearDown(tester.view.reset);
      final rules = partiRulesFor('oyun-koylu-vampir', 'koylu-vampir');
      final t = await OnlineTestTable.open(gameId: rules.gameId, seats: 7, humans: 3, names: const ['Ayşe', 'سارة', 'Ken']);
      final spec = LevelPlanner(gameId: rules.gameId, optionalMechanics: const []).run(GameModeId.online, t.seed, difficulty: 4);
      final gl = rules.build(spec);
      final links = [for (var i = 0; i < 3; i++) t.link(i)];
      final gen = [0, 0, 0];
      final outs = [<RoundResult>[], <RoundResult>[], <RoundResult>[]];
      Widget build() => MaterialApp(
            home: Directionality(
              textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
              child: Row(children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: KeyedSubtree(
                      key: ValueKey('c$i-${gen[i]}'),
                      child: Scaffold(body: PartiStage(ctx: _ctx(gl, lang, outs[i], link: links[i]), rules: rules)),
                    ),
                  ),
              ]),
            ),
          );
      for (var i = 0; i < 3; i++) {
        links[i].m.rejections.listen((_) async {
          final fresh = await t.backends[i].rejoin(t.matchId, ended: true);
          if (fresh == null) return;
          t.matches[i] = fresh;
          links[i] = OnlineMatchLink(fresh);
          gen[i]++;
        });
      }
      await tester.pumpWidget(build());
      expect(find.byType(GolgeOnline), findsNWidgets(3));
      var lastGen = '';
      var rebuilt = false;
      for (var ms = 0; ms < 900000 && t.status != MatchStatus.done; ms += 500) {
        await tester.pump(const Duration(milliseconds: 500));
        // Yarı yolda 2. istemci uygulamayı kapatıp açar: durum geçmişten kurulur.
        if (!rebuilt && t.moveCount > 8) {
          rebuilt = true;
          gen[1]++;
        }
        final g = gen.join(',');
        if (g != lastGen) {
          lastGen = g;
          await tester.pumpWidget(build());
        }
        expect(tester.takeException(), isNull);
      }
      expect(t.status, MatchStatus.done, reason: 'hamle: ${t.moveCount}');
      await tester.pump(const Duration(seconds: 2));
      // Bütün istemciler bitiş ekranında ve aynı kazanan.
      expect(find.byIcon(Icons.flag), findsNWidgets(3));
      expect(t.rejected.where((r) => r.contains(':seat')), isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
