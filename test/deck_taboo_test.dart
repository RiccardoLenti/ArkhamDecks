import 'dart:io';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/decks_screen.dart';
import 'package:arkham_decks/deck.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  late Directory directory;
  late Database db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('arkham_db');
    db = await openTestDatabase(directory);
    TabooClause.initValues(await db.query('taboos', orderBy: 'code'));

    for (final (id, taboo) in [(1, TabooClause.none), (2, null)]) {
      await db.insert('decks', {
        'id': id,
        'name': 'Roland',
        'investigator_code': '01001',
        'taboo': taboo,
      });
      await db.insert('deck_cards', {
        'deck_id': id,
        'card_code': '10031',
        'count': 2,
        'side_deck': 0,
      });
    }
  });

  tearDown(() async {
    await db.close();
    directory.deleteSync(recursive: true);
  });

  Future<Deck> deck(int id) async => (await fetchDecks(id: id)).single.deck;

  test('the deck list counts each deck with its own taboo list', () async {
    final xp = {
      for (final summary in await fetchDecks())
        summary.deck.id: summary.xpCount,
    };

    expect(xp, {1: 2, 2: 4});
  });

  test('a deck loads its cards with its own taboo list', () async {
    final untabooed = await deck(1);
    final tabooed = await deck(2);
    await untabooed.fetchCards();
    await tabooed.fetchCards();

    expect(untabooed.deckCards.single.taboo, isNull);
    expect(tabooed.deckCards.single.taboo?.xp, 1);
    expect(untabooed.toArkhamDb()['taboo_id'], isNull);
    expect(tabooed.toArkhamDb()['taboo_id'], 10);
  });

  test('a new deck stores the chosen taboo list', () async {
    final rows = await db.rawQuery(
      'SELECT * FROM card_simplified WHERE code = ?',
      ['01001'],
    );
    await Deck.initInDb(
      'Roland',
      SimplifiedCard.fromMap(rows.single),
      const {},
      taboo: '009',
    );

    final stored = await db.query('decks', where: 'id > 2');

    expect(stored.single['taboo'], '009');
  });
}
