// Köylüler ve Gölgeler ekran görüntüleri (yalnız SHOTS=true ile; CI'da
// workflow_dispatch). Telefon/tablet, Türkçe, Arapça ve Japonca.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parti_motoru/parti_motoru.dart';
import 'package:parti_motoru/src/kinds/golge.dart';
import 'package:parti_motoru/src/kinds/narrator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/app/studio_ui.dart';
import 'package:studio_core/core/game_rules.dart';
import 'package:studio_core/core/level_plan.dart';

const _on = bool.fromEnvironment('SHOTS');

Future<void> _fonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  final files = dir.listSync().whereType<File>().toList();
  final roboto = FontLoader('Roboto');
  for (final f in files.where((f) => f.path.contains('Roboto') && f.path.endsWith('.ttf'))) {
    roboto.addFont(Future.value(f.readAsBytesSync().buffer.asByteData()));
  }
  await roboto.load();
  // Tuvale yazılan metinler (TextPainter, aile belirtilmemiş) test motorunun
  // varsayılan ailesini kullanır: onu da gerçek yazı tipiyle doldur.
  for (final fam in const ['FlutterTest', 'Ahem']) {
    final l = FontLoader(fam);
    for (final f in files.where((f) => f.path.contains('Roboto-Regular') || f.path.contains('Roboto-Bold'))) {
      l.addFont(Future.value(f.readAsBytesSync().buffer.asByteData()));
    }
    await l.load();
  }
  // Arapça (RTL) ve CJK görüntüleri için sistem Noto yazı tipleri (CI'da kurulur).
  const extra = {
    'NotoArabic': '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf',
    'NotoCJK': '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
  };
  for (final e in extra.entries) {
    final f = File(e.value);
    if (!f.existsSync()) continue;
    for (final fam in [e.key, 'FlutterTest', 'Roboto']) {
      final l = FontLoader(fam)..addFont(Future.value(f.readAsBytesSync().buffer.asByteData()));
      await l.load();
    }
  }
  final icons = FontLoader('MaterialIcons');
  for (final f in files.where((f) => f.path.contains('MaterialIcons'))) {
    icons.addFont(Future.value(f.readAsBytesSync().buffer.asByteData()));
  }
  await icons.load();
}


PlayContext _ctx(GeneratedLevel gl, String lang) => PlayContext(
      spec: gl.spec,
      generated: gl,
      resume: const {},
      pieceColors: const [Color(0xFF3E6FB0), Color(0xFFC8553D)],
      background: const [Color(0xFF1A2E5C), Color(0xFF3A6FC4)],
      colorBlind: false,
      reducedMotion: false,
      leftHanded: false,
      lang: lang,
      t: (k, [p = const {}]) => p.isEmpty ? k : '$k ${p.values.join(' ')}',
      finish: (_) {},
      saveResume: (_) {},
      requestHint: () async => true,
      requestBooster: () async => true,
      requestContinue: () async => false,
      sfx: (_) {},
    );

final _key = GlobalKey();

Widget _host(Widget child, String lang) => RepaintBoundary(
      key: _key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
            colorSchemeSeed: const Color(0xFF6A4C93),
            fontFamily: 'Roboto',
            fontFamilyFallback: const ['NotoArabic', 'NotoCJK'],
            extensions: [StudioLook.fromSeed(const Color(0xFF6A4C93))]),
        home: Scaffold(
          body: SafeArea(child: Directionality(textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr, child: child)),
        ),
      ),
    );

Future<void> _snap(WidgetTester t, String name) async {
  await t.runAsync(() async {
    final b = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/$name.png')..createSync(recursive: true);
    f.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  if (!_on) return;
  setUp(() {
    Narrator.enabled = false;
    SharedPreferences.setMockInitialValues({});
  });
  for (final lang in const ['tr', 'ar', 'ja']) {
    testWidgets('shots golge $lang', (t) async {
      await _fonts();
      final sizes = lang == 'tr' ? const [('p', Size(393, 852)), ('t', Size(1280, 800))] : const [('p', Size(393, 852))];
      for (final dev in sizes) {
        t.view.physicalSize = dev.$2;
        t.view.devicePixelRatio = 1;
        final rules = partiRulesFor('oyun-koylu-vampir', 'koylu-vampir');
        final gl = rules.build(LevelPlanner(gameId: rules.gameId, optionalMechanics: const []).spec(2));
        await t.pumpWidget(_host(PartiStage(ctx: _ctx(gl, lang), rules: rules), lang));
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.byKey(const ValueKey('mode-shadows')));
        await t.pump();
        await _snap(t, 'golge_${lang}_${dev.$1}_0lobi');
        await t.tap(find.byIcon(Icons.play_arrow));
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.byIcon(Icons.visibility).first);
        await t.pump();
        await _snap(t, 'golge_${lang}_${dev.$1}_1rol');
        for (var i = 0; i < 6; i++) {
          if (find.byIcon(Icons.visibility).evaluate().isNotEmpty && find.byType(RoleToken).evaluate().isEmpty) {
            await t.tap(find.byIcon(Icons.visibility).first);
            await t.pump();
          }
          final hide = find.byIcon(Icons.arrow_forward);
          await t.ensureVisible(hide);
          await t.tap(hide);
          await t.pump();
        }
        await _snap(t, 'golge_${lang}_${dev.$1}_2gece');
        await t.tap(find.byIcon(Icons.arrow_forward));
        await t.pump();
        await _snap(t, 'golge_${lang}_${dev.$1}_3golgeler');
        // Gece eylemleri: ilk seçilebilir oyuncu; sonra haber ve gündüz.
        for (var k = 0; k < 6; k++) {
          final picker = find.descendant(of: find.byType(SeatPicker), matching: find.byType(InkWell));
          final en = picker.evaluate().where((e) => (e.widget as InkWell).onTap != null).toList();
          if (en.isNotEmpty) {
            await t.tap(find.byWidget(en.first.widget));
          } else if (find.byIcon(Icons.arrow_forward).evaluate().isNotEmpty) {
            if (find.byIcon(Icons.wb_twilight).evaluate().isNotEmpty) await _snap(t, 'golge_${lang}_${dev.$1}_4sabah');
            await t.tap(find.byIcon(Icons.arrow_forward).first);
          }
          await t.pump();
          if (find.byIcon(Icons.forum).evaluate().isNotEmpty) break;
        }
        await _snap(t, 'golge_${lang}_${dev.$1}_5gunduz');
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 2));
      }
      t.view.reset();
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
