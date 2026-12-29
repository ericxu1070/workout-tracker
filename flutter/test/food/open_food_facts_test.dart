import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/scanner.dart';

const _code = '3017620422003';

String _answer(String product, {int status = 1}) =>
    '{"code":"$_code","status":$status,"product":$product}';

Lookup _parse(String body) => OpenFoodFacts.parse(body, _code);

Product _found(String body) => (_parse(body) as Found).product;

Product _withGrams(Object grams) => _found(
  _answer(
    '{"product_name":"Oats","serving_quantity":$grams,'
    '"nutriments":{"energy-kcal_100g":100}}',
  ),
);

void main() {
  for (final (platform, name) in [
    (TargetPlatform.android, 'Android'),
    (TargetPlatform.iOS, 'iOS'),
  ]) {
    test('a lookup on $name names the app by the ID it was built with, and '
        '$name', () async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final agents = <String?>[];
      server.listen((r) {
        agents.add(r.headers.value(HttpHeaders.userAgentHeader));
        r.response.write(_answer('{}'));
        r.response.close();
      });
      final local = HttpClient()
        ..connectionFactory = (_, _, _) =>
            Socket.startConnect(server.address, server.port);
      await HttpOverrides.runZoned(
        () => OpenFoodFacts.lookup(_code, 'org.example.lifts/4.1'),
        createHttpClient: (_) => local,
      );
      expect(agents, ['org.example.lifts/4.1 ($name)']);
    });
  }

  test('a serving count is used as it is', () {
    expect(
      _found(
        _answer(
          '{"product_name":"Hazelnut spread","brands":"Nutella, Ferrero",'
          '"serving_size":"15 g","serving_quantity":15,'
          '"nutriments":{"energy-kcal_100g":539,"energy-kcal_serving":80.9}}',
        ),
      ),
      const Product(_code, 'Hazelnut spread', 'Nutella', 81, '15 g'),
    );
  });

  test('per 100 g times the serving when the serving has no count', () {
    final p = _found(
      _answer(
        '{"product_name":"Oats","serving_quantity":"40",'
        '"nutriments":{"energy-kcal_100g":375}}',
      ),
    );
    expect((p.kcal, p.serving), (150, '40 g'));
  });

  test('per 100 g with no serving size is a 100 g serving', () {
    final p = _found(
      _answer('{"product_name":"Rice","nutriments":{"energy-kcal_100g":360}}'),
    );
    expect((p.kcal, p.serving), (360, '100 g'));
  });

  test('kilojoules become kilocalories', () {
    expect(
      _found(
        _answer(
          '{"product_name":"Juice","nutriments":{"energy-kj_100g":418.4}}',
        ),
      ).kcal,
      100,
    );
    expect(
      _found(
        _answer('{"product_name":"Juice","nutriments":{"energy_100g":209.2}}'),
      ).kcal,
      50,
    );
  });

  test('absurd counts are dropped', () {
    for (final kcal in ['53900', '-5']) {
      expect(
        _parse(
          _answer(
            '{"product_name":"Typo","nutriments":{"energy-kcal_100g":$kcal}}',
          ),
        ),
        isA<NoCalories>(),
      );
    }
  });

  test('a serving count far from what its grams hold falls back', () {
    expect(
      _found(
        _answer(
          '{"product_name":"Bar","serving_quantity":50,'
          '"nutriments":{"energy-kcal_100g":400,"energy-kcal_serving":2000}}',
        ),
      ).kcal,
      200,
    );
  });

  test('missing fields say what is missing', () {
    expect(_parse(_answer('{"product_name":"Mystery"}')), isA<NoCalories>());
    expect(
      _parse(_answer('{"product_name":"Mystery","nutriments":{}}')),
      isA<NoCalories>(),
    );
    expect(
      _parse(_answer('{"nutriments":{"energy-kcal_100g":100}}')),
      isA<NotFound>(),
    );
    expect(
      _parse(
        '{"code":"$_code","status":0,"status_verbose":"product not found"}',
      ),
      isA<NotFound>(),
    );
    expect(
      _found(
        _answer('{"brands":"Crisps","nutriments":{"energy-kcal_100g":530}}'),
      ).name,
      'Crisps',
    );
  });

  test('names and brands are trimmed, cut at 80 units, and blank is none', () {
    final long = 'é' * 90;
    final p = _found(
      _answer(
        '{"product_name":"  $long ","brands":" , Ferrero",'
        '"nutriments":{"energy-kcal_100g":100}}',
      ),
    );
    expect((p.name, p.brand), ('é' * 80, null));
    expect(
      _found(
        _answer(
          '{"product_name":"\\t ","generic_name":"Oats",'
          '"nutriments":{"energy-kcal_100g":100}}',
        ),
      ).name,
      'Oats',
    );
  });

  test('status and numbers are read in any form JSON writes them', () {
    expect(
      _found(
        _answer(
          '{"product_name":"Rice","nutriments":{"energy-kcal_100g":"3.6e2"}}',
          status: 1,
        ),
      ).kcal,
      360,
    );
    expect(
      _parse(
        '{"code":"$_code","status":"1","product":{"product_name":"Rice",'
        '"nutriments":{"energy-kcal_100g":360}}}',
      ),
      isA<Found>(),
    );
    expect(
      _parse(
        _answer(
          '{"product_name":"Rice","nutriments":{"energy-kcal_100g":"NaN"}}',
        ),
      ),
      isA<NoCalories>(),
    );
  });

  test('a serving of grams prints as Java prints it to one place', () {
    expect(
      [
        for (final g in [
          '40',
          '12.25',
          '0.35',
          '0.15',
          '2.45',
          '9.96',
          '33.33333',
          '0.05',
          '1e-7',
        ])
          _withGrams(g).serving,
      ],
      [
        '40 g',
        '12.3 g',
        '0.4 g',
        '0.2 g',
        '2.5 g',
        '10.0 g',
        '33.3 g',
        '0.1 g',
        '0.0 g',
      ],
    );
  });

  test('an answer that is not JSON fails', () {
    for (final body in ['<html>Bad gateway</html>', '', '[1,2]']) {
      expect(_parse(body), isA<Failed>());
    }
  });

  test('only retail barcodes are looked up', () async {
    expect(OpenFoodFacts.valid('12345670'), isTrue);
    expect(OpenFoodFacts.valid(_code), isTrue);
    expect(OpenFoodFacts.valid('https://example.com'), isFalse);
    expect(OpenFoodFacts.valid('1234'), isFalse);
    expect(OpenFoodFacts.valid('١٢٣٤٥٦٧٨'), isFalse);
    expect(await OpenFoodFacts.lookup('../../users', 'test'), isA<NotFound>());
  });

  test('a UPC-E code is looked up as its UPC-A', () {
    expect(Scanner.digits('04252614', upcE: true), '042100005264');
    expect(Scanner.upcA('01234536'), '012300000456');
    expect(Scanner.upcA('01234546'), '012340000056');
    expect(Scanner.upcA('01234596'), '012345000096');
    expect(Scanner.digits('04252614', upcE: false), '04252614');
  });

  test('an answer past one megabyte fails', () async {
    final ok = _answer(
      '{"product_name":"Rice","nutriments":{"energy-kcal_100g":360}}',
    );
    final found = await OpenFoodFacts.answer(
      200,
      Stream.value(utf8.encode(ok)),
      _code,
    ) as Found;
    expect(found.product.kcal, 360);
    var read = 0;
    final endless = Stream.periodic(Duration.zero, (_) {
      read += 8192;
      return List.filled(8192, 0x78);
    });
    expect(await OpenFoodFacts.answer(200, endless, _code), isA<Failed>());
    expect(read, lessThanOrEqualTo(OpenFoodFacts.maxBody + 8192));
    expect(await OpenFoodFacts.answer(404, null, _code), isA<NotFound>());
    expect(await OpenFoodFacts.answer(500, null, _code), isA<Failed>());
  });
}
