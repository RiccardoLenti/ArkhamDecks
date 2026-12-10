import 'dart:io';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/deck_choices.dart';
import 'package:arkham_decks/investigator_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  group('relaxed pool', () {
    late Database db;
    late SimplifiedCard roland;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      db = await databaseFactory.openDatabase(
        join(Directory.current.path, 'assets', 'db', 'app.db'),
        options: OpenDatabaseOptions(readOnly: true),
      );
      const taboo = TabooClause(null);
      roland = SimplifiedCard.fromMap(
        (await db.rawQuery(
          'SELECT card_simplified.*, ${taboo.columns('card_simplified')} '
          'FROM card_simplified ${taboo.join('card_simplified')} '
          "WHERE card_simplified.code = '01001'",
          taboo.args,
        )).first,
      );
    });

    tearDownAll(() => db.close());

    Future<Set<String>> pool({required bool relaxed}) async {
      final filter = InvestigatorFilter(
        roland.deckOptions,
        investigator: roland,
        requiredCodes: const ['01006', '01007'],
      )..setRelaxed(relaxed);
      final clause = filter.whereClause;
      final rows = await db.rawQuery(
        'SELECT code FROM card_simplified WHERE ${clause.sql}',
        [...clause.args],
      );

      return rows.map((row) => row['code'] as String).toSet();
    }

    test('the strict pool hides off-class cards', () async {
      final codes = await pool(relaxed: false);

      expect(codes, containsAll(['01006', '01007', '01020']));
      expect(codes, isNot(contains('01060')));
    });

    test('the relaxed pool shows them, but not other signatures', () async {
      final codes = await pool(relaxed: true);

      expect(codes, containsAll(['01006', '01007', '01020', '01060']));
      expect(codes, isNot(contains('01008')));
      expect(codes, isNot(contains('01002')));
    });
  });

  group('deck size follows the taboo list', () {
    const tabooMandyOptions =
        '[{"faction": ["seeker", "neutral"], "level": {"min": 0, "max": 5}}]';

    test('a chosen size holds while the choice exists', () {
      final deck = testDeck(
        mandyOptions,
        deckRequirements: 'size:30, card:06008, card:06009',
        selections: const {deckSizeKey: '40'},
      );

      expect(deck.size, 40);
    });

    test('a chosen size is ignored once the list removes the choice', () {
      final deck = testDeck(
        tabooMandyOptions,
        deckRequirements: 'size:50, card:06008, card:06009',
        selections: const {deckSizeKey: '30'},
      );

      expect(deck.size, 50);
    });
  });
}
