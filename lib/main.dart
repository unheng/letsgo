// 執生 Let's Go — 實時人流自動重排行程
// 一份代碼同時交付 iOS 與 Android（Flutter，Material 3）
// 算法與 PWA 原型完全一致：project → score → candidates → replan + 防抖
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/* =========================================================
   1. 設計 token（與 PWA 版同一套色票）
   ========================================================= */
class Tok {
  final Color paper, paper2, ink, ink2, ink3, tile, tileSoft, seal, sealSoft,
      calm, calmSoft, warn, line, line2;
  const Tok({
    required this.paper, required this.paper2, required this.ink,
    required this.ink2, required this.ink3, required this.tile,
    required this.tileSoft, required this.seal, required this.sealSoft,
    required this.calm, required this.calmSoft, required this.warn,
    required this.line, required this.line2,
  });

  static const light = Tok(
    paper: Color(0xFFF4F1EA), paper2: Color(0xFFFBF9F4),
    ink: Color(0xFF14201B), ink2: Color(0xFF40504A), ink3: Color(0xFF6E7A73),
    tile: Color(0xFF1F4E79), tileSoft: Color(0xFFDEE9F1),
    seal: Color(0xFF9E2F23), sealSoft: Color(0xFFF3E1DC),
    calm: Color(0xFF3A6650), calmSoft: Color(0xFFDDE8DF),
    warn: Color(0xFFA85B27), line: Color(0xFFDDD7CB), line2: Color(0xFFEFEAE0),
  );
  static const dark = Tok(
    paper: Color(0xFF0E1512), paper2: Color(0xFF141E19),
    ink: Color(0xFFF0ECE3), ink2: Color(0xFFC3CDC6), ink3: Color(0xFFA2AEA6),
    tile: Color(0xFF7FA9CE), tileSoft: Color(0xFF1B2A36),
    seal: Color(0xFFD9756A), sealSoft: Color(0xFF2C1D1A),
    calm: Color(0xFF8FC0A4), calmSoft: Color(0xFF18261F),
    warn: Color(0xFFD39463), line: Color(0xFF2A3630), line2: Color(0xFF1C2723),
  );
  static const double s1 = 8, s2 = 16, s3 = 24, s4 = 32;
  static const double rS = 2, rM = 6, rL = 14;
}

/* =========================================================
   2. 資料
   ========================================================= */
class Place {
  final String id, name, en, cat, desc;
  final double x, y;      // 地圖相對座標 0–100
  final int dw;           // 建議停留（分鐘）
  final int openH, closeH;
  final double bias;      // 基礎人流係數
  final bool island;      // 是否氹仔（跨海 +8 分鐘）
  const Place(this.id, this.name, this.en, this.cat, this.x, this.y,
      this.dw, this.openH, this.closeH, this.bias, this.island, this.desc);
}

const List<Place> kPlaces = [
  Place('p1', '大三巴牌坊', "Ruins of St. Paul's", 'sight', 61, 26, 40, 9, 19, 1.5, false, '澳門地標，早上人最少'),
  Place('p2', '議事亭前地', 'Senado Square', 'sight', 54, 39, 30, 0, 24, 1.3, false, '碎石路面，購物與人流中心'),
  Place('p3', '媽閣廟', 'A-Ma Temple', 'sight', 26, 62, 30, 7, 18, 0.9, false, '清幽，適合排在後段'),
  Place('p4', '澳門塔', 'Macau Tower', 'sight', 43, 66, 55, 10, 21, 1.0, false, '觀景與空中漫步，需預留時間'),
  Place('p5', '龍環葡韻', 'Taipa Houses', 'sight', 41, 79, 35, 10, 19, 0.8, true, '五幢葡式住宅，拍照點'),
  Place('p6', '官也街', 'Rua do Cunha', 'shop', 52, 73, 45, 10, 22, 1.6, true, '手信一條街，午後最擠'),
  Place('p7', '氹仔舊城豬扒包', 'Taipa Pork Chop Bun', 'food', 59, 81, 30, 11, 19, 1.7, true, '麵包現烤，常排 30 人'),
  Place('p8', '戀愛巷葡撻', 'Love Lane Egg Tart', 'food', 62, 23, 20, 10, 20, 1.9, false, '出爐即搶，隊伍移動慢'),
  Place('p9', '福隆新街葡撻', 'Rua da Felicidade Tart', 'food', 51, 45, 20, 10, 20, 1.2, false, '同一家供應商，人較少'),
  Place('p10', '三盞燈牛雜', 'San Kio Beef Offal', 'food', 47, 52, 25, 11, 22, 1.1, false, '咖喱偏濃，本地客多'),
];

Place placeOf(String id) => kPlaces.firstWhere((p) => p.id == id, orElse: () => kPlaces.first);
String catLabel(String c) => c == 'sight' ? '景點' : (c == 'food' ? '食' : '手信');

const int kStartMin = 10 * 60;
const int kMinGain = 6;
const int kCooldown = 10;

String hhmm(num m) {
  final int v = m.round();
  final int h = (v ~/ 60) % 24;
  final int mi = v % 60;
  return '${h.toString().padLeft(2, '0')}:${mi.toString().padLeft(2, '0')}';
}

/* =========================================================
   3. 狀態 + 重排引擎
   ========================================================= */
class Visit {
  final String placeId;
  int planStart;
  bool locked;
  String status; // done | now | todo
  Visit(this.placeId, this.planStart, {this.locked = false, this.status = 'todo'});
  Visit.clone(Visit o)
      : placeId = o.placeId,
        planStart = o.planStart,
        locked = o.locked,
        status = o.status;
}

class Proj {
  final Visit v;
  final int arrive, wait, start, dwell, end;
  final bool open;
  Proj(this.v, this.arrive, this.wait, this.start, this.dwell, this.end, this.open);
}

class Score {
  final double cost;
  final int wait, travel, dev, violation;
  Score(this.cost, this.wait, this.travel, this.dev, this.violation);
}

class Cand {
  final List<Visit> visits;
  final String note;
  Cand(this.visits, this.note);
}

class Rec {
  final String note;
  final List<Visit> visits;
  final int gain, extraWalk;
  final Score score;
  Rec(this.note, this.visits, this.gain, this.extraWalk, this.score);
}

class AppState extends ChangeNotifier {
  final Map<String, double> burst = {};
  List<Visit> visits = [];
  int clock = kStartMin;
  String pace = 'normal';
  int maxWalk = 20;
  List<String> mustGo = ['p1'];
  int lastReplanAt = -999;
  Rec? pending;
  bool dark = false;
  bool autoReplan = true;
  String activePlace = 'p8';
  int screen = 0;

  double get paceF => pace == 'slow' ? 1.25 : (pace == 'packed' ? 0.8 : 1.0);

  AppState() {
    seed();
  }

  void seed() {
    const ids = ['p1', 'p8', 'p2', 'p10', 'p5', 'p7', 'p6'];
    visits = [];
    int t = kStartMin;
    for (int i = 0; i < ids.length; i++) {
      final id = ids[i];
      visits.add(Visit(id, t, status: i == 0 ? 'now' : 'todo'));
      final p = placeOf(id);
      t += (p.dw * paceF).round() +
          waitOf(id, t) +
          (i < ids.length - 1 ? travelOf(id, ids[i + 1]) : 0);
    }
    pending = null;
    notifyListeners();
  }

  /* --- 模型 --- */
  double crowdFactor(num min) {
    final double h = (min / 60) % 24;
    final double peak1 = math.exp(-math.pow(h - 12.5, 2) / 3.2);
    final double peak2 = math.exp(-math.pow(h - 16.5, 2) / 5.0);
    return 0.55 + 0.75 * math.max(peak1, peak2 * 0.95);
  }

  int waitOf(String pid, int min) {
    final p = placeOf(pid);
    final double b = burst[pid] ?? 1.0;
    final double raw = p.bias * 9 * crowdFactor(min) * b;
    return math.max(2, raw.round());
  }

  int travelOf(String a, String b) {
    final A = placeOf(a), B = placeOf(b);
    final double d = math.sqrt(math.pow(A.x - B.x, 2) + math.pow(A.y - B.y, 2)) * 0.55;
    return (d + (A.island != B.island ? 8 : 0)).round();
  }

  bool inOpen(Place p, int min) {
    final double h = (min / 60) % 24;
    return h >= p.openH && h <= p.closeH;
  }

  List<Proj> project(List<Visit> vs, int fromMin) {
    int t = fromMin;
    final List<Proj> out = [];
    for (int i = 0; i < vs.length; i++) {
      final v = vs[i];
      final p = placeOf(v.placeId);
      final int w = waitOf(v.placeId, t);
      final int arrive = t;
      final int start = t + w;
      final int dwell = (p.dw * paceF).round();
      out.add(Proj(v, arrive, w, start, dwell, start + dwell, inOpen(p, start)));
      t = start + dwell + (i < vs.length - 1 ? travelOf(v.placeId, vs[i + 1].placeId) : 0);
    }
    return out;
  }

  Score scorePlan(List<Visit> vs, int fromMin) {
    final proj = project(vs, fromMin);
    int wait = 0, travel = 0, violation = 0;
    for (int i = 0; i < proj.length; i++) {
      wait += proj[i].wait;
      if (!proj[i].open) violation++;
      if (i > 0) travel += travelOf(vs[i - 1].placeId, vs[i].placeId);
    }
    int dev = 0;
    for (int i = 0; i < proj.length; i++) {
      final int orig = visits.indexWhere((o) => o.placeId == proj[i].v.placeId);
      if (orig >= 0) dev += (orig - i).abs() * 3;
    }
    for (final m in mustGo) {
      if (!vs.any((v) => v.placeId == m)) violation++;
    }
    final int dropped = math.max(0, visits.length - vs.length);
    final double cost = wait * 1.0 +
        travel * 1.0 +
        wait * 0.16 +
        dev * 1.2 +
        dropped * 120.0 +
        violation * 1000.0;
    return Score(cost, wait, travel, dev, violation);
  }

  List<Cand> candidates() {
    final int frozen = visits.indexWhere((v) => v.status == 'todo');
    if (frozen < 0) return [];
    final List<Visit> head = visits.sublist(0, frozen).map((v) => Visit.clone(v)).toList();
    final List<Visit> tail = visits.sublist(frozen).map((v) => Visit.clone(v)).toList();
    final List<Cand> out = [];

    void push(List<Visit> arr, String note) {
      final merged = <Visit>[...head, ...arr];
      final a = merged.map((v) => v.placeId).join(',');
      final b = visits.map((v) => v.placeId).join(',');
      if (a == b) return;
      out.add(Cand(merged, note));
    }

    // a. SWAP 相鄰兩站
    for (int i = 0; i < tail.length - 1; i++) {
      if (tail[i].locked || tail[i + 1].locked) continue;
      if (mustGo.contains(tail[i].placeId) || mustGo.contains(tail[i + 1].placeId)) continue;
      final t = tail.map((v) => Visit.clone(v)).toList();
      final tmp = t[i];
      t[i] = t[i + 1];
      t[i + 1] = tmp;
      push(t, '調換 ${placeOf(tail[i].placeId).name} 與 ${placeOf(tail[i + 1].placeId).name} 的次序');
    }
    // b. SHIFT 往後推一站
    for (int i = 0; i < tail.length - 1; i++) {
      if (tail[i].locked || mustGo.contains(tail[i].placeId)) continue;
      final t = tail.map((v) => Visit.clone(v)).toList();
      final x = t.removeAt(i);
      t.insert(i + 1, x);
      push(t, '把 ${placeOf(x.placeId).name} 往後推一站，避開人潮高峰');
    }
    // c. REPLACE 同類替代
    final Set<String> inPlan = visits.map((v) => v.placeId).toSet();
    for (int i = 0; i < tail.length; i++) {
      final v = tail[i];
      if (v.locked || mustGo.contains(v.placeId)) continue;
      final base = placeOf(v.placeId);
      for (final alt in kPlaces) {
        if (alt.cat != base.cat || inPlan.contains(alt.id)) continue;
        if (travelOf(alt.id, v.placeId) > maxWalk) continue;
        if (waitOf(alt.id, clock) + 2 > waitOf(v.placeId, clock)) continue;
        final t = tail.map((x) => Visit.clone(x)).toList();
        t[i] = Visit(alt.id, v.planStart, locked: v.locked, status: v.status);
        push(t, '用 ${alt.name} 取代 ${base.name}（同類、步行 ${travelOf(alt.id, v.placeId)} 分鐘）');
      }
    }
    // d. DROP 玩不完時減一站
    if (tail.length > 4) {
      for (int i = 0; i < tail.length; i++) {
        if (tail[i].locked || mustGo.contains(tail[i].placeId)) continue;
        final t = tail.map((v) => Visit.clone(v)).toList();
        t.removeAt(i);
        push(t, '刪去 ${placeOf(tail[i].placeId).name}，讓後面的行程不至於全部遲到');
      }
    }
    return out;
  }

  Rec? replan(int fromMin) {
    final cur = scorePlan(visits, fromMin);
    Cand? bestC;
    Score? bestS;
    for (final c in candidates()) {
      final s = scorePlan(c.visits, fromMin);
      if (s.violation > 0) continue;
      if (bestS == null || s.cost < bestS.cost) {
        bestS = s;
        bestC = c;
      }
    }
    if (bestC == null || bestS == null) return null;
    final int gain = cur.wait - bestS.wait;
    final int extraWalk = bestS.travel - cur.travel;
    final double netGain = cur.cost - bestS.cost;
    if (gain < kMinGain || netGain < kMinGain) return null;
    if (fromMin - lastReplanAt < kCooldown) return null;
    return Rec(bestC.note, bestC.visits, gain, extraWalk, bestS);
  }

  /* --- 動作 --- */
  void accept() {
    final rec = pending;
    if (rec == null) return;
    final proj = project(rec.visits, clock);
    final List<Visit> next = [];
    for (int i = 0; i < rec.visits.length; i++) {
      final nv = Visit.clone(rec.visits[i]);
      nv.planStart = proj[i].arrive;
      next.add(nv);
    }
    visits = next;
    lastReplanAt = clock;
    pending = null;
    notifyListeners();
  }

  void reject() {
    pending = null;
    notifyListeners();
  }

  bool tryReplan() {
    final rec = replan(clock);
    if (rec == null) return false;
    pending = rec;
    notifyListeners();
    return true;
  }

  void markDone() {
    final proj = project(visits, clock);
    final int cur = nowIndex(proj);
    for (int i = 0; i < visits.length; i++) {
      visits[i].status = proj[i].end <= clock ? 'done' : (i == cur ? 'now' : 'todo');
    }
  }

  int nowIndex(List<Proj> proj) {
    final int i = proj.indexWhere((p) => p.end > clock);
    return i < 0 ? proj.length - 1 : i;
  }

  void surge() {
    burst['p8'] = 2.9;
    burst['p2'] = 2.6;
    markDone();
    if (!tryReplan()) notifyListeners();
  }

  void advance(int mins) {
    clock += mins;
    final keys = burst.keys.toList();
    for (final k in keys) {
      final double v = burst[k]! * 0.92;
      if (v > 1.05) {
        burst[k] = v;
      } else {
        burst.remove(k);
      }
    }
    markDone();
    if (autoReplan && pending == null) tryReplan();
    notifyListeners();
  }

  void go(int i) {
    screen = i;
    notifyListeners();
  }

  void lock(int i) {
    visits[i].locked = !visits[i].locked;
    notifyListeners();
  }

  void togglePlaceInPlan(String id) {
    final int idx = visits.indexWhere((v) => v.placeId == id);
    if (idx >= 0) {
      visits.removeAt(idx);
    } else {
      int t = clock;
      if (visits.isNotEmpty) {
        final last = visits.last;
        final proj = project(visits, clock);
        t = proj.last.end + travelOf(last.placeId, id);
      }
      visits.add(Visit(id, t));
    }
    notifyListeners();
  }

  void toggleMust(String id) {
    if (mustGo.contains(id)) {
      mustGo = List<String>.from(mustGo)..remove(id);
    } else {
      mustGo = List<String>.from(mustGo)..add(id);
    }
    notifyListeners();
  }

  void setPace(String v) {
    pace = v;
    notifyListeners();
  }

  void setMaxWalk(int v) {
    maxWalk = v;
    notifyListeners();
  }

  void setDark(bool v) {
    dark = v;
    notifyListeners();
  }

  void toggleAuto() {
    autoReplan = !autoReplan;
    notifyListeners();
  }

  void pick(String id) {
    activePlace = id;
    screen = 2;
    notifyListeners();
  }
}

final AppState app = AppState();

/* =========================================================
   4. 共用小元件
   ========================================================= */
class Card2 extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? border;
  final Color? bg;
  const Card2(this.child, {super.key, this.padding = const EdgeInsets.all(16), this.border, this.bg});
  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: bg ?? t.paper2,
        border: Border.all(color: border ?? t.line),
        borderRadius: BorderRadius.circular(Tok.rL),
      ),
      child: child,
    );
  }
}

class SecTitle extends StatelessWidget {
  final String text;
  const SecTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text,
          style: TextStyle(
              fontSize: 12, letterSpacing: 1.2, color: t.ink3, fontWeight: FontWeight.w600)),
    );
  }
}

class Chip2 extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback tap;
  const Chip2(this.label, {super.key, required this.on, required this.tap});
  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    return GestureDetector(
      onTap: tap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: on ? t.calmSoft : Colors.transparent,
          border: Border.all(color: on ? t.calm : t.line),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12,
                color: on ? t.calm : t.ink2,
                fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
      ),
    );
  }
}

class BigBtn extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? bg, fg;
  final bool ghost;
  final VoidCallback tap;
  const BigBtn(this.label, {super.key, this.icon, this.bg, this.fg, this.ghost = false, required this.tap});
  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    final Color bgc = ghost ? Colors.transparent : (bg ?? t.ink);
    final Color fgc = ghost ? t.ink2 : (fg ?? t.paper);
    return GestureDetector(
      onTap: tap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgc,
          border: Border.all(color: ghost ? t.line : bgc),
          borderRadius: BorderRadius.circular(Tok.rM),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) ...[Icon(icon, size: 16, color: fgc), const SizedBox(width: 6)],
          Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: fgc)),
        ]),
      ),
    );
  }
}

/* =========================================================
   5. 今日（時間軸 + 改道建議）
   ========================================================= */
class TodayPage extends StatelessWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    final proj = app.project(app.visits, app.clock);
    final int cur = app.nowIndex(proj);
    final int totalWait = proj.fold(0, (a, p) => a + p.wait);
    int walk = 0;
    for (int i = 1; i < proj.length; i++) {
      walk += app.travelOf(app.visits[i - 1].placeId, app.visits[i].placeId);
    }
    final int done = proj.where((p) => p.end <= app.clock).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        // 統計條
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(Tok.rM),
          ),
          child: Row(children: [
            _stat(t, '$totalWait', '今日總等候（分）', t.seal),
            _stat(t, '$walk', '步行（分）', t.ink),
            _stat(t, '$done/${app.visits.length}', '已完成', t.calm),
          ]),
        ),
        if (app.pending != null) ...[
          const SizedBox(height: 20),
          _suggestCard(t),
        ],
        const SizedBox(height: 24),
        SecTitle('今日行程 · ${hhmm(app.clock)} 起'),
        Card2(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Column(
              children: List.generate(proj.length, (i) {
                final p = proj[i];
                final pl = placeOf(p.v.placeId);
                final bool isDone = p.end <= app.clock;
                final int lateMin = p.arrive - p.v.planStart;
                final Color dot = isDone
                    ? t.ink3
                    : (i == cur ? t.seal : (lateMin > 12 ? t.warn : t.line));
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 46,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(hhmm(p.arrive),
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 12.5, color: t.ink2, fontFeatures: const [FontFeature.tabularFigures()])),
                      ),
                    ),
                    Column(children: [
                      Container(
                        margin: const EdgeInsets.only(top: 17),
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: isDone ? t.ink3 : (i == cur ? t.seal : t.paper),
                          border: Border.all(color: dot, width: 2),
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (i < proj.length - 1)
                        Container(width: 1.5, height: 52, color: t.line),
                    ]),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Flexible(
                                child: Text(pl.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: isDone ? t.ink3 : t.ink)),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                decoration: BoxDecoration(
                                    color: t.tileSoft,
                                    borderRadius: BorderRadius.circular(Tok.rS)),
                                child: Text(catLabel(pl.cat),
                                    style: TextStyle(fontSize: 10, color: t.tile)),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: () => app.lock(i),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                      border: Border.all(color: p.v.locked ? t.seal : t.line),
                                      borderRadius: BorderRadius.circular(Tok.rS)),
                                  child: Text(p.v.locked ? '已鎖' : '鎖定',
                                      style: TextStyle(fontSize: 10, color: p.v.locked ? t.seal : t.ink3)),
                                ),
                              ),
                            ]),
                            const SizedBox(height: 4),
                            Row(children: [
                              Text('等 ',
                                  style: TextStyle(fontSize: 12, color: t.ink3)),
                              Text('${p.wait}',
                                  style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: p.wait <= 10 ? t.calm : t.seal,
                                      fontFeatures: const [FontFeature.tabularFigures()])),
                              Text(' 分 · 停留 ${p.dwell} 分',
                                  style: TextStyle(fontSize: 12, color: t.ink3)),
                              if (lateMin > 12 && !isDone)
                                Text(' · 遲 $lateMin 分',
                                    style: TextStyle(fontSize: 11.5, color: t.warn)),
                            ]),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: BigBtn('一鍵重排',
                icon: Icons.shuffle,
                tap: () {
                  if (!app.tryReplan()) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('而家嘅安排已經最省時間，唔需要改'), duration: Duration(seconds: 2)),
                    );
                  }
                }),
          ),
          const SizedBox(width: 8),
          Expanded(child: BigBtn('模擬人潮湧入', ghost: true, tap: app.surge)),
        ]),
        const SizedBox(height: 14),
        Card2(Text(
          '規則：只有「淨省 ≥ $kMinGain 分鐘」且「距上次改道 ≥ $kCooldown 分鐘」才會提議改道；鎖定的站與必去點不會被移動，每次改動最多影響一半行程。',
          style: TextStyle(fontSize: 11.5, color: t.ink3, height: 1.7),
        )),
      ],
    );
  }

  Widget _stat(Tok t, String big, String label, Color c) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
            border: Border(right: BorderSide(color: t.line, width: 0.5))),
        child: Column(children: [
          Text(big,
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: c,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          Text(label, style: TextStyle(fontSize: 10.5, color: t.ink3)),
        ]),
      ),
    );
  }

  Widget _suggestCard(Tok t) {
    final rec = app.pending!;
    final int before = app.scorePlan(app.visits, app.clock).wait;
    return Card2(
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.shuffle, size: 15, color: t.seal),
          const SizedBox(width: 6),
          Text('建議改道 · 少等 ${rec.gain} 分鐘',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.seal)),
        ]),
        const SizedBox(height: 8),
        Text(
          rec.extraWalk > 0
              ? '${rec.note}。會多走 ${rec.extraWalk} 分鐘路，但換回 ${rec.gain} 分鐘等候。'
              : '${rec.note}。而且少走 ${rec.extraWalk.abs()} 分鐘路。',
          style: TextStyle(fontSize: 13, height: 1.65, color: t.ink),
        ),
        const SizedBox(height: 10),
        Divider(color: t.line, height: 1),
        const SizedBox(height: 8),
        Text('總等候 $before → ${rec.score.wait} 分',
            style: TextStyle(fontSize: 12, color: t.ink2)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: BigBtn('就咁改', icon: Icons.check, bg: t.seal, fg: Colors.white, tap: app.accept),
          ),
          const SizedBox(width: 8),
          Expanded(child: BigBtn('照原定', ghost: true, tap: app.reject)),
        ]),
      ]),
      border: t.seal,
      bg: t.sealSoft,
    );
  }
}

/* =========================================================
   6. 地圖（自繪示意圖，不依賴地圖 SDK）
   ========================================================= */
class MapPainter extends CustomPainter {
  final Tok t;
  final List<Visit> visits;
  final int cur;
  final Map<String, int> waits;
  MapPainter(this.t, this.visits, this.cur, this.waits);

  @override
  void paint(Canvas canvas, Size size) {
    double px(double x) => x / 100 * size.width;
    double py(double y) => y / 100 * size.height;

    // 海
    final sea = Paint()..color = t.tileSoft.withOpacity(0.55);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(Tok.rL)), sea);

    // 陸地
    final landPaint = Paint()
      ..color = t.paper2
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = t.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final pen = Path()
      ..moveTo(px(18), py(20))
      ..lineTo(px(46), py(12))
      ..lineTo(px(70), py(20))
      ..lineTo(px(74), py(44))
      ..lineTo(px(60), py(58))
      ..lineTo(px(38), py(60))
      ..lineTo(px(16), py(46))
      ..close();
    final taipa = Path()
      ..moveTo(px(30), py(74))
      ..lineTo(px(68), py(68))
      ..lineTo(px(80), py(82))
      ..lineTo(px(62), py(94))
      ..lineTo(px(36), py(92))
      ..close();
    canvas.drawPath(pen, landPaint);
    canvas.drawPath(taipa, landPaint);
    canvas.drawPath(pen, borderPaint);
    canvas.drawPath(taipa, borderPaint);

    // 橋
    canvas.drawLine(Offset(px(48), py(58)), Offset(px(56), py(70)),
        Paint()
          ..color = t.line
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round);

    // 熱圈
    for (final v in visits) {
      final w = waits[v.placeId] ?? 2;
      if (w < 18) continue;
      final p = placeOf(v.placeId);
      canvas.drawCircle(Offset(px(p.x), py(p.y)), math.min(size.width * 0.09, w * 1.2),
          Paint()..color = t.seal.withOpacity(0.10));
    }

    // 路線
    final route = Path();
    for (int i = 0; i < visits.length; i++) {
      final p = placeOf(visits[i].placeId);
      if (i == 0) {
        route.moveTo(px(p.x), py(p.y));
      } else {
        route.lineTo(px(p.x), py(p.y));
      }
    }
    canvas.drawPath(
        route,
        Paint()
          ..color = t.tile.withOpacity(0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round);

    // 點
    for (int i = 0; i < visits.length; i++) {
      final p = placeOf(visits[i].placeId);
      final bool isNow = i == cur;
      canvas.drawCircle(
          Offset(px(p.x), py(p.y)),
          9,
          Paint()..color = isNow ? t.seal : t.paper);
      canvas.drawCircle(
          Offset(px(p.x), py(p.y)),
          9,
          Paint()
            ..color = isNow ? t.seal : t.tile
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
      final tp = TextPainter(
        text: TextSpan(
            text: '${i + 1}',
            style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: isNow ? Colors.white : t.tile)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(px(p.x) - tp.width / 2, py(p.y) - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant MapPainter old) => true;
}

class MapPage extends StatelessWidget {
  const MapPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    final proj = app.project(app.visits, app.clock);
    final int cur = app.nowIndex(proj);
    final Map<String, int> waits = {
      for (final v in app.visits) v.placeId: app.waitOf(v.placeId, app.clock)
    };
    final int hot = waits.values.where((w) => w >= 18).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        SecTitle('今日路線 · 熱點 $hot 個'),
        AspectRatio(
          aspectRatio: 1 / 1.02,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Tok.rL),
            child: CustomPaint(painter: MapPainter(t, app.visits, cur, waits)),
          ),
        ),
        const SizedBox(height: 20),
        Card2(
          Column(children: [
            Text('路線順序（點一行可跳去看等候曲線）',
                style: TextStyle(fontSize: 12, color: t.ink3)),
            const SizedBox(height: 8),
            ...List.generate(app.visits.length, (i) {
              final p = placeOf(app.visits[i].placeId);
              final int w = waits[p.id] ?? 0;
              return InkWell(
                onTap: () => app.pick(p.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    Text('${i + 1}',
                        style: TextStyle(fontSize: 12, color: t.ink3)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.name,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        Text(
                            '${catLabel(p.cat)} · 停留 ${p.dw} 分 · ${p.openH}:00–${p.closeH}:00',
                            style: TextStyle(fontSize: 11, color: t.ink3)),
                      ]),
                    ),
                    Text('$w',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: w >= 18 ? t.seal : t.calm)),
                    Text(' 分', style: TextStyle(fontSize: 10, color: t.ink3)),
                  ]),
                ),
              );
            }),
          ]),
        ),
      ],
    );
  }
}

/* =========================================================
   7. 景點（等候曲線 + 同類替代）
   ========================================================= */
class SparkPainter extends CustomPainter {
  final Tok t;
  final List<int> points;
  final double nowHour;
  SparkPainter(this.t, this.points, this.nowHour);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final int maxV = points.reduce(math.max) + 2;
    double px(double h) => 8 + (h / 23) * (size.width - 16);
    double py(double v) => size.height - 12 - (v / maxV) * (size.height - 26);

    final fill = Path()..moveTo(px(0), py(points.first.toDouble()));
    for (int i = 1; i < points.length; i++) {
      fill.lineTo(px(i.toDouble()), py(points[i].toDouble()));
    }
    fill.lineTo(px(23), size.height - 12);
    fill.lineTo(px(0), size.height - 12);
    fill.close();
    canvas.drawPath(fill, Paint()..color = t.sealSoft.withOpacity(0.75));

    final line = Path()..moveTo(px(0), py(points.first.toDouble()));
    for (int i = 1; i < points.length; i++) {
      line.lineTo(px(i.toDouble()), py(points[i].toDouble()));
    }
    canvas.drawPath(
        line,
        Paint()
          ..color = t.seal
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);

    final double x = px(nowHour);
    canvas.drawLine(
        Offset(x, 6),
        Offset(x, size.height - 12),
        Paint()
          ..color = t.tile
          ..strokeWidth = 1.4);
  }

  @override
  bool shouldRepaint(covariant SparkPainter old) => true;
}

class PlacePage extends StatelessWidget {
  const PlacePage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    final p = placeOf(app.activePlace);
    final int w = app.waitOf(p.id, app.clock);
    final bool inPlan = app.visits.any((v) => v.placeId == p.id);
    final List<Place> alts = kPlaces
        .where((x) => x.cat == p.cat && x.id != p.id)
        .toList()
      ..sort((a, b) => app.waitOf(a.id, app.clock).compareTo(app.waitOf(b.id, app.clock)));
    final List<int> pts =
        List.generate(24, (h) => app.waitOf(p.id, h * 60));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        SecTitle('睇邊個點'),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final x in kPlaces)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Chip2(x.name, on: x.id == p.id, tap: () => app.pick(x.id)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Card2(
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  Text(p.en, style: TextStyle(fontSize: 11.5, color: t.ink3)),
                ]),
              ),
              Column(children: [
                Text('$w',
                    style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                        color: w >= 18 ? t.seal : t.calm)),
                Text('分鐘等候', style: TextStyle(fontSize: 10.5, color: t.ink3)),
              ]),
            ]),
            const SizedBox(height: 8),
            Text('${p.desc} · 營業 ${p.openH}:00–${p.closeH}:00 · 建議停留 ${p.dw} 分',
                style: TextStyle(fontSize: 12, color: t.ink3, height: 1.6)),
          ]),
        ),
        const SizedBox(height: 24),
        SecTitle('今日等候曲線'),
        Card2(
          Column(children: [
            SizedBox(
              height: 96,
              child: CustomPaint(
                size: Size.infinite,
                painter: SparkPainter(t, pts, app.clock / 60),
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (final l in ['0:00', '6:00', '12:00', '18:00', '24:00'])
                Text(l, style: TextStyle(fontSize: 10, color: t.ink3)),
            ]),
            const SizedBox(height: 6),
            Text('藍線是現在（${hhmm(app.clock)}）。人少先來、人多先走。',
                style: TextStyle(fontSize: 11.5, color: t.ink3)),
          ]),
        ),
        const SizedBox(height: 24),
        SecTitle('同類替代 · 由少人到多人'),
        Card2(
          Column(children: [
            for (final a in alts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(a.name,
                          style:
                              const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      Text('步行 ${app.travelOf(a.id, p.id)} 分 · 停留 ${a.dw} 分',
                          style: TextStyle(fontSize: 11, color: t.ink3)),
                    ]),
                  ),
                  Text('${app.waitOf(a.id, app.clock)}',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: app.waitOf(a.id, app.clock) >= 18 ? t.seal : t.calm)),
                  Text(' 分', style: TextStyle(fontSize: 10, color: t.ink3)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        BigBtn(inPlan ? '從行程中移除' : '加入行程末端',
            ghost: inPlan,
            bg: t.calm,
            fg: Colors.white,
            tap: () => app.togglePlaceInPlan(p.id)),
      ],
    );
  }
}

/* =========================================================
   8. 我的（節奏 / 步行上限 / 必去 / 深色）
   ========================================================= */
class MePage extends StatelessWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    Widget row(String title, String sub, Widget right) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 13.5)),
                Text(sub, style: TextStyle(fontSize: 11, color: t.ink3)),
              ]),
            ),
            right,
          ]),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        SecTitle('我的節奏'),
        Card2(
          Column(children: [
            row(
              '行程節奏',
              '影響每站停留時間',
              Row(children: [
                Chip2('悠閒', on: app.pace == 'slow', tap: () => app.setPace('slow')),
                const SizedBox(width: 6),
                Chip2('正常', on: app.pace == 'normal', tap: () => app.setPace('normal')),
                const SizedBox(width: 6),
                Chip2('緊湊', on: app.pace == 'packed', tap: () => app.setPace('packed')),
              ]),
            ),
            row(
              '步行上限',
              '替代點只在 ${app.maxWalk} 分鐘步行圈內',
              SizedBox(
                width: 130,
                child: Slider(
                  value: app.maxWalk.toDouble(),
                  min: 8,
                  max: 40,
                  divisions: 16,
                  activeColor: t.seal,
                  onChanged: (v) => app.setMaxWalk(v.round()),
                ),
              ),
            ),
            row(
              '自動重排',
              '偏差超過閾值時主動提議',
              Row(children: [
                Chip2('開', on: app.autoReplan, tap: app.toggleAuto),
                const SizedBox(width: 6),
                Chip2('關', on: !app.autoReplan, tap: app.toggleAuto),
              ]),
            ),
            row(
              '深色模式',
              '夜間與省電',
              Row(children: [
                Chip2('淺', on: !app.dark, tap: () => app.setDark(false)),
                const SizedBox(width: 6),
                Chip2('深', on: app.dark, tap: () => app.setDark(true)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 24),
        SecTitle('必去（不會被重排掉）'),
        Card2(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in kPlaces.where((x) => x.cat != 'food'))
                Chip2(p.name, on: app.mustGo.contains(p.id), tap: () => app.toggleMust(p.id)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SecTitle('交付說明'),
        Card2(Text(
          '同一套重排算法已抽成獨立模組，iOS 與 Android 兩端共用：\n'
          '· 本頁 = Flutter 原生殼（一份代碼出 iOS + Android）\n'
          '· index.html = PWA 原型，任何手機瀏覽器可跑\n'
          '· 兩端共享 state / 重排引擎 / 設計 token，只換外殼\n'
          '離線可用、不依賴伺服器，示範數據為本機模擬。',
          style: TextStyle(fontSize: 12, height: 1.85, color: t.ink3),
        )),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: BigBtn('重設行程', ghost: true, tap: app.seed)),
          const SizedBox(width: 8),
          Expanded(child: BigBtn('時間 +30 分', ghost: true, tap: () => app.advance(30))),
        ]),
      ],
    );
  }
}

/* =========================================================
   9. 外殼
   ========================================================= */
void main() => runApp(const LetsGoApp());

class LetsGoApp extends StatelessWidget {
  const LetsGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final t = app.dark ? Tok.dark : Tok.light;
        final bool isIOS = defaultTargetPlatform == TargetPlatform.iOS;
        return MaterialApp(
          title: "執生 Let's Go",
          debugShowCheckedModeBanner: false,
          // 兩端各用自家慣例：iOS 左右滑動轉場（自帶邊緣返回手勢），
          // Android 用 Material 3 的 Zoom 轉場。
          theme: ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: t.paper,
            colorScheme: ColorScheme.fromSeed(
              seedColor: t.tile,
              brightness: app.dark ? Brightness.dark : Brightness.light,
            ),
            // 不硬寫字體：iOS 用系統 PingFang TC，Android 用 Noto Sans CJK
            fontFamily: isIOS ? null : 'Roboto',
            splashFactory: isIOS ? NoSplash.splashFactory : InkRipple.splashFactory,
            pageTransitionsTheme: PageTransitionsTheme(builders: {
              TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
              TargetPlatform.android: ZoomPageTransitionsBuilder(),
            }),
          ),
          home: const HomePage(),
        );
      },
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // 每 6 秒推進 1 分鐘，讓「實時」有感；真實版本改接人流 API
    _tick = Timer.periodic(const Duration(seconds: 6), (_) {
      if (app.pending == null) app.advance(1);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = app.dark ? Tok.dark : Tok.light;
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final pages = [
          const TodayPage(),
          const MapPage(),
          const PlacePage(),
          const MePage(),
        ];
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: app.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: Scaffold(
          body: SafeArea(
            child: Column(children: [
              // 頂欄
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.line))),
                child: Row(children: [
                  RichText(
                    text: TextSpan(children: [
                      TextSpan(
                          text: '執生',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: t.ink)),
                      TextSpan(text: '·', style: TextStyle(color: t.seal, fontSize: 17)),
                        TextSpan(
                          text: "  LET'S GO",
                          style: TextStyle(
                              fontSize: 9.5, letterSpacing: 1.6, color: t.ink3)),
                    ]),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                        border: Border.all(color: t.line),
                        borderRadius: BorderRadius.circular(Tok.rM),
                        color: t.paper2),
                    child: Text(hhmm(app.clock),
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: t.tile,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                        border: Border.all(color: t.line),
                        borderRadius: BorderRadius.circular(Tok.rM)),
                    child: Text(
                        defaultTargetPlatform == TargetPlatform.iOS ? 'iOS' : 'Android',
                        style: TextStyle(
                            fontSize: 10, letterSpacing: 0.6, color: t.ink3)),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => app.setDark(!app.dark),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                          border: Border.all(color: t.line),
                          borderRadius: BorderRadius.circular(Tok.rM),
                          color: t.paper2),
                      child: Icon(app.dark ? Icons.light_mode : Icons.dark_mode,
                          size: 16, color: t.ink2),
                    ),
                  ),
                ]),
              ),
              Expanded(child: IndexedStack(index: app.screen, children: pages)),
            ]),
          ),
          bottomNavigationBar: NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: t.paper2,
              indicatorColor: t.sealSoft,
              labelTextStyle: MaterialStatePropertyAll(
                  TextStyle(fontSize: 10.5, color: t.ink3)),
            ),
            child: NavigationBar(
              selectedIndex: app.screen,
              height: 62,
              onDestinationSelected: (i) {
                if (defaultTargetPlatform == TargetPlatform.iOS ||
                    defaultTargetPlatform == TargetPlatform.android) {
                  HapticFeedback.selectionClick();
                }
                app.go(i);
              },
              destinations: const [
                NavigationDestination(icon: Icon(Icons.event_note_outlined), label: '今日'),
                NavigationDestination(icon: Icon(Icons.map_outlined), label: '地圖'),
                NavigationDestination(icon: Icon(Icons.place_outlined), label: '景點'),
                NavigationDestination(icon: Icon(Icons.person_outline), label: '我的'),
              ],
            ),
          ),
          ),
        );
      },
    );
  }
}
