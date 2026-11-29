import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/app/services/audio.dart';
import 'package:studio_core/core/rng.dart';
import 'package:studio_core/core/strings.dart';
import 'package:studio_core/online/online_service.dart';
import 'package:studio_core/online/server_api.dart';

import '../core.dart';
import '../party.dart';
import '../texts.dart';
import 'golge_logic.dart';
import 'golge_texts.dart';
import 'narrator.dart';

// ---------------------------------------------------------------- ortak

String gt(String lang, String key, [Map<String, Object> a = const {}]) {
  final row = kGolgeTexts[key];
  var s = row == null ? pt(lang, key) : Strings.pick(row, lang);
  a.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
  return s;
}

String gRoleName(String lang, GRole r) => gt(lang, 'gr_${r.name}');
String gRoleDesc(String lang, GRole r) => gt(lang, 'gd_${r.name}');

IconData gRoleIcon(GRole r) => switch (r) {
      GRole.koylu => Icons.agriculture,
      GRole.golge => Icons.dark_mode,
      GRole.ebe => Icons.healing,
      GRole.falci => Icons.visibility,
      GRole.avci => Icons.gps_fixed,
      GRole.deli => Icons.theater_comedy,
      GRole.muhtar => Icons.account_balance,
    };

Color gRoleColor(GRole r) => switch (r) {
      GRole.koylu => const Color(0xFFC9A46A),
      GRole.golge => const Color(0xFF7D6BC2),
      GRole.ebe => const Color(0xFF5FB58A),
      GRole.falci => const Color(0xFF58A6D6),
      GRole.avci => const Color(0xFFD9824B),
      GRole.deli => const Color(0xFFE0B83C),
      GRole.muhtar => const Color(0xFFCF6A7E),
    };

/// Köy sahnesi: gece lacivert gök, ay ve ışıkları sönük evler; gündüz şafak
/// rengi, güneş ve yanan pencereler. Parti ailesinin diğer oyunlarından
/// ayrışan kendi zemini.
class GolgeScene extends StatelessWidget {
  final bool night;
  final Widget child;
  const GolgeScene({super.key, required this.night, required this.child});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ScenePainter(night), child: child);
}

class _ScenePainter extends CustomPainter {
  final bool night;
  _ScenePainter(this.night);

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    c.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: night
                ? const [Color(0xFF0E1230), Color(0xFF1D2350), Color(0xFF2A2546)]
                : const [Color(0xFF3B2F5C), Color(0xFF8A4F5E), Color(0xFF3A2E3E)],
          ).createShader(r));
    final rnd = math.Random(7);
    if (night) {
      for (var i = 0; i < 40; i++) {
        c.drawCircle(Offset(rnd.nextDouble() * s.width, rnd.nextDouble() * s.height * 0.5), rnd.nextDouble() * 1.3 + 0.3,
            fill(Colors.white.withValues(alpha: 0.5)));
      }
    }
    // Gök cismi üst çubuğun ve sayacın altında kalır (üst üste binmez).
    final mr = math.min(34.0, math.min(s.width, s.height) * 0.05);
    final m = Offset(s.width - mr * 2.2, math.max(s.height * 0.16, 110));
    c.drawCircle(m, mr * 1.8, fill((night ? const Color(0xFFE8E0C8) : const Color(0xFFFFC46B)).withValues(alpha: 0.12)));
    c.drawCircle(m, mr, fill(night ? const Color(0xFFE8E0C8) : const Color(0xFFFFC46B)));
    if (night) c.drawCircle(m + Offset(mr * 0.45, -mr * 0.2), mr * 0.9, fill(const Color(0xFF151A3D)));
    // Evler: alt şeritte silüet.
    final base = s.height * 0.9;
    final hw = math.max(44.0, s.width / 9);
    final roof = fill(night ? const Color(0xFF14152C) : const Color(0xFF2B1F30));
    final wall = fill(night ? const Color(0xFF1B1C38) : const Color(0xFF3A2A3C));
    for (var i = 0; i * hw * 1.3 < s.width + hw; i++) {
      final x = i * hw * 1.3 - hw * 0.3;
      final h = hw * (0.7 + (i * 37 % 5) * 0.08);
      c.drawRect(Rect.fromLTWH(x, base - h, hw, h + s.height), wall);
      c.drawPath(
          Path()
            ..moveTo(x - hw * 0.12, base - h)
            ..lineTo(x + hw / 2, base - h - hw * 0.45)
            ..lineTo(x + hw * 1.12, base - h)
            ..close(),
          roof);
      final lit = !night || i % 3 == 1;
      c.drawRect(Rect.fromLTWH(x + hw * 0.36, base - h * 0.62, hw * 0.28, hw * 0.24),
          fill(lit ? const Color(0xFFF2C94C).withValues(alpha: night ? 0.7 : 0.9) : const Color(0xFF0C0D1E)));
    }
  }

  @override
  bool shouldRepaint(covariant _ScenePainter o) => o.night != night;
}

/// Rol jetonu: renkli daire, simge ve ad.
class RoleToken extends StatelessWidget {
  final GRole role;
  final String lang;
  final double size;
  const RoleToken({super.key, required this.role, required this.lang, this.size = 96});

  @override
  Widget build(BuildContext context) {
    final col = gRoleColor(role);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color.lerp(col, Colors.white, 0.25)!, col]),
          border: Border.all(color: const Color(0xFFF2E6C9), width: 3),
          boxShadow: [BoxShadow(color: col.withValues(alpha: 0.5), blurRadius: 18)],
        ),
        child: Icon(gRoleIcon(role), size: size * 0.5, color: const Color(0xFF1B1530)),
      ),
      const SizedBox(height: 8),
      Text(gRoleName(lang, role),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white)),
    ]);
  }
}

/// Oyuncu seçimi: büyük dokunma hedefli çipler; ölüler soluk, oy rozeti.
class SeatPicker extends StatelessWidget {
  final List<String> names;
  final List<bool> alive;
  final Set<int> choices;
  final Map<int, int> tally;
  final int highlight;
  final void Function(int seat)? onPick;
  const SeatPicker({
    super.key,
    required this.names,
    required this.alive,
    this.choices = const {},
    this.tally = const {},
    this.highlight = -1,
    this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final pick = onPick;
    return Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
      for (var i = 0; i < names.length; i++)
        Opacity(
          opacity: alive[i] ? 1 : 0.4,
          child: Material(
            color: i == highlight ? const Color(0xFF4A3F7A) : const Color(0xCC1B1A36),
            shape: StadiumBorder(
                side: BorderSide(color: choices.contains(i) && pick != null ? const Color(0xFFF2C94C) : const Color(0x55FFFFFF), width: 1.6)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: pick != null && choices.contains(i) ? () => pick(i) : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48, minWidth: 96),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: PColors.player(i),
                      child: alive[i]
                          ? Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: pOn(PColors.player(i))))
                          : const Icon(Icons.close, size: 16, color: Colors.white),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(names[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              decoration: alive[i] ? null : TextDecoration.lineThrough)),
                    ),
                    if ((tally[i] ?? 0) > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFE4572E), borderRadius: BorderRadius.circular(10)),
                        child: Text('${tally[i]}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// Anlatıcı cümleleri: son olaylardan okunacak satırlar.
List<String> gNarrate(String lang, GolgeGame g, List<GEvent> evs, String Function(int) name) {
  final out = <String>[];
  for (final e in evs) {
    switch (e.kind) {
      case 'saved':
        out.add(gt(lang, 'n_saved'));
      case 'dawn':
        out.add(e.seat < 0 ? gt(lang, 'n_dawnNone') : '${gt(lang, 'n_dawn', {'n': name(e.seat)})} (${gRoleName(lang, g.roles[e.seat])})');
      case 'out':
        out.add(e.seat < 0 ? gt(lang, 'n_outNone') : '${gt(lang, 'n_out', {'n': name(e.seat)})} (${gRoleName(lang, g.roles[e.seat])})');
      case 'shot':
        out.add('${gt(lang, 'n_shot', {'n': name(e.seat)})} (${gRoleName(lang, g.roles[e.seat])})');
      case 'win':
        out.add(switch (e.seat) {
          0 => gt(lang, 'n_winVillage'),
          1 => gt(lang, 'n_winShadow'),
          _ => gt(lang, 'n_winDeli', {'n': name([for (var i = 0; i < g.count; i++) if (g.roles[i] == GRole.deli) i].first)}),
        });
    }
  }
  if (g.phase == GPhase.hunter && g.hunter >= 0) out.add(gt(lang, 'n_hunter', {'n': name(g.hunter)}));
  return out;
}

class _NarrBox extends StatelessWidget {
  final List<String> lines;
  const _NarrBox(this.lines);

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xD9161530),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x66F2C94C)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(l,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w600, color: Color(0xFFF4EBD6))),
            ),
        ]),
      );
}

Widget _voiceBtn(String lang, bool on, VoidCallback toggle) => IconButton(
      tooltip: gt(lang, 'g_narrator'),
      onPressed: toggle,
      icon: Icon(on ? Icons.record_voice_over : Icons.voice_over_off, color: Colors.white),
    );

// ---------------------------------------------------------------- aynı telefon

/// Aynı telefonda anlatıcılı oyun: cihaz sırayla elden ele geçer; gece
/// rolleri sırayla uyanır, gündüz köy ortak kararını verir.
class GolgeLocal extends StatefulWidget {
  final PartiPlay play;
  final PSettings settings;
  const GolgeLocal({super.key, required this.play, required this.settings});

  @override
  State<GolgeLocal> createState() => _GolgeLocalState();
}

class _GolgeLocalState extends State<GolgeLocal> {
  late final GolgeGame g = GolgeGame.deal(widget.settings.count, widget.play.deck.a);
  String ui = 'reveal';
  int who = 0;
  bool shown = false;
  bool voice = true;
  int logSeen = 0;
  List<String> news = const [];
  int seerTarget = -1;

  PartiPlay get p => widget.play;
  String get lang => p.lang;
  List<String> get names => widget.settings.names;
  String t(String k, [Map<String, Object> a = const {}]) => gt(lang, k, a);

  void _say(String s) {
    if (voice) unawaited(Narrator.say(lang, s));
  }

  @override
  void dispose() {
    unawaited(Narrator.stop());
    super.dispose();
  }

  void _go(String u, {String? speak}) {
    setState(() => ui = u);
    if (speak != null) _say(speak);
  }

  /// Sıradaki gece adımı; gece çözüldüyse haberler.
  void _nextNight() {
    if (g.phase != GPhase.night) return _showNews();
    final actors = g.nightActors.where(g.needsNight).toList();
    GRole? next;
    for (final r in const [GRole.golge, GRole.ebe, GRole.falci]) {
      if (actors.any((s) => g.roles[s] == r)) {
        next = r;
        break;
      }
    }
    switch (next) {
      case GRole.golge:
        _go('act', speak: t('n_shadows'));
      case GRole.ebe:
        _go('act', speak: t('n_ebe'));
      case GRole.falci:
        _go('act', speak: t('n_falci'));
      default:
        _showNews();
    }
  }

  GRole get _actingRole {
    for (final r in const [GRole.golge, GRole.ebe, GRole.falci]) {
      if (g.nightActors.any((s) => g.roles[s] == r && g.needsNight(s))) return r;
    }
    return GRole.koylu;
  }

  void _act(int target) {
    final r = _actingRole;
    p.sfx(Sfx.tap);
    for (final s in g.nightActors.where((s) => g.roles[s] == r && g.needsNight(s)).toList()) {
      g.nightAct(s, target);
    }
    if (r == GRole.falci) {
      setState(() {
        seerTarget = target;
        ui = 'seer';
      });
      return;
    }
    _nextNight();
  }

  void _showNews() {
    final evs = g.log.sublist(logSeen);
    logSeen = g.log.length;
    final lines = gNarrate(lang, g, evs, (i) => names[i]);
    p.sfx(evs.any((e) => (e.kind == 'dawn' || e.kind == 'out') && e.seat >= 0) ? Sfx.lose : Sfx.unlock);
    setState(() {
      news = lines;
      ui = 'news';
    });
    _say(lines.join(' '));
  }

  void _afterNews() {
    switch (g.phase) {
      case GPhase.hunter:
        _go('hunter');
      case GPhase.day:
        _go('day', speak: t('n_day'));
      case GPhase.night:
        _go('night', speak: t('n_night'));
      case GPhase.over:
        _go('end');
    }
  }

  Widget _screen({required Widget head, String? title, String? body, Widget? child, String? button, VoidCallback? onButton}) {
    final c = child, b = button, ti = title, bo = body;
    return ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 24), children: [
      Center(child: head),
      if (ti != null) ...[
        const SizedBox(height: 10),
        Text(ti, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white)),
      ],
      if (bo != null && bo.isNotEmpty) _NarrBox([bo]),
      const SizedBox(height: 10),
      if (c != null) c,
      if (b != null) ...[
        const SizedBox(height: 18),
        BigBtn(label: b, icon: Icons.arrow_forward, color: const Color(0xFFF2C94C), onTap: onButton),
      ],
    ]);
  }

  Widget _icon(IconData i, [Color c = const Color(0xFFF2E6C9)]) => Icon(i, size: 64, color: c);

  @override
  Widget build(BuildContext context) {
    final v = widget.settings;
    final night = ui == 'night' || ui == 'act' || ui == 'seer' || (ui == 'reveal');
    final bar = PBar(
      left: '${pt(lang, 'night')} ${g.night}',
      status: '${pt(lang, 'alive')}: ${g.living.length}/${v.count}',
      extra: [_voiceBtn(lang, voice, () => setState(() => voice = !voice))],
    );
    Widget body;
    switch (ui) {
      case 'reveal':
        if (!shown) {
          body = PassGate(
            lang: lang,
            name: names[who],
            color: PColors.player(who),
            note: pt(lang, 'secretNote'),
            onReady: () => setState(() => shown = true),
          );
        } else {
          final r = g.roles[who];
          final mates = [for (var i = 0; i < v.count; i++) if (r == GRole.golge && g.roles[i] == GRole.golge && i != who) names[i]];
          body = _screen(
            head: RoleToken(role: r, lang: lang),
            body: gRoleDesc(lang, r),
            child: mates.isEmpty ? null : _NarrBox(['${t('g_others')}: ${mates.join(', ')}']),
            button: pt(lang, 'hide'),
            onButton: () {
              setState(() {
                shown = false;
                if (who + 1 < v.count) {
                  who++;
                } else {
                  ui = 'night';
                }
              });
              if (ui == 'night') _say(t('n_night'));
            },
          );
        }
      case 'night':
        body = _screen(head: _icon(Icons.nightlight_round), title: '${pt(lang, 'night')} ${g.night}', body: t('n_night'),
            button: pt(lang, 'next'), onButton: _nextNight);
      case 'act':
        final r = _actingRole;
        final actor = g.nightActors.firstWhere((s) => g.roles[s] == r && g.needsNight(s), orElse: () => -1);
        if (actor < 0) {
          body = const SizedBox();
          WidgetsBinding.instance.addPostFrameCallback((_) => _nextNight());
          break;
        }
        body = _screen(
          head: RoleToken(role: r, lang: lang, size: 80),
          body: t(switch (r) { GRole.golge => 'n_shadows', GRole.ebe => 'n_ebe', _ => 'n_falci' }),
          child: Column(children: [
            Text(t(switch (r) { GRole.golge => 'g_pickShadow', GRole.ebe => 'g_pickEbe', _ => 'g_pickFalci' }),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
            const SizedBox(height: 10),
            SeatPicker(names: names, alive: g.alive, choices: g.nightTargets(actor).toSet(), onPick: _act),
          ]),
        );
      case 'seer':
        final sh = g.seen[seerTarget] ?? false;
        body = _screen(
          head: _icon(sh ? Icons.dark_mode : Icons.agriculture, sh ? gRoleColor(GRole.golge) : gRoleColor(GRole.koylu)),
          title: t(sh ? 'g_isShadow' : 'g_notShadow', {'n': names[seerTarget]}),
          button: pt(lang, 'eyesClosed'),
          onButton: _nextNight,
        );
      case 'news':
        body = _screen(head: _icon(Icons.wb_twilight), child: _NarrBox(news), button: pt(lang, 'next'), onButton: _afterNews);
      case 'hunter':
        body = _screen(
          head: RoleToken(role: GRole.avci, lang: lang, size: 80),
          title: names[g.hunter],
          body: t('n_hunter', {'n': names[g.hunter]}),
          child: Column(children: [
            Text(t('g_pickHunter'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
            const SizedBox(height: 10),
            SeatPicker(names: names, alive: g.alive, choices: g.hunterTargets.toSet(), onPick: (i) {
              g.shoot(g.hunter, i);
              _showNews();
            }),
          ]),
        );
      case 'day':
        body = Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Countdown(key: ValueKey('gday${g.night}'), seconds: v.seconds, sfx: p.sfx, onEnd: () {
              if (mounted && ui == 'day') _go('decide');
            }),
          ),
          Expanded(
            child: _screen(
              head: _icon(Icons.forum),
              title: pt(lang, 'day'),
              body: t('n_day'),
              child: SeatPicker(names: names, alive: g.alive),
              button: pt(lang, 'vote'),
              onButton: () => _go('decide'),
            ),
          ),
        ]);
      case 'decide':
        body = _screen(
          head: _icon(Icons.how_to_vote),
          title: pt(lang, 'vote'),
          body: pt(lang, 'voteNote'),
          child: Column(children: [
            SeatPicker(names: names, alive: g.alive, choices: g.living.toSet(), onPick: (i) {
              g.decide(i);
              _showNews();
            }),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(160, 48)),
              onPressed: () {
                g.decide(-1);
                _showNews();
              },
              icon: const Icon(Icons.handshake),
              label: Text(pt(lang, 'skipVote')),
            ),
          ]),
        );
      default:
        body = _end();
    }
    return GolgeScene(night: night, child: Column(children: [bar, Expanded(child: body)]));
  }

  Widget _end() {
    final v = widget.settings;
    final sc = [for (var i = 0; i < v.count; i++) g.won(i) ? 1 : 0];
    final deli = [for (var i = 0; i < v.count; i++) if (g.roles[i] == GRole.deli) i];
    final head = switch (g.winner) {
      0 => t('n_winVillage'),
      1 => t('n_winShadow'),
      _ => t('n_winDeli', {'n': deli.isEmpty ? '' : names[deli.first]}),
    };
    return ListView(padding: const EdgeInsets.all(18), children: [
      _NarrBox([head]),
      for (var i = 0; i < v.count; i++)
        ListTile(
          leading: Icon(gRoleIcon(g.roles[i]), color: gRoleColor(g.roles[i])),
          title: Text(names[i],
              style: TextStyle(color: Colors.white, decoration: g.alive[i] ? null : TextDecoration.lineThrough)),
          subtitle: Text(gRoleName(lang, g.roles[i]), style: const TextStyle(color: Color(0xFFD8D2E8))),
          trailing: sc[i] > 0 ? const Icon(Icons.emoji_events, color: Color(0xFFF2C94C)) : null,
        ),
      const SizedBox(height: 12),
      BigBtn(label: pt(lang, 'finish'), icon: Icons.flag, color: PColors.good, onTap: () => p.finishScores(names, sc, headline: head)),
    ]);
  }
}

// ---------------------------------------------------------------- çevrimiçi

/// Çevrimiçi masa: herkes kendi telefonunda rolünü görür; gece eylemleri ve
/// gündüz oyları masaya hamle olarak yazılır. Konuşma masanın sohbetinde.
/// Sunucudaki dağıtım sırası (Cloud Functions `golgeDealRoles`): masa başına
/// bir kez sunucunun rastgeleliğiyle üretilir; böylece masayı kuran cihaz
/// tohumu seçerek rol ayarlayamaz. İşlev kapalıysa, dağıtılmamışsa ya da
/// birkaç denemede ulaşılamazsa null (eski tohumlu dağıtım kullanılır).
Future<List<int>?> golgeServerOrder(MatchLink link, {int tries = 4, Duration wait = const Duration(milliseconds: 1500)}) async {
  if (link is! OnlineMatchLink || !ServerApi.purchasesEnabled) return null;
  for (var k = 0; k < tries; k++) {
    try {
      final r = await ServerApi.call('golgeDealRoles', {'matchId': link.m.id});
      final o = r?['order'];
      if (o is List && o.length == 12) {
        final order = [for (final x in o) x is num ? x.toInt() : -1];
        if ((List.of(order)..sort()).join(',') == List.generate(12, (i) => i).join(',')) return order;
        return null;
      }
    } on ServerRejected {
      return null;
    }
    if (k + 1 < tries) await Future<void>.delayed(wait);
  }
  return null;
}

/// Çevrimiçi masanın girişi: önce rol dağıtım sırası sunucudan istenir
/// (kısa bekleme ekranı), sonra masa kurulur.
class GolgeDealGate extends StatefulWidget {
  final PartiPlay play;
  const GolgeDealGate({super.key, required this.play});

  @override
  State<GolgeDealGate> createState() => _GolgeDealGateState();
}

class _GolgeDealGateState extends State<GolgeDealGate> {
  bool _ready = false;
  List<int>? _order;

  @override
  void initState() {
    super.initState();
    final m = widget.play.ctx.match;
    if (m == null || !ServerApi.purchasesEnabled) {
      _ready = true;
    } else {
      unawaited(golgeServerOrder(m).then((o) {
        if (mounted) {
          setState(() {
            _order = o;
            _ready = true;
          });
        }
      }));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return GolgeOnline(play: widget.play, order: _order);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 14),
        Icon(Icons.nightlight_round, color: const Color(0xFFD8D2E8).withValues(alpha: 0.8), size: 32),
      ]),
    );
  }
}

class GolgeOnline extends StatefulWidget {
  final PartiPlay play;

  /// Sunucunun dağıtım sırası; null: maçın ortak tohumundan deste.
  final List<int>? order;
  const GolgeOnline({super.key, required this.play, this.order});

  /// Testler: bu cihazın oyuncusu da botla oynar.
  static bool autoplay = false;

  @override
  State<GolgeOnline> createState() => _GolgeOnlineState();
}

/// Reddedilen (eşzamanlı) hamle sonrası masa yeniden kurulunca aynı niyet
/// yeniden gönderilir: tohum -> hamle.
final Map<int, String> _pending = {};

class _GolgeOnlineState extends State<GolgeOnline> {
  late final MatchLink m = widget.play.ctx.match!;
  late final GolgeGame g = GolgeGame.deal(m.names.length, widget.order ?? widget.play.deck.a);
  StreamSubscription<(int, String)>? _sub;
  Timer? _botTimer;
  String _phaseKey = '';
  int _ticks = 0;
  int logSeen = 0;
  List<String> feed = const [];
  bool voice = true;
  bool showRole = true;
  bool _finished = false;

  PartiPlay get p => widget.play;
  String get lang => p.lang;
  int get me => m.mySeat;
  String name(int i) => p.ctx.seatName(i);
  List<String> get names => [for (var i = 0; i < g.count; i++) name(i)];
  String t(String k, [Map<String, Object> a = const {}]) => gt(lang, k, a);

  @override
  void initState() {
    super.initState();
    for (final (s, mv) in m.history) {
      g.apply(s, mv);
    }
    logSeen = g.log.length;
    feed = gNarrate(lang, g, g.log.length > 3 ? g.log.sublist(g.log.length - 3) : g.log, name);
    _sub = m.moves.listen((e) {
      if (!mounted) return;
      setState(() => g.apply(e.$1, e.$2));
      _changed();
    });
    _botTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) => _bots());
    final pend = _pending[p.seed];
    if (pend != null && g.owes(me)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _send(pend));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _say(g.phase == GPhase.night ? t('n_night') : t('n_day'));
      _changed();
    });
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _botTimer?.cancel();
    unawaited(Narrator.stop());
    super.dispose();
  }

  void _say(String s) {
    if (voice && s.isNotEmpty) unawaited(Narrator.say(lang, s));
  }

  void _send(String move) {
    if (!g.owes(me)) return;
    if (!g.apply(me, move)) return;
    _pending[p.seed] = move;
    p.sfx(Sfx.tap);
    unawaited(m.send(move).catchError((Object _) {}));
    setState(() {});
    _changed();
  }

  /// Ev sahibi, botların ve bağlantısı kopanların hamlelerini gönderir.
  void _bots() {
    if (!mounted || g.phase == GPhase.over) return;
    if (GolgeOnline.autoplay && g.owes(me)) {
      final mv = g.botMove(me, SeededRandom(mixSeed([p.seed, g.night, me, g.phase.index, 7])));
      if (mv != null) _send(mv);
    }
    if (!m.isHost) return;
    final key = '${g.night}-${g.phase.name}-${g.votes.length}-${g.nightActs.length}';
    if (key != _phaseKey) {
      _phaseKey = key;
      _ticks = 0;
    }
    _ticks++;
    // Gündüz botlar biraz bekler (insanlar konuşabilsin).
    if (g.phase == GPhase.day && _ticks < 3) return;
    for (var s = 0; s < g.count; s++) {
      if (s == me) continue;
      final bot = p.ctx.role(s) == SeatRole.ai || m.dropped.contains(s);
      if (!bot || !g.owes(s)) continue;
      final mv = g.botMove(s, SeededRandom(mixSeed([p.seed, g.night, s, g.phase.index, g.votes.length])));
      if (mv == null) continue;
      if (g.apply(s, mv)) {
        unawaited(m.send(mv, asSeat: s).catchError((Object _) {}));
        setState(() {});
        _changed();
      }
      return;
    }
  }

  void _changed() {
    if (!mounted) return;
    if (g.log.length > logSeen) {
      final evs = g.log.sublist(logSeen);
      logSeen = g.log.length;
      final lines = gNarrate(lang, g, evs, name);
      if (g.phase == GPhase.night) lines.add(t('n_night'));
      if (g.phase == GPhase.day && !evs.any((e) => e.kind == 'win')) lines.add(t('n_day'));
      setState(() => feed = lines);
      _say(lines.join(' '));
      p.sfx(evs.any((e) => e.seat >= 0 && e.kind != 'win') ? Sfx.lose : Sfx.unlock);
    }
    if (!g.owes(me)) _pending.remove(p.seed);
    if (g.phase == GPhase.over && !_finished) {
      _finished = true;
      final ws = [for (var i = 0; i < g.count; i++) if (g.won(i)) i];
      unawaited(m.finish(ws.isEmpty ? -1 : ws.first, iWon: g.won(me)).catchError((Object _) {}));
    }
  }

  String _prompt() {
    if (!g.isAlive(me) && g.phase != GPhase.over) return t('g_dead');
    switch (g.phase) {
      case GPhase.night:
        if (!g.needsNight(me)) return g.nightActs.containsKey(me) ? t('g_wait') : t('n_night');
        return t(switch (g.roles[me]) { GRole.golge => 'g_pickShadow', GRole.ebe => 'g_pickEbe', _ => 'g_pickFalci' });
      case GPhase.day:
        return g.needsVote(me) ? pt(lang, 'voteNote') : t('g_voted');
      case GPhase.hunter:
        return g.hunter == me ? t('g_pickHunter') : t('n_hunter', {'n': name(g.hunter)});
      case GPhase.over:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = g.roles[me];
    final night = g.phase == GPhase.night;
    Set<int> choices = const {};
    void Function(int)? onPick;
    if (g.isAlive(me) || (g.phase == GPhase.hunter && g.hunter == me)) {
      if (g.needsNight(me)) {
        choices = g.nightTargets(me).toSet();
        onPick = (i) => _send('n:$i');
      } else if (g.needsVote(me)) {
        choices = {for (final i in g.living) if (i != me) i};
        onPick = (i) => _send('v:$i');
      } else if (g.phase == GPhase.hunter && g.hunter == me) {
        choices = g.hunterTargets.toSet();
        onPick = (i) => _send('h:$i');
      }
    }
    final mates = [for (var i = 0; i < g.count; i++) if (role == GRole.golge && g.roles[i] == GRole.golge && i != me) i];
    final seenLines = [
      if (role == GRole.falci)
        for (final e in g.seen.entries) t(e.value ? 'g_isShadow' : 'g_notShadow', {'n': name(e.key)})
    ];
    final bar = PBar(
      left: night ? '${pt(lang, 'night')} ${g.night}' : pt(lang, 'day'),
      status: '${pt(lang, 'alive')}: ${g.living.length}/${g.count}',
      extra: [_voiceBtn(lang, voice, () => setState(() => voice = !voice))],
    );
    final Widget body;
    if (g.phase == GPhase.over) {
      final sc = [for (var i = 0; i < g.count; i++) g.won(i) ? 1 : 0];
      body = ListView(padding: const EdgeInsets.all(16), children: [
        _NarrBox(feed),
        for (var i = 0; i < g.count; i++)
          ListTile(
            leading: Icon(gRoleIcon(g.roles[i]), color: gRoleColor(g.roles[i])),
            title: Text(name(i), style: TextStyle(color: Colors.white, decoration: g.alive[i] ? null : TextDecoration.lineThrough)),
            subtitle: Text(gRoleName(lang, g.roles[i]), style: const TextStyle(color: Color(0xFFD8D2E8))),
            trailing: sc[i] > 0 ? const Icon(Icons.emoji_events, color: Color(0xFFF2C94C)) : null,
          ),
        BigBtn(
          label: pt(lang, 'finish'),
          icon: Icons.flag,
          color: PColors.good,
          onTap: () => p.finishScores(names, sc, headline: feed.isEmpty ? null : feed.last),
        ),
      ]);
    } else {
      body = ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 20), children: [
        // Rol kartı: dokununca gizlenir (yanındakiler görmesin).
        GestureDetector(
          onTap: () => setState(() => showRole = !showRole),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xCC14132C), borderRadius: BorderRadius.circular(18)),
            child: showRole
                ? Row(children: [
                    RoleToken(role: role, lang: lang, size: 56),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(gRoleDesc(lang, role), style: const TextStyle(fontSize: 15, color: Color(0xFFF4EBD6))),
                    ),
                  ])
                : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.visibility_off, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(pt(lang, 'ready'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ]),
          ),
        ),
        if (showRole && mates.isNotEmpty)
          _NarrBox([
            '${t('g_others')}: ${[for (final i in mates) '${name(i)}${g.nightActs[i] != null ? ' → ${name(g.nightActs[i]!)}' : ''}'].join(', ')}'
          ]),
        if (showRole && seenLines.isNotEmpty) _NarrBox(seenLines),
        if (feed.isNotEmpty) _NarrBox(feed),
        const SizedBox(height: 6),
        Text(_prompt(),
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
        const SizedBox(height: 10),
        SeatPicker(
          names: names,
          alive: g.alive,
          choices: choices,
          tally: g.phase == GPhase.day ? g.tally : const {},
          highlight: me,
          onPick: onPick,
        ),
        if (g.needsVote(me)) ...[
          const SizedBox(height: 12),
          Center(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(160, 48)),
              onPressed: () => _send('v:-1'),
              icon: const Icon(Icons.do_not_disturb_on_outlined),
              label: Text(t('g_abstain')),
            ),
          ),
        ],
      ]);
    }
    return GolgeScene(night: night, child: Column(children: [bar, Expanded(child: body)]));
  }
}
