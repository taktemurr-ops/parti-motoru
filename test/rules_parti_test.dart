import 'package:flutter_test/flutter_test.dart';
import 'package:parti_motoru/src/data/cards.dart';
import 'package:parti_motoru/src/data/party2.dart';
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

  test('Beş Saniye en az 150 konu, Kim En Çok en az 100 soru; 33 dil dolu, yinelenen yok', () {
    expect(kFiveTopics.length, greaterThanOrEqualTo(150));
    expect(kMostLikely.length, greaterThanOrEqualTo(100));
    for (final deck in [kFiveTopics, kMostLikely]) {
      for (final line in deck) {
        expect(line.t.length, 33);
        expect(line.t.every((s) => s.trim().isNotEmpty), isTrue, reason: line.t[1]);
      }
      for (var l = 0; l < 33; l++) {
        final texts = [for (final line in deck) line.t[l].trim().toLowerCase()];
        expect(texts.toSet().length, texts.length, reason: 'dil $l');
      }
      expect(deck.where((x) => x.tier == 0).length, greaterThanOrEqualTo(30));
    }
    const bad = ['alcohol', 'beer', 'wine', 'kiss', 'date', 'drunk', 'naked', 'weapon', 'gun', 'kill'];
    for (final line in [...kFiveTopics, ...kMostLikely]) {
      final s = line.t[1].toLowerCase();
      for (final b in bad) {
        expect(RegExp('\\b$b\\b').hasMatch(s), isFalse, reason: s);
      }
    }
  });
}
