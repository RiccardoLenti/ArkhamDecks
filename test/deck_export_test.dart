import 'dart:convert';
import 'dart:io';

import 'package:arkham_decks/deck.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  test('a deck exports as ArkhamDB slots and meta', () {
    final deck = testDeck(
      tonyOptions,
      selections: const {'faction_selected': 'guardian'},
    );
    final shotgun = testCard(code: '01029', faction: 'guardian');

    addCards(deck, [shotgun, shotgun]);
    addCards(deck, [testCard(code: '01030', faction: 'seeker')], side: true);
    deck.removeCard(DeckCard(shotgun, 0, false));
    deck.removeCard(DeckCard(shotgun, 0, false));
    addCards(deck, [testCard(code: '01020', faction: 'guardian')]);

    final exported = deck.toArkhamDb();

    expect(exported['investigator_code'], '00001');
    expect(exported['slots'], {'01020': 1});
    expect(exported['sideSlots'], {'01030': 1});
    expect(jsonDecode(exported['meta']), {'faction_selected': 'guardian'});
  });

  test('an ArkhamDB link maps to the public API', () {
    expect(
      Deck.arkhamDbApiUrl('https://arkhamdb.com/deck/view/123456'),
      Uri.parse('https://arkhamdb.com/api/public/deck/123456'),
    );
    expect(
      Deck.arkhamDbApiUrl('arkhamdb.com/decklist/view/42/some-name-1.0'),
      Uri.parse('https://arkhamdb.com/api/public/decklist/42'),
    );
    expect(Deck.arkhamDbApiUrl('{"investigator_code": "01001"}'), isNull);
  });

  group('import', () {
    late Directory directory;
    late Database db;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      directory = Directory.systemTemp.createTempSync('arkham_db');
      db = await openTestDatabase(directory);
    });

    tearDown(() async {
      await db.close();
      directory.deleteSync(recursive: true);
    });

    test('an ArkhamDB deck lands with its cards and choices', () async {
      await Deck.importArkhamDb({
        'name': 'Imported Rex',
        'investigator_code': '01002',
        'slots': {'01030': 2, '01031': 1},
        'sideSlots': [],
        'meta': '{"alternate_back":"90078","deck_size_selected":"40"}',
        'xp': 5,
      });

      final deck = (await db.query('decks')).single;
      expect(deck['name'], 'Imported Rex');
      expect(deck['alternate_back'], '90078');
      expect(deck['alternate_front'], isNull);
      expect(jsonDecode(deck['selections'] as String), {
        'deck_size_selected': '40',
      });
      expect(deck['xp'], 5);
      expect(
        {
          for (final row in await db.query('deck_cards'))
            row['card_code']: row['count'],
        },
        {'01030': 2, '01031': 1},
      );
    });

    test('an unknown investigator is refused', () async {
      await expectLater(
        Deck.importArkhamDb({'investigator_code': '01030', 'slots': {}}),
        throwsFormatException,
      );
      expect(await db.query('decks'), isEmpty);
    });
  });
}
