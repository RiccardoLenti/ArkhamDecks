import 'dart:io';
import 'dart:typed_data';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/deck.dart';
import 'package:arkham_decks/investigator_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  late Directory directory;
  late Database db;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory = Directory.systemTemp.createTempSync('arkham_db');
    db = await DatabaseHelper.open(
      directory.path,
      ByteData.sublistView(
        File(join('assets', 'db', 'app.db')).readAsBytesSync(),
      ),
    );
  });

  tearDownAll(() async {
    await db.close();
    directory.deleteSync(recursive: true);
  });

  Future<SimplifiedCard> card(String code) async {
    const taboo = TabooClause(null);
    final rows = await db.rawQuery(
      'SELECT card_simplified.*, ${taboo.columns('card_simplified')} '
      'FROM card_simplified ${taboo.join('card_simplified')} '
      'WHERE card_simplified.code = ?',
      [...taboo.args, code],
    );

    return SimplifiedCard.fromMap(rows.first);
  }

  group('a not after allow options means unless', () {
    late InvestigatorFilter rex;
    late Set<String> pool;

    setUpAll(() async {
      final parallelRex = await card('90078');
      rex = InvestigatorFilter(
        parallelRex.deckOptions,
        investigator: await card('02002'),
      );
      final clause = rex.whereClause;
      pool =
          (await db.rawQuery(
            'SELECT code FROM card_simplified WHERE ${clause.sql}',
            [...clause.args],
          )).map((row) => row['code'] as String).toSet();
    });

    for (final (code, allowed) in [
      ('07037', true),
      ('07160', true),
      ('10051', false),
      ('06278', false),
      ('01030', true),
    ]) {
      test('$code is ${allowed ? 'allowed' : 'banned'}', () async {
        expect(rex.allows(await card(code)), allowed);
        expect(pool.contains(code), allowed);
      });
    }

    test('a not from another card stays a flat ban', () async {
      final filter = InvestigatorFilter(
        (await card('01001')).deckOptions,
        investigator: await card('01001'),
      )..setExtraOptions([onYourOwnOptions]);

      expect(filter.allows(await card('01018')), false);
    });
  });

  group('Subject 5U-21', () {
    late InvestigatorFilter subject;
    late Set<String> pool;

    setUpAll(() async {
      final investigator = await card('89001');
      subject = InvestigatorFilter(
        investigator.deckOptions,
        investigator: investigator,
        requiredCodes:
            Deck.requiredCards(
              investigator.deckRequirements!,
            ).expand((codes) => codes).toList(),
      );
      final clause = subject.whereClause;
      pool =
          (await db.rawQuery(
            'SELECT code FROM card_simplified WHERE ${clause.sql}',
            [...clause.args],
          )).map((row) => row['code'] as String).toSet();
    });

    for (final (code, allowed) in [
      ('01020', true),
      ('01028', false),
      ('02194', true),
      ('02158', false),
      ('08125', false),
      ('89002', true),
    ]) {
      test('$code is ${allowed ? 'allowed' : 'banned'}', () async {
        expect(subject.allows(await card(code)), allowed);
        expect(pool.contains(code), allowed);
      });
    }

    test('starts with two random basic weaknesses', () async {
      DatabaseHelper.database = db;
      await Deck.initInDb('Subject', await card('89001'), const {});
      final placeholder =
          (await db.query(
            'deck_cards',
            where:
                "card_code = '01000' AND deck_id = (SELECT MAX(id) FROM decks)",
          )).single;

      expect(placeholder['count'], 2);
    });
  });

  test('a chosen option can grow the deck', () async {
    final wendy = await card('90037');
    final deck = testDeck(
      wendy.deckOptions!,
      deckRequirements: wendy.deckRequirements,
      selections: const {'option_selected': 'both'},
    );

    expect(deck.size, 35);
  });

  test('a deck with a parallel back takes its requirements', () async {
    final id = await db.insert('decks', {
      'name': 'Roland',
      'investigator_code': '01001',
      'alternate_back': '90024',
    });
    final row =
        (await db.rawQuery(
          'SELECT investigator.code, '
          'investigator_resolved.printed_deck_options AS deck_options '
          'FROM decks '
          'JOIN cards AS investigator ON investigator.code = '
          'IFNULL(decks.alternate_front, decks.investigator_code) '
          'JOIN card_simplified AS investigator_resolved '
          'ON investigator_resolved.code = '
          'IFNULL(decks.alternate_back, decks.investigator_code) '
          'WHERE decks.id = ?',
          [id],
        )).single;

    expect(row['code'], '01001');
    expect(row['deck_options'], (await card('90024')).deckOptions);
  });
}
