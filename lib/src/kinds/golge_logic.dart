// Köylüler ve Gölgeler: gizli rollü sosyal çıkarım oyununun saf kuralları.
// Aynı telefonda (anlatıcı eşliğinde) ve çevrimiçi masada aynı durum makinesi
// kullanılır; çevrimiçi hamleler kısa metinlerdir: 'n:<hedef>' gece eylemi,
// 'v:<hedef>' gündüz oyu (-1 çekimser), 'h:<hedef>' avcının son atışı.
import 'package:studio_core/core/rng.dart';

/// Roller. Gölgeler gece birini köyden kaçırır; köy gündüz oylamayla
/// gölgeleri bulmaya çalışır.
enum GRole {
  /// Özel gücü yok; konuşur, oy verir.
  koylu,

  /// Gece kurban seçer; birden çoksa birbirini tanır.
  golge,

  /// Her gece birini korur (aynı kişiyi art arda iki gece koruyamaz).
  ebe,

  /// Her gece birinin gölge olup olmadığını öğrenir.
  falci,

  /// Köyden ayrılırken (gece ya da gündüz) bir kişiyi yanında götürür.
  avci,

  /// Gündüz oylamayla köyden çıkarılırsa tek başına kazanır.
  deli,

  /// Gündüz oyu iki sayılır.
  muhtar,
}

/// Rolün takımı: 0 köy, 1 gölge, 2 deli (tek başına).
int gTeam(GRole r) => r == GRole.golge ? 1 : (r == GRole.deli ? 2 : 0);

/// [n] kişilik masa için rol dizisi (dağıtım öncesi). 5–12 kişi.
List<GRole> golgeRoles(int n) {
  final shadows = n <= 6 ? 1 : (n <= 9 ? 2 : 3);
  final r = <GRole>[
    for (var i = 0; i < shadows; i++) GRole.golge,
    GRole.ebe,
    if (n >= 6) GRole.falci,
    if (n >= 7) GRole.avci,
    if (n >= 8) GRole.deli,
    if (n >= 10) GRole.muhtar,
  ];
  while (r.length < n) {
    r.add(GRole.koylu);
  }
  return r;
}

/// Oyunun evresi.
enum GPhase { night, hunter, day, over }

/// Anlatıcının ve ekranın okuduğu olay.
class GEvent {
  /// 'dawn' (gece sonucu, seat = giden ya da -1), 'saved' (ebe kurtardı),
  /// 'out' (oylamayla çıkan, -1 kimse), 'shot' (avcının götürdüğü),
  /// 'win' (seat = kazanan takım: 0 köy, 1 gölge, 2 deli).
  final String kind;
  final int seat;
  final int night;
  const GEvent(this.kind, this.seat, this.night);
  @override
  String toString() => '$kind:$seat@$night';
}

class GolgeGame {
  final List<GRole> roles;
  late final List<bool> alive = List.filled(roles.length, true);
  GPhase phase = GPhase.night;
  int night = 1;

  /// Gece eylemleri (koltuk -> hedef).
  final Map<int, int> nightActs = {};

  /// Gündüz oyları (koltuk -> hedef, -1 çekimser).
  final Map<int, int> votes = {};

  /// Ebe'nin bir önceki gece koruduğu kişi.
  int lastHealed = -1;

  /// Falcı'nın öğrendikleri (hedef -> gölge mi).
  final Map<int, bool> seen = {};

  /// Son atışını bekleyen avcı; sonra dönülecek evre.
  int hunter = -1;
  GPhase _afterHunter = GPhase.day;

  /// Kazanan: -1 sürüyor, 0 köy, 1 gölge, 2 deli.
  int winner = -1;
  final List<GEvent> log = [];

  GolgeGame(this.roles);

  /// Tohumlanmış dağıtım: [order], 0..11 karışık sıra (destenin listesi).
  factory GolgeGame.deal(int n, List<int> order) {
    final base = golgeRoles(n);
    final seats = [for (final x in order) if (x < n) x];
    final r = List<GRole>.filled(n, GRole.koylu);
    for (var k = 0; k < n; k++) {
      r[seats[k]] = base[k];
    }
    return GolgeGame(r);
  }

  int get count => roles.length;
  List<int> get living => [for (var i = 0; i < count; i++) if (alive[i]) i];
  bool isAlive(int s) => s >= 0 && s < count && alive[s];

  /// Bu gece eylemi olan yaşayan koltuklar.
  List<int> get nightActors => [
        for (final i in living)
          if ((roles[i] == GRole.golge || roles[i] == GRole.ebe || roles[i] == GRole.falci) && nightTargets(i).isNotEmpty) i
      ];

  bool needsNight(int s) => phase == GPhase.night && nightActors.contains(s) && !nightActs.containsKey(s);

  /// [s] koltuğunun bu gece seçebileceği hedefler.
  List<int> nightTargets(int s) {
    switch (roles[s]) {
      case GRole.golge:
        return [for (final i in living) if (roles[i] != GRole.golge) i];
      case GRole.ebe:
        return [for (final i in living) if (i != lastHealed) i];
      case GRole.falci:
        return [for (final i in living) if (i != s && !seen.containsKey(i)) i];
      default:
        return const [];
    }
  }

  bool get nightDone => phase == GPhase.night && nightActors.every(nightActs.containsKey);

  /// Gölgelerin ortak kurbanı: en çok seçilen; eşitlikte en küçük koltuklu
  /// gölgenin seçimi.
  int get shadowTarget {
    final tally = <int, int>{};
    var first = -1;
    for (final s in nightActors) {
      if (roles[s] != GRole.golge) continue;
      final t = nightActs[s];
      if (t == null) continue;
      if (first < 0) first = t;
      tally[t] = (tally[t] ?? 0) + 1;
    }
    if (tally.isEmpty) return -1;
    final best = tally.values.reduce((a, b) => a > b ? a : b);
    final top = [for (final e in tally.entries) if (e.value == best) e.key];
    return top.length == 1 ? top.first : (top.contains(first) ? first : top.first);
  }

  /// Gece eylemi; geçersizse false.
  bool nightAct(int s, int target) {
    if (!needsNight(s) || !nightTargets(s).contains(target)) return false;
    nightActs[s] = target;
    if (roles[s] == GRole.falci) seen[target] = roles[target] == GRole.golge;
    if (nightDone) _resolveNight();
    return true;
  }

  void _resolveNight() {
    final victim = shadowTarget;
    var healed = -1;
    for (final s in nightActors) {
      if (roles[s] == GRole.ebe) healed = nightActs[s] ?? -1;
    }
    lastHealed = healed;
    nightActs.clear();
    if (victim >= 0 && victim == healed) {
      log.add(GEvent('saved', victim, night));
      log.add(GEvent('dawn', -1, night));
    } else {
      log.add(GEvent('dawn', victim, night));
      if (victim >= 0) alive[victim] = false;
    }
    if (_checkWin()) return;
    if (victim >= 0 && victim != healed && roles[victim] == GRole.avci) {
      hunter = victim;
      _afterHunter = GPhase.day;
      phase = GPhase.hunter;
      return;
    }
    phase = GPhase.day;
    votes.clear();
  }

  // ------------------------------------------------------------ gündüz

  bool needsVote(int s) => phase == GPhase.day && isAlive(s) && !votes.containsKey(s);
  bool get voteDone => phase == GPhase.day && living.every(votes.containsKey);

  /// Gündüz oyu ([target] -1: çekimser).
  bool vote(int s, int target) {
    if (!needsVote(s)) return false;
    if (target != -1 && (!isAlive(target) || target == s)) return false;
    votes[s] = target;
    if (voteDone) _resolveVote();
    return true;
  }

  /// Oy sayımı (muhtarın oyu iki); [votes] tamamlanmadan da sorulabilir.
  Map<int, int> get tally {
    final t = <int, int>{};
    votes.forEach((s, v) {
      if (v < 0) return;
      t[v] = (t[v] ?? 0) + (roles[s] == GRole.muhtar ? 2 : 1);
    });
    return t;
  }

  /// Oylamanın sonucu: en çok oy alan; eşitlik ya da çoğunluk çekimserse -1.
  int get voteLeader {
    final t = tally;
    if (t.isEmpty) return -1;
    final best = t.values.reduce((a, b) => a > b ? a : b);
    final top = [for (final e in t.entries) if (e.value == best) e.key];
    if (top.length != 1) return -1;
    var abstain = 0;
    votes.forEach((s, v) {
      if (v < 0) abstain += roles[s] == GRole.muhtar ? 2 : 1;
    });
    return best > abstain ? top.first : -1;
  }

  void _resolveVote() => _exile(voteLeader);

  /// Aynı telefonda: köy ortak kararını tek dokunuşla verir (-1 kimse).
  void decide(int target) {
    if (phase != GPhase.day) return;
    _exile(isAlive(target) ? target : -1);
  }

  void _exile(int out) {
    votes.clear();
    log.add(GEvent('out', out, night));
    if (out >= 0) {
      alive[out] = false;
      if (roles[out] == GRole.deli) {
        _win(2);
        return;
      }
    }
    if (_checkWin()) return;
    if (out >= 0 && roles[out] == GRole.avci) {
      hunter = out;
      _afterHunter = GPhase.night;
      phase = GPhase.hunter;
      return;
    }
    _nextNight();
  }

  void _nextNight() {
    night++;
    phase = GPhase.night;
    nightActs.clear();
  }

  // ------------------------------------------------------------ avcı

  List<int> get hunterTargets => [for (final i in living) if (i != hunter) i];

  bool shoot(int s, int target) {
    if (phase != GPhase.hunter || s != hunter || !hunterTargets.contains(target)) return false;
    alive[target] = false;
    log.add(GEvent('shot', target, night));
    hunter = -1;
    if (_checkWin()) return true;
    if (_afterHunter == GPhase.day) {
      phase = GPhase.day;
      votes.clear();
    } else {
      _nextNight();
    }
    return true;
  }

  // ------------------------------------------------------------ bitiş

  bool _checkWin() {
    var sh = 0, other = 0;
    for (final i in living) {
      if (roles[i] == GRole.golge) {
        sh++;
      } else {
        other++;
      }
    }
    if (sh == 0) return _win(0);
    if (sh >= other) return _win(1);
    return false;
  }

  bool _win(int team) {
    winner = team;
    phase = GPhase.over;
    log.add(GEvent('win', team, night));
    return true;
  }

  /// Koltuk kazanan takımda mı.
  bool won(int s) => winner >= 0 && gTeam(roles[s]) == winner;

  // ------------------------------------------------------------ çevrimiçi

  /// Çevrimiçi hamleyi uygular; geçersiz/eski hamle sessizce yok sayılır.
  bool apply(int seat, String move) {
    final p = move.split(':');
    if (p.length != 2) return false;
    final t = int.tryParse(p[1]);
    if (t == null) return false;
    return switch (p[0]) {
      'n' => nightAct(seat, t),
      'v' => vote(seat, t),
      'h' => shoot(seat, t),
      _ => false,
    };
  }

  /// Bu koltuğun şu an göndermesi gereken bir hamle var mı.
  bool owes(int s) => needsNight(s) || needsVote(s) || (phase == GPhase.hunter && s == hunter);

  /// Bot hamlesi (yalnız açık bilgi ve kendi rolünün bildikleriyle).
  String? botMove(int s, SeededRandom r) {
    if (!owes(s)) return null;
    T pick<T>(List<T> l) => l[r.nextInt(l.length)];
    switch (phase) {
      case GPhase.night:
        final ts = nightTargets(s);
        if (ts.isEmpty) return null;
        if (roles[s] == GRole.golge) {
          // Diğer gölgeler seçtiyse onlara katıl.
          for (final o in nightActors) {
            final x = nightActs[o];
            if (o != s && roles[o] == GRole.golge && x != null && ts.contains(x)) return 'n:$x';
          }
        }
        if (roles[s] == GRole.ebe && r.nextInt(3) == 0 && ts.contains(s)) return 'n:$s';
        return 'n:${pick(ts)}';
      case GPhase.day:
        final others = [for (final i in living) if (i != s) i];
        if (roles[s] == GRole.golge) {
          final ok = [for (final i in others) if (roles[i] != GRole.golge) i];
          return 'v:${ok.isEmpty ? -1 : pick(ok)}';
        }
        if (roles[s] == GRole.falci) {
          for (final i in others) {
            if (seen[i] == true) return 'v:$i';
          }
        }
        // Çoğunluğun arkasına geç, yoksa rastgele ya da çekimser.
        final lead = voteLeader;
        if (lead >= 0 && lead != s && r.nextInt(3) > 0) return 'v:$lead';
        if (r.nextInt(4) == 0) return 'v:-1';
        return 'v:${pick(others)}';
      case GPhase.hunter:
        final ts = hunterTargets;
        return ts.isEmpty ? null : 'h:${pick(ts)}';
      case GPhase.over:
        return null;
    }
  }
}
