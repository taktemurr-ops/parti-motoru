import 'package:flutter_test/flutter_test.dart';
import 'package:parti_motoru/src/data/cards.dart';
import 'package:parti_motoru/src/kinds/ek4.dart' show autoCancel, clueKey, foldCase;

/// QA (28.11): parti içeriği piyasa düzeyinde ve aileye uygun; Tek İpucu
/// eşleştirmesi Türkçe büyük/küçük harfte doğru.
void main() {
  test('Doğruluk mu Cesaret mi: piyasa düzeyinde kart sayısı, her yaş paketinde yeterli kart', () {
    expect(kTruthTr.length, greaterThanOrEqualTo(100));
    expect(kDareTr.length, greaterThanOrEqualTo(100));
    for (final deck in [kTruthTr, kDareTr]) {
      for (var t = 0; t <= 2; t++) {
        expect(deck.where((p) => p.tier == t).length, greaterThanOrEqualTo(20), reason: 'paket $t');
      }
    }
    // Aynı dilde yinelenen kart yok.
    for (final decks in [kTruth, kDare]) {
      for (final l in decks) {
        final texts = l.map((p) => p.text.trim().toLowerCase()).toList();
        expect(texts.toSet().length, texts.length, reason: l.first.text);
      }
    }
  });

  test('aileye uygun: alkol, öpüşme, telefon paylaşımı, tehlikeli görev yok (tr, en)', () {
    const bad = [
      'alkol', 'bira', 'şarap', 'öpüş', 'öpücük', 'sevgili', 'flört', 'çıplak', 'sigara', 'telefonunu', 'mesaj at', 'paylaş', 'ara ',
      'beer', 'wine', 'kiss', 'crush', 'date', 'naked', 'smoke', 'text ', 'post ', 'call ', 'lick', 'eat a raw', 'spicy',
    ];
    for (final deck in [kTruthTr, kDareTr, kTruthEn, kDareEn]) {
      for (final p in deck) {
        final s = p.text.toLowerCase();
        for (final b in bad) {
          expect(s.contains(b), isFalse, reason: '"$b" → ${p.text}');
        }
      }
    }
  });

  test('Tek İpucu: Türkçe i/ı/İ/I farkı aynı ipucunu iki kez saydırmaz', () {
    expect(foldCase('Işık'), foldCase('ışık'));
    expect(foldCase('İP'), 'ip');
    expect(clueKey('İstanbul!'), clueKey('istanbul'));
    // "Işık" ve "ışık" aynı ipucu: ikisi de elenir; kalan tek ipucu gösterilir.
    expect(autoCancel(['Işık', 'ışık', 'güneş'], 'lamba'), [2]);
    // Gizli kelimeyi içeren ipucu elenir (büyük harf İ ile yazılsa da).
    expect(autoCancel(['İNCİ', 'deniz'], 'inci'), [1]);
  });
}
