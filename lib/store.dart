import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Member {
  final String id, name, phone;
  Member(this.id, this.name, [this.phone = '']);
  factory Member.fromJson(Map j) => Member(j['id'], j['name'], j['phone'] ?? '');
  Map toJson() => {'id': id, 'name': name, 'phone': phone};
}

class Habit {
  final String id, name;
  final int style;

  /// null = family habit (everyone checks in), otherwise the member it belongs to.
  final String? owner;
  Habit(this.id, this.name, this.style, this.owner);
  factory Habit.fromJson(Map j) => Habit(j['id'], j['name'], j['style'], j['owner']);
  Map toJson() => {'id': id, 'name': name, 'style': style, 'owner': owner};
  bool get family => owner == null;
}

/// Icon + accent pairs a habit can use.
const styles = [
  (Icons.fitness_center_rounded, Color(0xFFE53935)),
  (Icons.directions_walk_rounded, Color(0xFF43A047)),
  (Icons.water_drop_rounded, Color(0xFF1E88E5)),
  (Icons.menu_book_rounded, Color(0xFF8E24AA)),
  (Icons.self_improvement_rounded, Color(0xFF00897B)),
  (Icons.phone_disabled_rounded, Color(0xFFFB8C00)),
  (Icons.bedtime_rounded, Color(0xFF3949AB)),
  (Icons.restaurant_rounded, Color(0xFF6D4C41)),
];

String dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Store extends ChangeNotifier {
  late SharedPreferences _p;
  List<Member> members = [];
  List<Habit> habits = [];

  /// Check-ins stored as "habitId|memberId|yyyy-mm-dd".
  Set<String> checks = {};
  String me = 'm1';

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    List<Map> read(String k) => (jsonDecode(_p.getString(k) ?? '[]') as List).cast<Map>();
    members = read('members').map(Member.fromJson).toList();
    habits = read('habits').map(Habit.fromJson).toList();
    checks = (_p.getStringList('checks') ?? []).toSet();
    me = _p.getString('me') ?? 'm1';
    if (members.isEmpty) {
      members = [Member('m1', 'Me'), Member('m2', 'Partner')];
      habits = [Habit('h1', 'Family walk', 1, null), Habit('h2', 'No phone at dinner', 5, null), Habit('h3', 'Gym', 0, 'm1')];
    }
  }

  void _save() {
    _p.setString('members', jsonEncode(members.map((m) => m.toJson()).toList()));
    _p.setString('habits', jsonEncode(habits.map((h) => h.toJson()).toList()));
    _p.setStringList('checks', checks.toList());
    _p.setString('me', me);
    notifyListeners();
  }

  String _id() => DateTime.now().microsecondsSinceEpoch.toString();
  Member member(String id) => members.firstWhere((m) => m.id == id, orElse: () => members.first);

  void switchTo(String id) {
    me = id;
    _save();
  }

  /// Habits [m] should do: family ones plus their own.
  List<Habit> habitsFor(String m) => habits.where((h) => h.family || h.owner == m).toList();

  bool done(Habit h, String m, [DateTime? d]) => checks.contains('${h.id}|$m|${dayKey(d ?? DateTime.now())}');

  void toggle(Habit h, String m) {
    final k = '${h.id}|$m|${dayKey(DateTime.now())}';
    checks.contains(k) ? checks.remove(k) : checks.add(k);
    _save();
  }

  /// A family habit counts for a day only when every member checked in.
  bool doneOn(Habit h, DateTime d) => h.family ? members.every((m) => done(h, m.id, d)) : done(h, h.owner!, d);

  int streak(Habit h) {
    var d = DateTime.now(), n = 0;
    if (!doneOn(h, d)) d = d.subtract(const Duration(days: 1)); // today not finished yet doesn't break it
    while (doneOn(h, d)) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  /// Check-ins per member over the last 7 days.
  Map<Member, int> weekScores() {
    final days = {for (var i = 0; i < 7; i++) dayKey(DateTime.now().subtract(Duration(days: i)))};
    return {for (final m in members) m: checks.where((c) => c.split('|')[1] == m.id && days.contains(c.split('|')[2])).length};
  }

  void addHabit(String name, int style, String? owner) {
    habits.add(Habit(_id(), name, style, owner));
    _save();
  }

  void deleteHabit(Habit h) {
    habits.removeWhere((x) => x.id == h.id);
    checks.removeWhere((c) => c.startsWith('${h.id}|'));
    _save();
  }

  void addMember(String name, String phone) {
    members.add(Member(_id(), name, phone));
    _save();
  }
}
