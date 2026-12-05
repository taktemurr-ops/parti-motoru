// Köylüler ve Gölgeler: çevrimiçi masada bir koltuğun gördüğü.
//
// İki kaynak var:
//  * [LocalSeatView]: cihaz içi tam oyun (sunucu işlevi yoksa geri dönüş;
//    roller tohumdan dağıtılır, bu yüzden masadaki cihazlarda bilinir).
//  * [ServerSeatView]: sunucunun (Cloud Functions golgeAct) masaya yazdığı
//    açık özet ('G{json}', koltuk -1) ve yalnız bu koltuğa dönen özel bilgi.
//    Cihaz yalnız kendi rolünü, rolünün bildiklerini ve ölenlerin rolünü bilir.
import 'dart:convert';

import 'golge_logic.dart';

abstract class GolgeSeatView {
  /// Bu cihazın koltuğu.
  int get me;
  int get count;
  List<bool> get alive;
  GPhase get phase;
  int get night;
  List<GEvent> get log;

  /// Gündüz oyları (koltuk -> hedef, -1 çekimser).
  Map<int, int> get votes;

  /// Ekrandaki oy sayımı.
  Map<int, int> get tally;
  int get hunter;
  int get winner;

  /// Koltuğun rolü; bilinmiyorsa null (sunucu modunda yaşayan başkaları).
  GRole? roleOf(int s);

  /// Kendi rolü (sunucu modunda ilk özel bilgiyle gelir).
  GRole get myRole;

  bool get needsNight;
  List<int> get nightTargets;
  bool get actedTonight;
  bool get needsVote;

  /// Gölgeyse diğer gölgeler.
  List<int> get mates;

  /// Diğer gölgenin bu geceki seçimi.
  int? matePick(int s);

  /// Falcıysa öğrendikleri (hedef -> gölge mi).
  Map<int, bool> get seen;

  List<int> get living => [for (var i = 0; i < count; i++) if (alive[i]) i];
  bool isAlive(int s) => s >= 0 && s < count && alive[s];
  List<int> get hunterTargets => [for (final i in living) if (i != hunter) i];
  bool get hunterMine => phase == GPhase.hunter && hunter == me;
  bool get owes => needsNight || needsVote || hunterMine;

  bool won(int s) {
    final r = roleOf(s);
    return winner >= 0 && r != null && gTeam(r) == winner;
  }
}

/// Cihaz içi tam oyun üzerinden görünüm.
class LocalSeatView extends GolgeSeatView {
  final GolgeGame g;
  @override
  final int me;
  LocalSeatView(this.g, this.me);

  @override
  int get count => g.count;
  @override
  List<bool> get alive => g.alive;
  @override
  GPhase get phase => g.phase;
  @override
  int get night => g.night;
  @override
  List<GEvent> get log => g.log;
  @override
  Map<int, int> get votes => g.votes;
  @override
  Map<int, int> get tally => g.tally;
  @override
  int get hunter => g.hunter;
  @override
  int get winner => g.winner;
  @override
  GRole? roleOf(int s) => g.roles[s];
  @override
  GRole get myRole => g.roles[me];
  @override
  bool get needsNight => g.needsNight(me);
  @override
  List<int> get nightTargets => g.nightTargets(me);
  @override
  bool get actedTonight => g.nightActs.containsKey(me);
  @override
  bool get needsVote => g.needsVote(me);
  @override
  bool get hunterMine => g.phase == GPhase.hunter && g.hunter == me;
  @override
  List<int> get mates => [
        if (g.roles[me] == GRole.golge)
          for (var i = 0; i < g.count; i++) if (i != me && g.roles[i] == GRole.golge) i
      ];
  @override
  int? matePick(int s) => g.nightActs[s];
  @override
  Map<int, bool> get seen => g.roles[me] == GRole.falci ? g.seen : const {};
}

GPhase? _phase(Object? s) => switch (s) {
      'night' => GPhase.night,
      'hunter' => GPhase.hunter,
      'day' => GPhase.day,
      'over' => GPhase.over,
      _ => null,
    };

int _int(Object? x, [int d = -1]) => x is num ? x.toInt() : d;

GRole? _role(Object? x) {
  final i = _int(x);
  return i >= 0 && i < GRole.values.length ? GRole.values[i] : null;
}

/// Sunucunun açık özeti ve bu koltuğun özel bilgisi üzerinden görünüm.
class ServerSeatView extends GolgeSeatView {
  @override
  final int me;
  @override
  final int count;
  @override
  late List<bool> alive = List.filled(count, true);
  @override
  GPhase phase = GPhase.night;
  @override
  int night = 1;
  @override
  List<GEvent> log = const [];
  Map<int, int> _votes = const {};
  @override
  int hunter = -1;
  @override
  int winner = -1;
  final Map<int, GRole> revealed = {};

  // Özel bilgi.
  GRole? _myRole;
  @override
  List<int> mates = const [];
  Map<int, int> _picks = const {};
  @override
  Map<int, bool> seen = const {};
  int lastHealed = -1;

  /// Özel bilginin alındığı gece ve evre.
  int privNight = 0;
  GPhase? privPhase;
  bool _acted = false;

  // Gönderilen, sunucudan henüz dönmemiş hamleler.
  int _sentNight = -1;
  (int, int)? _sentVote; // (gece, hedef)
  int _sentShot = -1; // avcı atışının gecesi

  ServerSeatView(this.me, this.count);

  /// Masadaki hamle sunucunun özeti mi.
  static bool isPublic(int seat, String move) => seat < 0 && move.startsWith('G');

  /// Açık özet; tanınmazsa false.
  bool applyPublic(String move) {
    if (!move.startsWith('G')) return false;
    final Object? j;
    try {
      j = jsonDecode(move.substring(1));
    } on FormatException {
      return false;
    }
    if (j is! Map) return false;
    final ph = _phase(j['ph']);
    final al = j['al'];
    if (ph == null || al is! List || al.length != count) return false;
    phase = ph;
    night = _int(j['nt'], 1);
    alive = [for (final a in al) a == 1 || a == true];
    hunter = _int(j['hu']);
    winner = _int(j['w']);
    _votes = {
      for (final e in (j['vt'] as List?) ?? const [])
        if (e is List && e.length == 2) _int(e[0]): _int(e[1])
    };
    log = [
      for (final e in (j['ev'] as List?) ?? const [])
        if (e is List && e.length == 3) GEvent('${e[0]}', _int(e[1]), _int(e[2], 0))
    ];
    final rv = j['rv'];
    if (rv is Map) {
      rv.forEach((k, v) {
        final s = int.tryParse('$k'), r = _role(v);
        if (s != null && r != null) revealed[s] = r;
      });
    }
    if (_sentVote != null && (phase != GPhase.day || _sentVote!.$1 != night || _votes.containsKey(me))) _sentVote = null;
    if (_sentShot >= 0 && phase != GPhase.hunter) _sentShot = -1;
    return true;
  }

  /// golgeAct yanıtındaki 'me'.
  void applyPrivate(Map<Object?, Object?> j) {
    final r = _role(j['role']);
    if (r != null) _myRole = r;
    privNight = _int(j['night'], privNight);
    privPhase = _phase(j['ph']) ?? privPhase;
    _acted = j['acted'] == true;
    final ms = j['mates'];
    if (ms is List) mates = [for (final x in ms) _int(x)];
    final ps = j['picks'];
    if (ps is List) {
      _picks = {
        for (final e in ps)
          if (e is List && e.length == 2) _int(e[0]): _int(e[1])
      };
    }
    final sn = j['seen'];
    if (sn is List) {
      seen = {
        for (final e in sn)
          if (e is List && e.length == 2) _int(e[0]): e[1] == true
      };
    }
    if (j.containsKey('lastHealed')) lastHealed = _int(j['lastHealed']);
  }

  bool get hasRole => _myRole != null;

  @override
  GRole get myRole => _myRole ?? GRole.koylu;

  @override
  GRole? roleOf(int s) => s == me ? _myRole : revealed[s];

  /// Bu gece için özel bilgi taze mi (yoksa önce 'state' istenmeli).
  bool get privateFresh => privPhase == GPhase.night && privNight == night;

  bool get actorRole => myRole == GRole.golge || myRole == GRole.ebe || myRole == GRole.falci;

  @override
  List<int> get nightTargets {
    switch (_myRole) {
      case GRole.golge:
        return [for (final i in living) if (i != me && !mates.contains(i)) i];
      case GRole.ebe:
        return [for (final i in living) if (i != lastHealed) i];
      case GRole.falci:
        return [for (final i in living) if (i != me && !seen.containsKey(i)) i];
      default:
        return const [];
    }
  }

  @override
  bool get actedTonight => _sentNight == night || (privateFresh && _acted);

  @override
  bool get needsNight =>
      phase == GPhase.night && isAlive(me) && actorRole && privateFresh && !actedTonight && nightTargets.isNotEmpty;

  @override
  Map<int, int> get votes {
    final sv = _sentVote;
    if (sv == null || _votes.containsKey(me)) return _votes;
    return {..._votes, me: sv.$2};
  }

  /// Ekranda herkesin oyu bir sayılır (muhtarın kim olduğu açılmasın);
  /// sonuç sunucuda muhtarın çift oyuyla hesaplanır.
  @override
  Map<int, int> get tally {
    final t = <int, int>{};
    votes.forEach((s, v) {
      if (v >= 0) t[v] = (t[v] ?? 0) + 1;
    });
    return t;
  }

  @override
  bool get needsVote => phase == GPhase.day && isAlive(me) && !votes.containsKey(me);

  @override
  bool get hunterMine => phase == GPhase.hunter && hunter == me && _sentShot != night;

  @override
  int? matePick(int s) => phase == GPhase.night && privateFresh ? _picks[s] : null;

  /// Hamle gönderildi (yanıt beklenirken düğmeler kapanır).
  void sent(String op, int target) {
    switch (op) {
      case 'n':
        _sentNight = night;
      case 'v':
        _sentVote = (night, target);
      case 'h':
        _sentShot = night;
    }
  }

  /// Hamle sunucuya ulaşmadı ya da reddedildi.
  void unsent() {
    _sentNight = -1;
    _sentVote = null;
    _sentShot = -1;
  }
}
