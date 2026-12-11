import 'dart:io';

import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/search_filters.dart';
import 'package:arkham_decks/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  late Directory directory;
  late Database db;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory = Directory.systemTemp.createTempSync('arkham_db');
    db = await openTestDatabase(directory);
    Cycle.initValues(await db.query('cycles'), await db.query('packs'));
  });

  tearDownAll(() async {
    await db.close();
    directory.deleteSync(recursive: true);
  });

  Future<Set<String>> search(String text, {required bool includeText}) async {
    final filters = SearchFilters()..updateSearchText(text);
    if (includeText) {
      filters.toggleIncludeText();
    }
    final cards = await filters.queryDb();

    return cards.sections
        .expand((section) => section.cards)
        .map((card) => card.code)
        .toSet();
  }

  test('names only by default', () async {
    final codes = await search('firearm', includeText: false);

    expect(codes, isNot(contains('01026')));
  });

  test('card text once opted in', () async {
    final codes = await search('firearm', includeText: true);

    expect(codes, containsAll(['01026', '08087', '08089']));
  });

  test('names match with or without diacritics', () async {
    expect(await search('kohaku', includeText: false), contains('10012'));
    expect(await search('Kōhaku', includeText: false), contains('10012'));
    expect(
      await search('the folklorist', includeText: false),
      contains('10012'),
    );
  });

  test('owned only keeps the lists to the collection', () async {
    Settings.instance.initValues([
      {'key': 'collection', 'value': 'core_2026'},
      {'key': 'owned_only', 'value': '1'},
    ]);
    addTearDown(() => Settings.instance.initValues(const []));

    final codes = await search('', includeText: false);

    expect(codes, contains('01020'));
    expect(codes, isNot(contains('01031')));
  });
}
