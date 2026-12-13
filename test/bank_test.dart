import 'dart:convert';
import 'dart:io';

import 'package:quizvault_question_bank/bank.dart';
import 'package:test/test.dart';

late Directory tmp;

Map<String, dynamic> q(String id,
        {String text = 'Which is the largest planet?',
        List<String> options = const ['Saturn', 'Neptune', 'Uranus', 'Jupiter'],
        int answer = 3,
        String explanation = 'More than 1,300 Earths fit inside it.',
        String difficulty = 'easy'}) =>
    {
      'id': id,
      'question': text,
      'options': options,
      'answer': answer,
      'explanation': explanation,
      'difficulty': difficulty,
    };

void writeCategory(String id, Map<String, List<Map<String, dynamic>>> subs, {int order = 0}) {
  writeJson('${tmp.path}/categories/$id/_category.json', {
    'id': id,
    'name': id,
    'description': '',
    'icon': '🚀',
    'color': '#283593',
    'requiredLevel': 0,
    'questionTimerSeconds': 12,
    'pointsPerQuestion': 10,
    'order': order,
    'minAppVersion': '1.1.0',
    'optionsPerQuestion': 4,
  });
  subs.forEach((sid, qs) {
    writeJson('${tmp.path}/categories/$id/$sid.json',
        {'id': sid, 'name': sid, 'icon': '', 'color': '#283593', 'questions': qs});
  });
}

List<String> errors() => validate(Bank.load(tmp.path))
    .where((i) => i.isError)
    .map((i) => i.message)
    .toList();

void main() {
  setUp(() => tmp = Directory.systemTemp.createTempSync('bank_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('a clean bank has no errors', () {
    writeCategory('space', {'planets': [q('planets_001')]});
    expect(errors(), isEmpty);
  });

  test('duplicate ids across categories are errors', () {
    writeCategory('space', {'planets': [q('dup_001')]});
    writeCategory('myth', {'gods': [q('dup_001', text: 'Who is Zeus?')]}, order: 1);
    expect(errors(), contains(startsWith('id also used in')));
  });

  test('same question text with the same options is a duplicate', () {
    writeCategory('space', {'planets': [q('planets_001'), q('planets_002', text: 'which is the LARGEST planet')]});
    expect(errors(), contains(startsWith('duplicate of planets_001')));
  });

  test('emoji-only questions (flags) are not duplicates of each other', () {
    writeCategory('flags', {
      'asia': [
        q('asia_001', text: '🇯🇵', options: ['Japan', 'India', 'China', 'Nepal'], answer: 0),
        q('asia_002', text: '🇨🇳', options: ['China', 'India', 'Japan', 'Nepal'], answer: 0),
      ]
    });
    expect(errors(), isEmpty);
  });

  test('answer out of range, wrong option count and bad difficulty', () {
    writeCategory('space', {
      'planets': [
        q('planets_001', answer: 4),
        q('planets_002', text: 'Q2', options: ['a', 'b', 'c']),
        q('planets_003', text: 'Q3', difficulty: 'insane'),
      ]
    });
    final e = errors();
    expect(e, contains(startsWith('"answer" must be an index')));
    expect(e, contains('needs exactly 4 options, has 3'));
    expect(e, contains('difficulty must be easy, medium or hard'));
  });

  test('citation junk is rejected', () {
    writeCategory('space', {'planets': [q('planets_001', explanation: 'It is Japan. [web:1][web:15]')]});
    expect(errors(), contains(startsWith('citation, link or markdown')));
  });

  test('folder and file names must match ids', () {
    writeCategory('space', {'planets': [q('planets_001')]});
    File('${tmp.path}/categories/space/planets.json').renameSync('${tmp.path}/categories/space/other.json');
    expect(errors(), contains('file name must be "planets.json"'));
  });

  test('nextId continues after the highest number and stays unique', () {
    writeCategory('space', {'planets': [q('planets_009'), q('planets_010', text: 'Q2')]});
    expect(nextId(Bank.load(tmp.path), 'planets'), 'planets_011');
    expect(nextId(Bank.load(tmp.path), 'moons'), 'moons_001');
  });

  test('build writes app-format files and bumps versions only on change', () {
    writeCategory('space', {'planets': [q('planets_001')]});
    writeCategory('myth', {'gods': [q('gods_001', text: 'Who is Zeus?')]}, order: 1);
    final dist = '${tmp.path}/dist';

    final first = build(Bank.load(tmp.path), dist);
    expect(first.manifest['bankVersion'], 1);
    expect(first.changed, ['space', 'myth']);

    final app = jsonDecode(File('$dist/space.v1.json').readAsStringSync()) as Map<String, dynamic>;
    final built = (app['subcategories'] as List).first['questions'].first as Map<String, dynamic>;
    expect(built['correct_answer'], 3);
    expect(built['points'], 10);
    expect(app['question_timer_seconds'], 12);

    final again = build(Bank.load(tmp.path), dist);
    expect(again.changed, isEmpty);
    expect(again.manifest['bankVersion'], 1);

    writeCategory('myth', {'gods': [q('gods_001', text: 'Who is Odin?')]}, order: 1);
    final third = build(Bank.load(tmp.path), dist);
    expect(third.changed, ['myth']);
    expect(third.manifest['bankVersion'], 2);
    final cats = {for (final c in third.manifest['categories'] as List) c['id']: c['version']};
    expect(cats, {'space': 1, 'myth': 2});
    // Versioned names: the old myth file is gone, the new one exists.
    expect(File('$dist/myth.v1.json').existsSync(), isFalse);
    expect(File('$dist/myth.v2.json').existsSync(), isTrue);
  });

  test('removed categories disappear from dist', () {
    writeCategory('space', {'planets': [q('planets_001')]});
    writeCategory('myth', {'gods': [q('gods_001', text: 'Who is Zeus?')]}, order: 1);
    final dist = '${tmp.path}/dist';
    build(Bank.load(tmp.path), dist);
    Directory('${tmp.path}/categories/myth').deleteSync(recursive: true);
    final r = build(Bank.load(tmp.path), dist);
    expect(r.changed, ['-myth']);
    expect(Directory(dist).listSync().any((f) => f.path.contains('myth')), isFalse);
  });

  test('big categories are split into packs of whole subcategories', () {
    final many = [for (var i = 0; i < 40; i++) q('a_${i.toString().padLeft(3, '0')}', text: 'Question number $i about things?')];
    final more = [for (var i = 0; i < 40; i++) q('b_${i.toString().padLeft(3, '0')}', text: 'Another question $i about stuff?')];
    writeCategory('movies', {'a': many, 'b': more});
    final r = build(Bank.load(tmp.path), '${tmp.path}/dist', maxPackBytes: 9000);
    final e = (r.manifest['categories'] as List).single as Map<String, dynamic>;
    final packs = e['packs'] as List;
    expect(packs, hasLength(2));
    expect(packs.map((p) => p['file']), ['movies.p1.v1.json', 'movies.p2.v1.json']);
    expect(packs.map((p) => p['subcategories']), [
      ['a'],
      ['b']
    ]);
  });

  test('reworded questions with the same answer are flagged', () {
    writeCategory('space', {
      'planets': [
        q('planets_001', text: 'Which planet is the largest in our solar system?'),
        q('planets_002', text: 'What is the largest planet in the solar system?'),
        q('planets_003', text: 'Which planet has the most moons in our system?',
            options: ['Saturn', 'Mars', 'Venus', 'Earth'], answer: 0),
      ]
    });
    final warnings = validate(Bank.load(tmp.path)).where((i) => !i.isError).map((i) => i.toString());
    expect(warnings.where((w) => w.contains('reworded duplicate')), hasLength(1));
    expect(warnings.firstWhere((w) => w.contains('reworded')), contains('planets_002'));
  });

  test('new-category and new-sub scaffold valid files', () {
    writeCategory('space', {'planets': [q('planets_001')]});
    newCategory(Bank.load(tmp.path), 'food', 'Food', icon: '🍕');
    newSubcategory(Bank.load(tmp.path), 'food', 'street_food', 'Street food');
    final bank = Bank.load(tmp.path);
    expect(bank.category('food')!.order, 1);
    // Only "has no questions" warnings; no errors.
    expect(errors(), isEmpty);
    expect(() => newCategory(bank, 'food', 'Again'), throwsStateError);
  });
}
