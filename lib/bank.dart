/// QuizVault question bank: load sources, validate, build `dist/`.
///
/// Source layout (see SPEC.md):
/// * `categories/{categoryId}/_category.json`
/// * `categories/{categoryId}/{subcategoryId}.json`
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

// ── Model ────────────────────────────────────────────────────────────────

class BankQuestion {
  final Map<String, dynamic> json;
  final String file;
  BankQuestion(this.json, this.file);

  String get id => '${json['id'] ?? ''}';
  String get question => '${json['question'] ?? ''}';
  List<String> get options =>
      (json['options'] is List) ? [for (final o in json['options']) '$o'] : const [];
  Object? get answer => json['answer'];
  String get explanation => '${json['explanation'] ?? ''}';
  String get difficulty => '${json['difficulty'] ?? ''}';
  bool get isMap => json['type'] == 'map';
  String? get map => json['map'] as String?;
}

class BankSubcategory {
  final Map<String, dynamic> json;
  final String file;
  final List<BankQuestion> questions;
  BankSubcategory(this.json, this.file, this.questions);

  String get id => '${json['id'] ?? ''}';
  String get name => '${json['name'] ?? ''}';
}

class BankCategory {
  final Map<String, dynamic> meta;
  final String dir;
  final List<BankSubcategory> subcategories;
  BankCategory(this.meta, this.dir, this.subcategories);

  String get id => '${meta['id'] ?? ''}';
  int get order => (meta['order'] as num?)?.toInt() ?? 0;
  int get optionsPerQuestion => (meta['optionsPerQuestion'] as num?)?.toInt() ?? 4;
  int get pointsPerQuestion => (meta['pointsPerQuestion'] as num?)?.toInt() ?? 10;
  Iterable<BankQuestion> get questions => subcategories.expand((s) => s.questions);
}

class Bank {
  final String root;
  final List<BankCategory> categories;
  /// Problems found while reading files (bad JSON, wrong shapes).
  final List<Issue> loadIssues;
  Bank(this.root, this.categories, this.loadIssues);

  /// Reads `<root>/categories`. Never throws on bad content; problems are
  /// returned in [loadIssues] so `validate` can report all of them at once.
  static Bank load(String root) {
    final issues = <Issue>[];
    final cats = <BankCategory>[];
    final catsDir = Directory('$root/categories');
    if (!catsDir.existsSync()) {
      return Bank(root, cats, [Issue.error('categories/', 'folder not found')]);
    }
    final dirs = catsDir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final d in dirs) {
      final folder = _name(d.path);
      final metaFile = File('${d.path}/_category.json');
      final rel = 'categories/$folder';
      if (!metaFile.existsSync()) {
        issues.add(Issue.error(rel, 'missing _category.json'));
        continue;
      }
      final meta = _readMap(metaFile, '$rel/_category.json', issues);
      if (meta == null) continue;
      final subs = <BankSubcategory>[];
      final files = d.listSync().whereType<File>().where((f) =>
          f.path.endsWith('.json') && !_name(f.path).startsWith('_')).toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final f in files) {
        final subRel = '$rel/${_name(f.path)}';
        final sj = _readMap(f, subRel, issues);
        if (sj == null) continue;
        final rawQs = sj['questions'];
        if (rawQs is! List) {
          issues.add(Issue.error(subRel, '"questions" must be a list'));
          continue;
        }
        final qs = <BankQuestion>[];
        for (var i = 0; i < rawQs.length; i++) {
          final q = rawQs[i];
          if (q is Map<String, dynamic>) {
            qs.add(BankQuestion(q, subRel));
          } else {
            issues.add(Issue.error('$subRel #${i + 1}', 'question must be an object'));
          }
        }
        subs.add(BankSubcategory(sj, subRel, qs));
      }
      cats.add(BankCategory(meta, rel, subs));
    }
    cats.sort((a, b) => a.order != b.order
        ? a.order.compareTo(b.order)
        : a.id.compareTo(b.id));
    return Bank(root, cats, issues);
  }

  BankCategory? category(String id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Iterable<BankQuestion> get questions => categories.expand((c) => c.questions);
}

String _name(String path) => path.replaceAll('\\', '/').split('/').last;

Map<String, dynamic>? _readMap(File f, String rel, List<Issue> issues) {
  try {
    final v = jsonDecode(f.readAsStringSync());
    if (v is Map<String, dynamic>) return v;
    issues.add(Issue.error(rel, 'top level must be a JSON object'));
  } on FormatException catch (e) {
    issues.add(Issue.error(rel, 'invalid JSON: ${e.message}'));
  }
  return null;
}

// ── Validation ───────────────────────────────────────────────────────────

enum Severity { error, warning }

class Issue {
  final Severity severity;
  final String where;
  final String message;
  const Issue(this.severity, this.where, this.message);
  const Issue.error(this.where, this.message) : severity = Severity.error;
  const Issue.warning(this.where, this.message) : severity = Severity.warning;
  bool get isError => severity == Severity.error;
  @override
  String toString() => '${isError ? 'ERROR' : 'warn '}  $where: $message';
}

class Rules {
  // Hard limits where text starts breaking the quiz layout on a phone.
  static const maxQuestion = 250;
  static const maxOption = 100;
  static const maxExplanation = 400;
  static const minHardPerCategory = 10;
  static const minDifficultyShare = 0.20;
  static const maxAnswerIndexShare = 0.50;
  static const difficulties = {'easy', 'medium', 'hard'};
  static final idPattern = RegExp(r'^[a-z0-9]+(_[a-z0-9]+)*$');
  static final junk = RegExp(
      r'\[(?:web|cite|source)?:?\s*\d+(?:\s*,\s*\d+)*\]|https?://|\*\*|__|\[[^\]]*\]\(',
      caseSensitive: false);
}

/// Normalised text used for duplicate detection. Keeps emoji-only questions
/// (flags) intact instead of collapsing them to an empty string.
String normalizeText(String t) {
  final lower = t.toLowerCase().trim();
  final stripped = lower.replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '');
  final base = stripped.trim().isEmpty ? lower : stripped;
  return base.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Two questions are duplicates when they show the same map, or have the
/// same text and the same set of options.
String duplicateKey(BankQuestion q) {
  if (q.isMap && q.map != null) return 'map:${q.map}';
  final opts = q.options.map((o) => o.trim().toLowerCase()).toList()..sort();
  return '${normalizeText(q.question)}|${opts.join('|')}';
}

List<Issue> validate(Bank bank, {String? mapsDir}) {
  final issues = <Issue>[...bank.loadIssues];
  final catIds = <String>{};
  final subIds = <String, String>{};
  final qIds = <String, String>{};
  final dupes = <String, String>{};
  final mapsFolder = mapsDir == null ? null : Directory(mapsDir);
  final checkMaps = mapsFolder != null && mapsFolder.existsSync();
  if (mapsDir != null && !checkMaps) {
    issues.add(Issue.warning('maps', 'maps folder "$mapsDir" not found; map files not checked'));
  }

  for (final c in bank.categories) {
    final where = '${c.dir}/_category.json';
    final m = c.meta;
    if (!Rules.idPattern.hasMatch(c.id)) {
      issues.add(Issue.error(where, 'id "${c.id}" must be snake_case'));
    }
    if (_name(c.dir) != c.id) {
      issues.add(Issue.error(where, 'folder name must equal id "${c.id}"'));
    }
    if (!catIds.add(c.id)) issues.add(Issue.error(where, 'duplicate category id "${c.id}"'));
    for (final f in ['name', 'icon', 'color']) {
      if (m[f] is! String || (m[f] as String).trim().isEmpty) {
        issues.add(Issue.error(where, '"$f" is required'));
      }
    }
    if (m['color'] is String && !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(m['color'])) {
      issues.add(Issue.error(where, '"color" must look like #RRGGBB'));
    }
    for (final f in ['requiredLevel', 'questionTimerSeconds', 'pointsPerQuestion', 'order', 'optionsPerQuestion']) {
      if (m[f] is! int) issues.add(Issue.error(where, '"$f" must be an integer'));
    }
    if (m['minAppVersion'] is! String ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(m['minAppVersion'] as String)) {
      issues.add(Issue.error(where, '"minAppVersion" must look like 1.2.0'));
    }
    if (c.subcategories.isEmpty) issues.add(Issue.error(c.dir, 'has no subcategory files'));

    for (final s in c.subcategories) {
      if (!Rules.idPattern.hasMatch(s.id)) {
        issues.add(Issue.error(s.file, 'subcategory id "${s.id}" must be snake_case'));
      }
      if (_name(s.file) != '${s.id}.json') {
        issues.add(Issue.error(s.file, 'file name must be "${s.id}.json"'));
      }
      final prevSub = subIds[s.id];
      if (prevSub != null) {
        issues.add(Issue.error(s.file, 'subcategory id "${s.id}" also used in $prevSub'));
      } else {
        subIds[s.id] = s.file;
      }
      if (s.name.trim().isEmpty) issues.add(Issue.error(s.file, '"name" is required'));
      if (s.questions.isEmpty) issues.add(Issue.warning(s.file, 'has no questions'));

      for (final q in s.questions) {
        final w = '${s.file} ${q.id.isEmpty ? '(no id)' : q.id}';
        _checkQuestion(q, c, w, issues);
        if (q.id.isNotEmpty) {
          final prev = qIds[q.id];
          if (prev != null) {
            issues.add(Issue.error(w, 'id also used in $prev'));
          } else {
            qIds[q.id] = s.file;
          }
        }
        final key = duplicateKey(q);
        final prevDup = dupes[key];
        if (prevDup != null) {
          issues.add(Issue.error(w, 'duplicate of $prevDup'));
        } else {
          dupes[key] = q.id;
        }
        if (q.isMap && checkMaps && q.map != null &&
            !File('${mapsFolder.path}/${q.map}.svg').existsSync()) {
          issues.add(Issue.error(w, 'map file "${q.map}.svg" not found'));
        }
      }
      _answerSpread(s, c, issues);
    }
    _difficultyBalance(c, issues);
    nearDuplicates(c, issues);
  }
  return issues;
}

void _checkQuestion(BankQuestion q, BankCategory c, String w, List<Issue> out) {
  if (q.id.isEmpty) {
    out.add(Issue.error(w, '"id" is required'));
  } else if (!Rules.idPattern.hasMatch(q.id)) {
    out.add(Issue.error(w, 'id must be lowercase snake_case'));
  }
  final text = q.question.trim();
  if (text.isEmpty) out.add(Issue.error(w, '"question" is required'));
  if (text.length > Rules.maxQuestion) {
    out.add(Issue.error(w, 'question longer than ${Rules.maxQuestion} chars'));
  }
  final opts = q.options;
  if (q.json['options'] is! List) {
    out.add(Issue.error(w, '"options" must be a list'));
  } else if (opts.length != c.optionsPerQuestion) {
    out.add(Issue.error(w, 'needs exactly ${c.optionsPerQuestion} options, has ${opts.length}'));
  }
  final lowered = opts.map((o) => o.trim().toLowerCase()).toList();
  if (lowered.toSet().length != lowered.length) out.add(Issue.error(w, 'options are not distinct'));
  for (final o in opts) {
    if (o.trim().isEmpty) out.add(Issue.error(w, 'empty option'));
    if (o.length > Rules.maxOption) {
      out.add(Issue.error(w, 'option "${_short(o)}" longer than ${Rules.maxOption} chars'));
    }
  }
  final a = q.answer;
  if (a is! int || a < 0 || a >= opts.length) {
    out.add(Issue.error(w, '"answer" must be an index 0..${opts.length - 1}'));
  }
  final ex = q.explanation.trim();
  if (ex.isEmpty) out.add(Issue.error(w, '"explanation" is required'));
  if (ex.length > Rules.maxExplanation) {
    out.add(Issue.error(w, 'explanation longer than ${Rules.maxExplanation} chars'));
  }
  if (!Rules.difficulties.contains(q.difficulty)) {
    out.add(Issue.error(w, 'difficulty must be easy, medium or hard'));
  }
  for (final t in [text, ex, ...opts]) {
    if (Rules.junk.hasMatch(t)) {
      out.add(Issue.error(w, 'citation, link or markdown in "${_short(t)}"'));
      break;
    }
  }
  if (q.json.containsKey('type') && q.json['type'] != 'map') {
    out.add(Issue.error(w, 'unknown type "${q.json['type']}"'));
  }
  if (q.isMap && (q.map == null || q.map!.isEmpty)) {
    out.add(Issue.error(w, 'map questions need "map"'));
  }
  if (q.json.containsKey('points') && q.json['points'] is! int) {
    out.add(Issue.error(w, '"points" must be an integer'));
  }
  const allowed = {'id', 'question', 'options', 'answer', 'explanation', 'difficulty', 'type', 'map', 'points', 'tags'};
  for (final k in q.json.keys) {
    if (!allowed.contains(k)) out.add(Issue.warning(w, 'unknown field "$k" (ignored by build)'));
  }
}

void _answerSpread(BankSubcategory s, BankCategory c, List<Issue> out) {
  final n = s.questions.length;
  if (n < 10 || c.optionsPerQuestion < 3) return;
  final counts = <int, int>{};
  for (final q in s.questions) {
    if (q.answer is int) counts[q.answer as int] = (counts[q.answer as int] ?? 0) + 1;
  }
  for (final e in counts.entries) {
    if (e.value / n > Rules.maxAnswerIndexShare) {
      out.add(Issue.warning(s.file,
          '${(e.value * 100 / n).round()}% of answers are option ${e.key + 1}; spread them out'));
    }
  }
}

void _difficultyBalance(BankCategory c, List<Issue> out) {
  final counts = difficultyCounts(c.questions);
  final total = counts.values.fold<int>(0, (a, b) => a + b);
  if (total == 0) return;
  if ((counts['hard'] ?? 0) < Rules.minHardPerCategory) {
    out.add(Issue.warning(c.dir,
        'only ${counts['hard'] ?? 0} hard questions (want ${Rules.minHardPerCategory}+)'));
  }
  for (final d in Rules.difficulties) {
    final share = (counts[d] ?? 0) / total;
    if (share < Rules.minDifficultyShare) {
      out.add(Issue.warning(c.dir, '$d is ${(share * 100).round()}% of questions (want 20%+)'));
    }
  }
}

const _stopwords = {
  'a', 'an', 'the', 'of', 'in', 'on', 'at', 'to', 'for', 'by', 'with', 'from',
  'is', 'was', 'are', 'were', 'be', 'which', 'what', 'who', 'whom', 'whose',
  'when', 'where', 'how', 'this', 'that', 'these', 'those', 'and', 'or', 'as',
  'its', 'it', 'his', 'her', 'their', 'known', 'called', 'name', 'named',
};

Set<String> _keywords(String text) => normalizeText(text)
    .split(' ')
    .where((w) => w.length > 1 && !_stopwords.contains(w))
    .toSet();

/// Warns about questions that look like rewordings of each other inside a
/// category: same right answer and at least [threshold] of their keywords
/// shared (Jaccard). Only questions with the same answer are compared, so
/// this stays fast even for thousands of questions.
void nearDuplicates(BankCategory c, List<Issue> out, {double threshold = 0.7}) {
  final byAnswer = <String, List<(BankQuestion, Set<String>)>>{};
  for (final q in c.questions) {
    if (q.isMap) continue;
    final a = q.answer;
    if (a is! int || a < 0 || a >= q.options.length) continue;
    final words = _keywords(q.question);
    if (words.length < 3) continue; // flags, emoji and tiny questions
    byAnswer.putIfAbsent(q.options[a].trim().toLowerCase(), () => []).add((q, words));
  }
  for (final group in byAnswer.values) {
    for (var i = 0; i < group.length; i++) {
      for (var j = i + 1; j < group.length; j++) {
        final x = group[i].$2, y = group[j].$2;
        final shared = x.intersection(y).length;
        final score = shared / (x.length + y.length - shared);
        if (score >= threshold) {
          out.add(Issue.warning('${group[j].$1.file} ${group[j].$1.id}',
              'looks like a reworded duplicate of ${group[i].$1.id} (${(score * 100).round()}% same words, same answer)'));
        }
      }
    }
  }
}

Map<String, int> difficultyCounts(Iterable<BankQuestion> qs) {
  final m = {'easy': 0, 'medium': 0, 'hard': 0};
  for (final q in qs) {
    if (m.containsKey(q.difficulty)) m[q.difficulty] = m[q.difficulty]! + 1;
  }
  return m;
}

String _short(String s) => s.length > 40 ? '${s.substring(0, 37)}...' : s;

// ── Ids ──────────────────────────────────────────────────────────────────

/// Next free id for [subId]: `<subId>_<NNN>`, unique across the whole bank.
String nextId(Bank bank, String subId) {
  final all = bank.questions.map((q) => q.id).toSet();
  final pattern = RegExp('^${RegExp.escape(subId)}_(\\d+)\$');
  var max = 0;
  for (final id in all) {
    final m = pattern.firstMatch(id);
    if (m != null) {
      final n = int.parse(m.group(1)!);
      if (n > max) max = n;
    }
  }
  var n = max + 1;
  String id() => '${subId}_${n.toString().padLeft(3, '0')}';
  while (all.contains(id())) {
    n++;
  }
  return id();
}

// ── Build ────────────────────────────────────────────────────────────────

/// The app-side JSON for one category (the shape `CategoryModel.fromJson`
/// reads). Key order is fixed so the output, and its hash, is deterministic.
Map<String, dynamic> appCategoryJson(BankCategory c, [List<BankSubcategory>? only]) {
  final m = c.meta;
  return {
    'id': c.id,
    'name': m['name'],
    'description': m['description'] ?? '',
    'icon': m['icon'],
    'color': m['color'],
    'question_timer_seconds': m['questionTimerSeconds'],
    'points_per_question': m['pointsPerQuestion'],
    'requiredLevel': m['requiredLevel'],
    'subcategories': [
      for (final s in only ?? c.subcategories)
        {
          'id': s.id,
          'name': s.json['name'],
          'icon': s.json['icon'] ?? '',
          'color': s.json['color'] ?? m['color'],
          'questions': [
            for (final q in s.questions)
              {
                'id': q.id,
                'question': q.question,
                'options': q.options,
                'correct_answer': q.answer,
                'explanation': q.explanation,
                'difficulty': q.difficulty,
                'points': q.json['points'] ?? c.pointsPerQuestion,
                if (q.isMap) 'question_type': 'map_identification',
                if (q.isMap) 'map_code': q.map,
              }
          ],
        }
    ],
  };
}

class BuildResult {
  final Map<String, dynamic> manifest;
  final List<String> changed;
  BuildResult(this.manifest, this.changed);
}

/// Default size above which a category is split into packs.
const int defaultMaxPackBytes = 1000000;

/// Splits [c] into packs of whole subcategories, each at most
/// [maxPackBytes] when possible (a single huge subcategory stays one pack).
List<List<BankSubcategory>> packSubcategories(BankCategory c, int maxPackBytes) {
  final packs = <List<BankSubcategory>>[];
  var current = <BankSubcategory>[];
  var size = 0;
  for (final s in c.subcategories) {
    final bytes = utf8.encode(jsonEncode(appCategoryJson(c, [s]))).length;
    if (current.isNotEmpty && size + bytes > maxPackBytes) {
      packs.add(current);
      current = [];
      size = 0;
    }
    current.add(s);
    size += bytes;
  }
  if (current.isNotEmpty) packs.add(current);
  return packs;
}

/// Writes the app files to [distDir] plus `manifest.json`.
///
/// * File names carry the version (`space_astro.v5.json`), so a CDN can cache
///   them forever and players never get a stale copy.
/// * Categories bigger than [maxPackBytes] are split into packs of whole
///   subcategories (`movies_tv.p1.v3.json`, `movies_tv.p2.v3.json`).
/// * A category's `version` increases only when its content hash changes;
///   `bankVersion` increases when anything changed.
BuildResult build(Bank bank, String distDir,
    {DateTime? now, int maxPackBytes = defaultMaxPackBytes}) {
  final dir = Directory(distDir)..createSync(recursive: true);
  final manifestFile = File('${dir.path}/manifest.json');
  Map<String, dynamic>? previous;
  if (manifestFile.existsSync()) {
    try {
      previous = jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {}
  }
  final prevCats = <String, Map<String, dynamic>>{
    for (final e in (previous?['categories'] as List? ?? const []))
      if (e is Map<String, dynamic>) '${e['id']}': e,
  };

  final changed = <String>[];
  final entries = <Map<String, dynamic>>[];
  final keep = <String>{'manifest.json'};
  for (final c in bank.categories) {
    final hash = sha256.convert(utf8.encode(jsonEncode(appCategoryJson(c)))).toString();
    final prev = prevCats[c.id];
    final prevVersion = (prev?['version'] as num?)?.toInt() ?? 0;
    final same = prev != null && prev['sha256'] == hash;
    final version = same ? prevVersion : prevVersion + 1;
    if (!same) changed.add(c.id);

    final groups = packSubcategories(c, maxPackBytes);
    final packs = <Map<String, dynamic>>[];
    var total = 0;
    for (var i = 0; i < groups.length; i++) {
      final bytes = utf8.encode(jsonEncode(appCategoryJson(c, groups[i])));
      final file = groups.length == 1 ? '${c.id}.v$version.json' : '${c.id}.p${i + 1}.v$version.json';
      keep.add(file);
      final out = File('${dir.path}/$file');
      if (!out.existsSync() || out.lengthSync() != bytes.length) out.writeAsBytesSync(bytes);
      total += bytes.length;
      packs.add({
        'file': file,
        'sha256': sha256.convert(bytes).toString(),
        'bytes': bytes.length,
        'subcategories': [for (final s in groups[i]) s.id],
      });
    }

    final m = c.meta;
    entries.add({
      'id': c.id,
      'name': m['name'],
      'description': m['description'] ?? '',
      'icon': m['icon'],
      'color': m['color'],
      'requiredLevel': m['requiredLevel'],
      'questionTimerSeconds': m['questionTimerSeconds'],
      'pointsPerQuestion': m['pointsPerQuestion'],
      'order': c.order,
      'minAppVersion': m['minAppVersion'],
      'version': version,
      'sha256': hash,
      'bytes': total,
      'packs': packs,
      'counts': difficultyCounts(c.questions),
      'subcategories': [
        for (final s in c.subcategories)
          {
            'id': s.id,
            'name': s.json['name'],
            'icon': s.json['icon'] ?? '',
            'color': s.json['color'] ?? m['color'],
            'count': s.questions.length,
          }
      ],
    });
  }
  final removed = prevCats.keys.where((id) => bank.category(id) == null).toList();
  changed.addAll(removed.map((id) => '-$id'));
  for (final f in dir.listSync().whereType<File>()) {
    final n = _name(f.path);
    if (n.endsWith('.json') && !keep.contains(n)) f.deleteSync();
  }

  final prevBank = (previous?['bankVersion'] as num?)?.toInt() ?? 0;
  final schemaChanged = previous != null && previous['schema'] != 2;
  final bankVersion =
      changed.isEmpty && previous != null && !schemaChanged ? prevBank : prevBank + 1;
  final generatedAt = changed.isEmpty && !schemaChanged && previous?['generatedAt'] != null
      ? previous!['generatedAt']
      : (now ?? DateTime.now().toUtc()).toIso8601String();
  final manifest = {
    'schema': 2,
    'bankVersion': bankVersion,
    'generatedAt': generatedAt,
    'questionCount': bank.questions.length,
    'categories': entries,
  };
  manifestFile.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(manifest)}\n');
  return BuildResult(manifest, changed);
}

// ── Scaffolding ──────────────────────────────────────────────────────────

const _pretty = JsonEncoder.withIndent('  ');

void writeJson(String path, Object json) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('${_pretty.convert(json)}\n');
}

/// Creates `categories/<id>/_category.json`. Throws if it already exists.
String newCategory(Bank bank, String id, String name,
    {String icon = '❓', String color = '#5E35B1', int requiredLevel = 0, int options = 4}) {
  if (!Rules.idPattern.hasMatch(id)) throw ArgumentError('id must be snake_case: $id');
  final dir = '${bank.root}/categories/$id';
  if (Directory(dir).existsSync()) throw StateError('category "$id" already exists');
  final order = bank.categories.isEmpty
      ? 0
      : bank.categories.map((c) => c.order).reduce((a, b) => a > b ? a : b) + 1;
  writeJson('$dir/_category.json', {
    'id': id,
    'name': name,
    'description': '',
    'icon': icon,
    'color': color,
    'requiredLevel': requiredLevel,
    'questionTimerSeconds': 15,
    'pointsPerQuestion': 10,
    'order': order,
    'minAppVersion': '1.1.0',
    'optionsPerQuestion': options,
  });
  return '$dir/_category.json';
}

/// Creates `categories/<categoryId>/<subId>.json` with no questions.
String newSubcategory(Bank bank, String categoryId, String subId, String name, {String icon = ''}) {
  final c = bank.category(categoryId);
  if (c == null) throw StateError('no category "$categoryId"');
  if (!Rules.idPattern.hasMatch(subId)) throw ArgumentError('id must be snake_case: $subId');
  if (bank.categories.any((x) => x.subcategories.any((s) => s.id == subId))) {
    throw StateError('subcategory "$subId" already exists');
  }
  final path = '${bank.root}/${c.dir}/$subId.json';
  writeJson(path, {'id': subId, 'name': name, 'icon': icon, 'color': c.meta['color'], 'questions': []});
  return path;
}
