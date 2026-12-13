// QuizVault question bank CLI. Run from the question_bank folder:
//
//   dart run tool/bank.dart validate             errors fail (exit 1); warnings don't
//   dart run tool/bank.dart build                validate, then write dist/ + manifest
//   dart run tool/bank.dart next-id <subId> [n]   next free question id(s)
//   dart run tool/bank.dart new-category <id> "<Name>" [--icon 🚀] [--color #283593] [--level 0] [--options 4]
//   dart run tool/bank.dart new-sub <categoryId> <subId> "<Name>" [--icon 🪐]
//   dart run tool/bank.dart stats [categoryId]
import 'dart:convert';
import 'dart:io';

import 'package:quizvault_question_bank/bank.dart';

void main(List<String> args) {
  if (args.isEmpty) return _usage();
  final root = Directory.current.path;
  final config = _config(root);
  final bank = Bank.load(root);
  try {
    switch (args.first) {
      case 'validate':
        exitCode = _report(validate(bank, mapsDir: config['mapsDir'])) ? 0 : 1;
      case 'build':
        if (!_report(validate(bank, mapsDir: config['mapsDir']))) {
          stderr.writeln('Build stopped: fix the errors above first.');
          exitCode = 1;
          return;
        }
        final r = build(bank, config['distDir'] ?? 'dist',
            maxPackBytes: int.tryParse(config['maxPackBytes'] ?? '') ?? defaultMaxPackBytes);
        stdout.writeln('bankVersion ${r.manifest['bankVersion']} · '
            '${r.manifest['questionCount']} questions · '
            '${r.changed.isEmpty ? 'no changes' : 'changed: ${r.changed.join(', ')}'}');
      case 'next-id':
        if (args.length < 2) return _usage();
        final count = args.length > 2 ? int.parse(args[2]) : 1;
        var b = bank;
        final ids = <String>[];
        for (var i = 0; i < count; i++) {
          final id = nextId(b, args[1]);
          ids.add(id);
          b = _withReserved(b, id);
        }
        stdout.writeln(ids.join('\n'));
      case 'new-category':
        if (args.length < 3) return _usage();
        final o = _opts(args.skip(3).toList());
        stdout.writeln('created ${newCategory(bank, args[1], args[2],
            icon: o['icon'] ?? '❓',
            color: o['color'] ?? '#5E35B1',
            requiredLevel: int.parse(o['level'] ?? '0'),
            options: int.parse(o['options'] ?? '4'))}');
      case 'new-sub':
        if (args.length < 4) return _usage();
        final o = _opts(args.skip(4).toList());
        stdout.writeln('created ${newSubcategory(bank, args[1], args[2], args[3], icon: o['icon'] ?? '')}');
      case 'stats':
        _stats(bank, args.length > 1 ? args[1] : null);
      default:
        _usage();
    }
  } on Object catch (e) {
    stderr.writeln('error: $e');
    exitCode = 1;
  }
}

Map<String, String?> _config(String root) {
  final f = File('$root/bank.config.json');
  if (!f.existsSync()) return {'mapsDir': 'maps', 'distDir': 'dist'};
  final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  return {
    'mapsDir': j['mapsDir'] as String?,
    'distDir': j['distDir'] as String?,
    'maxPackBytes': j['maxPackBytes']?.toString(),
  };
}

/// Prints issues grouped errors-first. Returns true when there are no errors.
bool _report(List<Issue> issues) {
  final errors = issues.where((i) => i.isError).toList();
  final warnings = issues.where((i) => !i.isError).toList();
  for (final i in [...errors, ...warnings]) {
    stdout.writeln(i);
  }
  stdout.writeln('${errors.length} errors, ${warnings.length} warnings');
  return errors.isEmpty;
}

void _stats(Bank bank, String? only) {
  final cats = only == null ? bank.categories : bank.categories.where((c) => c.id == only);
  var total = 0;
  stdout.writeln('${'category / subcategory'.padRight(42)} easy  med  hard  total');
  for (final c in cats) {
    final d = difficultyCounts(c.questions);
    final n = c.questions.length;
    total += n;
    stdout.writeln('${c.id.padRight(42)}${_row(d, n)}');
    if (only != null) {
      for (final s in c.subcategories) {
        stdout.writeln('  ${s.id.padRight(40)}${_row(difficultyCounts(s.questions), s.questions.length)}');
      }
    }
  }
  stdout.writeln('total questions: $total');
}

String _row(Map<String, int> d, int n) =>
    '${'${d['easy']}'.padLeft(4)} ${'${d['medium']}'.padLeft(4)} ${'${d['hard']}'.padLeft(5)} ${'$n'.padLeft(6)}';

Map<String, String> _opts(List<String> a) {
  final o = <String, String>{};
  for (var i = 0; i + 1 < a.length; i += 2) {
    if (a[i].startsWith('--')) o[a[i].substring(2)] = a[i + 1];
  }
  return o;
}

/// Returns a copy of [bank] with a placeholder question holding [id], so
/// repeated `next-id` calls hand out distinct ids.
Bank _withReserved(Bank bank, String id) {
  final placeholder = BankSubcategory(
      {'id': '_reserved', 'questions': []}, '_reserved', [BankQuestion({'id': id}, '_reserved')]);
  return Bank(bank.root, [
    ...bank.categories,
    BankCategory({'id': '_reserved'}, '_reserved', [placeholder]),
  ], const []);
}

void _usage() {
  stdout.writeln('''
usage (run inside question_bank/):
  dart run tool/bank.dart validate
  dart run tool/bank.dart build
  dart run tool/bank.dart next-id <subId> [count]
  dart run tool/bank.dart new-category <id> "<Name>" [--icon X] [--color #RRGGBB] [--level N] [--options 4]
  dart run tool/bank.dart new-sub <categoryId> <subId> "<Name>" [--icon X]
  dart run tool/bank.dart stats [categoryId]''');
}
