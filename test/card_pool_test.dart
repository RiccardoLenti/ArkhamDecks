import 'dart:io';

import 'package:arkham_decks/deck.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/search_filters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  late Database db;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    db = await databaseFactory.openDatabase(
      join(Directory.current.path, 'assets', 'db', 'app.db'),
      options: OpenDatabaseOptions(readOnly: true),
    );
    Cycle.initValues(await db.query('cycles'), await db.query('packs'));
  });

  tearDownAll(() => db.close());

  Future<Set<String>> pool(List<String> packs) async {
    final clause = SqlClause.printedIn(packs);
    final rows = await db.rawQuery(
      'SELECT code FROM card_simplified WHERE ${clause.sql}',
      clause.args,
    );

    return rows.map((row) => row['code'] as String).toSet();
  }

  test('a reprint belongs to every pack that printed it', () async {
    final codes = await pool(['core_2026']);

    expect(codes, containsAll(['01020', '12001']));
    expect(codes, isNot(contains('01031')));
    expect(await pool(['core']), contains('01020'));
  });

  test('the current pool is every chapter 2 pack', () {
    final deck = Deck(
      id: 1,
      name: 'test',
      investigator: testDeck('[]').investigator,
      deckOptions: '[]',
      deckRequirements: 'size:30',
      cardPool: Deck.currentPool,
    );

    expect(deck.poolPacks.toSet(), {
      'core_2026',
      'tom',
      'car',
      'and',
      'mar',
      'mig',
    });
    expect(testDeck('[]').poolPacks, isEmpty);
  });

  test('a custom pool is the packs it lists', () {
    final deck = Deck(
      id: 1,
      name: 'test',
      investigator: testDeck('[]').investigator,
      deckOptions: '[]',
      deckRequirements: 'size:30',
      cardPool: 'core,dwl',
    );

    expect(deck.poolPacks, ['core', 'dwl']);
  });

  group('a current pool deck', () {
    late Directory directory;
    late Database userDb;

    setUp(() async {
      directory = Directory.systemTemp.createTempSync('arkham_db');
      userDb = await openTestDatabase(directory);
    });

    tearDown(() async {
      await userDb.close();
      directory.deleteSync(recursive: true);
    });

    Future<Deck> deckWith(List<String> codes) async {
      await userDb.insert('decks', {'id': 1, 'name': 'Rex'});
      for (final code in codes) {
        await userDb.insert('deck_cards', {
          'deck_id': 1,
          'card_code': code,
          'count': 1,
          'side_deck': 0,
        });
      }
      final deck = Deck(
        id: 1,
        name: 'Rex',
        investigator: testDeck('[]').investigator,
        deckOptions: seekerOptions,
        deckRequirements: 'size:30',
        cardPool: Deck.currentPool,
      );
      await deck.fetchCards();
      return deck;
    }

    test('reports a card printed only in chapter 1', () async {
      final deck = await deckWith(['01030', '01031']);

      expect(deck.validate(), DeckError.outOfPool);

      await deck.updateCardPool(null);

      expect(deck.validate(), DeckError.notEnoughCards);
    });

    test('accepts a chapter 1 card reprinted in chapter 2', () async {
      final deck = await deckWith(['01030']);

      expect(deck.validate(), DeckError.notEnoughCards);
    });
  });
}
