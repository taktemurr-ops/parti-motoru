import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

/// Sesli anlatıcı: cihazın kendi konuşma sesiyle kısa cümleler okur.
/// Eklenti yoksa (test, masaüstü) ya da dil sesi kurulu değilse sessiz kalır;
/// ekrandaki yazı her zaman aynı cümleyi gösterir.
class Narrator {
  Narrator._();

  /// Testlerde kapatmak için.
  static bool enabled = true;

  static FlutterTts? _tts;
  static String _lang = '';

  static const Map<String, String> _locale = {
    'tr': 'tr-TR', 'en': 'en-US', 'de': 'de-DE', 'es': 'es-ES', 'fr': 'fr-FR', 'ar': 'ar-SA', 'fa': 'fa-IR',
    'he': 'he-IL', 'ur': 'ur-PK', 'ru': 'ru-RU', 'uk': 'uk-UA', 'pl': 'pl-PL', 'cs': 'cs-CZ', 'ro': 'ro-RO',
    'hu': 'hu-HU', 'el': 'el-GR', 'it': 'it-IT', 'pt': 'pt-BR', 'nl': 'nl-NL', 'sv': 'sv-SE', 'da': 'da-DK',
    'nb': 'nb-NO', 'fi': 'fi-FI', 'ja': 'ja-JP', 'ko': 'ko-KR', 'zh': 'zh-CN', 'hi': 'hi-IN', 'bn': 'bn-BD',
    'id': 'id-ID', 'ms': 'ms-MY', 'th': 'th-TH', 'vi': 'vi-VN', 'fil': 'fil-PH',
  };

  /// [text]'i okur (önceki cümle kesilir).
  static Future<void> say(String lang, String text) async {
    if (!enabled || text.isEmpty) return;
    try {
      final t = _tts ??= FlutterTts();
      await t.stop();
      if (_lang != lang) {
        _lang = lang;
        await t.setLanguage(_locale[lang] ?? 'en-US');
        await t.setSpeechRate(0.45);
        await t.setPitch(0.9);
      }
      unawaited(t.speak(text).catchError((Object _) => null));
    } catch (_) {
      // Ses yoksa yazı yeter.
    }
  }

  static Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }
}
