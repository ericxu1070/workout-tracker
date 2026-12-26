import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/log/time.dart';

final _noon = Stamp(Day(2026, 11, 10), 12 * 3600 + 30 * 60 + 5, -8 * 3600);
const _base = '20261110T123005-0800';

final class _CopyWriter implements MealPhotoWriter {
  @override
  Future<void> write(File source, File out, Stamp at) async {
    final bytes = source.readAsBytesSync();
    if (bytes.isEmpty) throw const FormatException('not a photo');
    out.writeAsBytesSync(bytes);
  }
}

void main() {
  test('meal groups part at 04:00, 11:00 and 16:00; until 04:00 is the day '
      'before', () {
    final day = _noon.date;
    Stamp t(int h, int m) => Stamp(day, h * 3600 + m * 60, _noon.offset);
    for (final (h, m, group, d) in [
      (0, 0, MealGroup.dinner, day.minusDays(1)),
      (3, 59, MealGroup.dinner, day.minusDays(1)),
      (4, 0, MealGroup.breakfast, day),
      (10, 59, MealGroup.breakfast, day),
      (11, 0, MealGroup.lunch, day),
      (15, 59, MealGroup.lunch, day),
      (16, 0, MealGroup.dinner, day),
      (23, 59, MealGroup.dinner, day),
    ]) {
      expect(MealGroup.of(t(h, m)), group, reason: '$h:$m');
      expect(foodDay(t(h, m)), d, reason: '$h:$m');
    }
    expect(
      MealGroup.of(Stamp(day, 10 * 3600 + 59 * 60 + 59, 0)),
      MealGroup.breakfast,
    );
  });

  late Directory dir;
  late FoodLog log;
  var n = 0;

  File photo([String body = 'jpeg']) =>
      File('${dir.path}/cam${n++}.jpg')..writeAsStringSync(body);

  List<String> names(Meal m) => [
    for (final p in m.photos) p.uri.pathSegments.last,
  ];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('food');
    log = FoodLog(DirShelf(Directory('${dir.path}/food')), _CopyWriter());
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('names round trip with their offset', () {
    expect(FoodLog.name(_noon), '$_base.jpg');
    expect(FoodLog.name(_noon, 3), '${_base}_3.jpg');
    expect(FoodLog.parse(FoodLog.name(_noon)), _noon);
    expect(FoodLog.parse('$_base.jpg.tmp'), isNull);
    expect(FoodLog.parse('notes.jpg'), isNull);
    expect(FoodLog.scanName(_noon), '$_base.scan');
  });

  test('a start clears copies of picked photos left half made, and nothing '
      'else', () {
    final kept = ['$_base.jpg', '$_base.jpg.tmp', 'picked-1.jpg', 'order.json'];
    final left = [
      'picked-0.jpg.tmp',
      'picked-12.jpg.tmp.raw',
      'picked-3.jpg.tmp.raw.part-Ab12Cd',
    ];
    final food = Directory('${dir.path}/food')..createSync();
    for (final n in [...kept, ...left]) {
      File('${food.path}/$n').writeAsStringSync('jpeg');
    }
    DirShelf(food);
    expect({
      for (final f in food.listSync()) f.uri.pathSegments.last,
    }, kept.toSet());
  });

  test('only numbered suffixes from two are meal photos', () {
    for (final bad in ['_1', '_0', '_02', '_x', '_', '_2_3', '_2147483648']) {
      expect(FoodLog.parse('$_base$bad.jpg'), isNull, reason: bad);
    }
    expect(FoodLog.parse('${_base}_2147483647.jpg'), _noon);
  });

  test('a name reads as java.time reads uuuuMMdd\'T\'HHmmssxx', () {
    Stamp at(int y, int mo, int d, int s, int o) => Stamp(Day(y, mo, d), s, o);
    final cases = {
      '20260230T120000+0000': at(2026, 2, 28, 43200, 0),
      '20241131T000000+0100': at(2024, 11, 30, 0, 3600),
      '20261231T240000+0000': at(2027, 1, 1, 0, 0),
      '20261110T240001+0000': null,
      '20261110T120060+0000': null,
      '20261110T120000+1900': null,
      '20261110T120000-0000': at(2026, 11, 10, 43200, 0),
      '20261110T120000+0560': null,
      '20261110T120000Z': null,
      '20261110T120000+08': null,
      '20261310T120000+0000': null,
      '+120261110T120000+0000': at(12026, 11, 10, 43200, 0),
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      expect(FoodLog.parse('$key.jpg'), value, reason: key);
    }
  });

  test('a name drops offset seconds and signs a five-digit year', () {
    expect(
      FoodLog.name(Stamp(Day(2026, 11, 10), 0, 5 * 3600 + 30 * 60 + 15)),
      '20261110T000000+0530.jpg',
    );
    expect(
      FoodLog.name(Stamp(Day(12026, 11, 10), 0, 0)),
      '+120261110T000000+0000.jpg',
    );
  });

  test(
    'add saves, lists and deletes the sources; a held second moves on',
    () async {
      final cam = photo();
      final meal = await log.add([cam], _noon);
      expect(cam.existsSync(), isFalse);
      expect(meal.at, _noon);
      expect(names(meal), ['$_base.jpg']);
      final second = await log.add([photo()], _noon);
      expect(second.at, _noon.plusSeconds(1));
      expect(log.meals(), [meal, second]);
      expect(await log.delete(meal), isTrue);
      expect(log.meals(), [second]);
    },
  );

  test('a meal\'s photos share its time and count as one meal', () async {
    final meal = await log.add([photo(), photo(), photo()], _noon);
    expect(names(meal), ['$_base.jpg', '${_base}_2.jpg', '${_base}_3.jpg']);
    expect(log.meals(), [meal]);
  });

  test('a new meal never joins an older one', () async {
    final meal = await log.add([photo(), photo()], _noon);
    expect(await log.removePhoto(meal, meal.photos[0]), isTrue);
    final left = log.meals().single;
    expect(names(left), ['${_base}_2.jpg']);
    final next = await log.add([photo()], _noon);
    expect(next.at, _noon.plusSeconds(1));
    expect(log.meals(), hasLength(2));
    expect(await log.removePhoto(meal, meal.photos[0]), isTrue);
    expect(log.meals(), hasLength(2));
  });

  test('two meals a second apart stay two meals', () async {
    await log.add([photo(), photo()], _noon);
    await log.add([photo(), photo()], _noon.plusSeconds(1));
    expect([for (final m in log.meals()) m.photos.length], [2, 2]);
  });

  test('an unreadable photo is not saved', () async {
    await expectLater(log.add([photo('')], _noon), throwsFormatException);
    expect(log.meals(), isEmpty);
    await expectLater(log.add([], _noon), throwsArgumentError);
  });

  test('a folder keeps its own meals; moving one takes its photos along, '
      'and an app shelf writes nothing beside a photo', () async {
    final shelf = log.shelf as DirShelf;
    final arms = await log.add([photo(), photo()], _noon, 'Arms');
    final loose = await log.add([photo()], _noon.plusSeconds(60));
    expect(log.meals('Arms'), [arms]);
    expect(log.meals(''), [loose]);
    expect(log.folderOf(arms.photos[1]), 'Arms');
    expect(await log.move([arms], 'Legs'), isTrue);
    expect(log.meals('Arms'), isEmpty);
    expect(
      [for (final m in log.meals('Legs')) names(m)],
      [
        ['$_base.jpg', '${_base}_2.jpg'],
      ],
    );
    expect(
      [
        for (final f in shelf.dir.listSync(recursive: true))
          f.path.substring(shelf.dir.path.length),
      ]..sort(),
      [
        '/20261110T123105-0800.jpg',
        '/Arms',
        '/Legs',
        '/Legs/$_base.jpg',
        '/Legs/${_base}_2.jpg',
      ],
    );
    expect(await log.deleteAll(log.meals()), isTrue);
    expect(log.meals(), isEmpty);
  });

  test('a failed write leaves no scratch file and tells listeners', () async {
    var told = 0;
    log.addListener(() => told++);
    await expectLater(log.add([photo('')], _noon), throwsFormatException);
    expect(Directory('${dir.path}/food').listSync(), isEmpty);
    expect(told, 1);
  });
}
