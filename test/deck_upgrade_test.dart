import 'dart:io';
import 'dart:typed_data';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/deck.dart';
import 'package:arkham_decks/decks_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory directory;
  late Database db;

  final roland = ArkhamCard.fromMap({
    'code': '01001',
    'name': 'Roland Banks',
    'faction_code': 'guardian',
    'type_code': 'investigator',
    'deck_limit': 1,
    'is_unique': 1,
  });

  Deck rolandDeck(int id, {int? previousDeck, int? xp}) => Deck(
    id: id,
    name: 'Roland',
    investigator: roland,
    deckOptions:
        '[{"faction": ["guardian", "neutral"], "level": {"min": 0, "max": 5}}]',
    deckRequirements: 'size:30',
    previousDeck: previousDeck,
    xp: xp,
  );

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

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('arkham_db');
    db = await DatabaseHelper.open(
      directory.path,
      ByteData.sublistView(
        File(join('assets', 'db', 'app.db')).readAsBytesSync(),
      ),
    );
    DatabaseHelper.database = db;
    TabooClause.select(null);

    await db.insert('decks', {'id': 1, 'name': 'Roland'});
    for (final code in ['01017', '01020', '01025']) {
      await db.insert('deck_cards', {
        'deck_id': 1,
        'card_code': code,
        'count': 2,
        'side_deck': 0,
      });
    }
  });

  tearDown(() async {
    await db.close();
    directory.deleteSync(recursive: true);
  });

  Future<Deck> upgraded(
    Deck deck,
    int earned, {
    Map<String, int> exiled = const {},
  }) async {
    await deck.upgrade(earned, exiled: exiled);
    final row =
        (await db.query(
          'decks',
          where: 'previous_deck = ?',
          whereArgs: [deck.id],
        )).single;
    final next = rolandDeck(
      row['id'] as int,
      previousDeck: deck.id,
      xp: row['xp'] as int,
    );
    await next.fetchCards();
    return next;
  }

  test('an untouched upgrade spends nothing', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 5);

    expect(first.xpSpent, 0);
    expect(next.xpSpent, 0);
    expect(next.xpAvailable, 5);
    expect(next.deckCards.length, 3);
  });

  test('a same-name upgrade pays the difference', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 5);
    final physicalTraining = await card('01017');

    next.removeCard(DeckCard(physicalTraining, 0, false));
    next.addCard(DeckCard(await card('50001'), 0, false));

    expect(next.xpSpent, 2);
    expect(next.xpAvailable, 3);
  });

  test('new cards cost their level, level 0 costs 1', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 5);

    next.addCard(DeckCard(await card('01018'), 0, false));
    next.addCard(DeckCard(await card('01028'), 0, false));

    expect(next.xpSpent, 3);
  });

  test('myriad copies of the same name and level are paid once', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 10);
    final quickShot = await card('11031');

    for (var i = 0; i < 3; i++) {
      next.addCard(DeckCard(quickShot, 0, false));
    }
    next.addCard(DeckCard(await card('11121'), 0, false));
    next.addCard(DeckCard(await card('11122'), 0, false));

    expect(next.xpSpent, 8);
  });

  Future<void> insertCard(String code, int count) => db.insert('deck_cards', {
    'deck_id': 1,
    'card_code': code,
    'count': count,
    'side_deck': 0,
  });

  test('Adaptable makes two level 0 purchases free per copy', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 10);
    final beatCop = await card('01018');

    next.addCard(DeckCard(await card('02110'), 0, false));
    next.addCard(DeckCard(beatCop, 0, false));
    next.addCard(DeckCard(beatCop, 0, false));
    expect(next.xpSpent, 1);

    next.addCard(DeckCard(await card('01060'), 0, false));
    expect(next.xpSpent, 2);
  });

  test(
    'Down the Rabbit Hole discounts two upgrades and taxes new cards',
    () async {
      await insertCard('08059', 1);
      final first = rolandDeck(1);
      await first.fetchCards();
      final next = await upgraded(first, 10);

      next.removeCard(DeckCard(await card('01017'), 0, false));
      next.addCard(DeckCard(await card('50001'), 0, false));
      expect(next.xpSpent, 1);

      next.addCard(DeckCard(await card('01028'), 0, false));
      next.addCard(DeckCard(await card('01018'), 0, false));
      expect(next.xpSpent, 1 + 3 + 1);
    },
  );

  test('Arcane Research discounts the first spell upgrade', () async {
    await insertCard('04109', 1);
    await insertCard('01060', 2);
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 10);
    final shrivelling = await card('01060');

    next.removeCard(DeckCard(shrivelling, 0, false));
    next.addCard(DeckCard(await card('02154'), 0, false));
    expect(next.xpSpent, 2);

    next.removeCard(DeckCard(shrivelling, 0, false));
    next.addCard(DeckCard(await card('02306'), 0, false));
    expect(next.xpSpent, 2 + 5);
  });

  test(
    'customization boxes bought since the previous version cost their xp',
    () async {
      await db.update('decks', {
        'selections': '{"cus_09081": "0|1"}',
      }, where: 'id = 1');
      final first = rolandDeck(1);
      await first.fetchCards();
      final next = await upgraded(first, 10);
      await next.updateSelections({'cus_09081': '0|1'});

      next.addCard(DeckCard(await card('09081'), 0, false));
      expect(next.xpSpent, 1);

      await next.setThirdCopy('09081', true);
      expect(next.xpSpent, 4);
    },
  );

  test('exiled copies leave the deck and cost xp to buy back', () async {
    await insertCard('02115', 2);
    final first = rolandDeck(1);
    await first.fetchCards();
    expect(first.exileCards.single.code, '02115');

    final next = await upgraded(first, 10, exiled: {'02115': 1});
    final flare = await card('02115');
    expect(next.lookup(flare, side: false).count, 1);
    expect(next.xpSpent, 0);

    next.addCard(DeckCard(await card('01018'), 0, false));
    expect(next.xpSpent, 0);

    next.addCard(DeckCard(flare, 0, false));
    expect(next.xpSpent, 1);
  });

  test('Déjà Vu discounts buying back exiled cards', () async {
    await insertCard('02115', 2);
    await insertCard('60531', 1);
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 10, exiled: {'02115': 2});
    final flare = await card('02115');

    next.addCard(DeckCard(flare, 0, false));
    next.addCard(DeckCard(flare, 0, false));
    expect(next.xpSpent, 0);
  });

  test('a bought deck size increase fills with free level 0 cards', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 10);
    final beatCop = await card('01018');

    next.addCard(DeckCard(await card('06167'), 0, false));
    next.addCard(DeckCard(beatCop, 0, false));
    next.addCard(DeckCard(beatCop, 0, false));
    next.addCard(DeckCard(await card('01060'), 0, false));
    expect(next.xpSpent, 2);
  });

  test(
    'ticking a customization keeps its choice and the other options',
    () async {
      final deck = rolandDeck(1);
      await deck.fetchCards();
      await deck.updateSelections({'cus_09079': '0|0|intellect,1|1'});

      await deck.setCustomization('09079', 1, 2);
      await deck.setCustomization('09079', 0, 1);
      await deck.setCustomization('09079', 4, 0);

      expect(deck.customizationXp('09079', 1), 2);
      expect(deck.selections['cus_09079']!.split(','), {
        '0|1|intellect',
        '1|2',
      });
    },
  );

  test('unspent xp carries over and the adjustment counts', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final second = await upgraded(first, 5);
    second.addCard(DeckCard(await card('01028'), 0, false));
    await second.updateXpAdjustment(1);
    final third = await upgraded(second, 2);

    expect(third.xp, 6);
    expect(
      (await db.query(
        'decks',
        columns: ['xp_spent'],
        where: 'id = ?',
        whereArgs: [second.id],
      )).single['xp_spent'],
      2,
    );
  });

  test('Ascetic gives 10 xp at creation and blocks earning more', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    first.addCard(DeckCard(await card('11095'), 0, false));
    first.addCard(DeckCard(await card('01028'), 0, false));

    expect(first.xp, 10);
    expect(first.xpAvailable, 8);

    final next = await upgraded(first, 5);

    expect(next.xpAvailable, 8);
  });

  test('deleting the latest version removes every version', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 5);

    await next.delete();

    expect(await db.query('decks'), isEmpty);
    expect(await db.query('deck_cards'), isEmpty);
  });
  test('history lists every version, newest first', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 5);
    next.addCard(DeckCard(await card('01030'), 0, false));
    await next.storeCardsToDb();

    final history = await next.history();

    expect(history.map((version) => version.id), [next.id, 1]);
    expect(history.first.changesFrom(history.last), [
      (name: 'Magnifying Glass', level: 0, change: 1),
    ]);
    expect(history.first.xpAvailable, 5);
  });

  test('an upgrade returns the id the new version loads by', () async {
    await db.update('decks', {'investigator_code': '01001'});
    final first = rolandDeck(1);
    await first.fetchCards();

    final nextId = await first.upgrade(3);
    final summary = (await fetchDecks(id: nextId)).single;

    expect(summary.deck.id, nextId);
    expect(summary.deck.previousDeck, 1);
    expect(summary.xpAvailable, 3);
  });

  test('trauma is stored and carried over on upgrade', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    await first.updateTrauma(1, 2);

    await first.upgrade(0);
    final row =
        (await db.query(
          'decks',
          where: 'previous_deck = ?',
          whereArgs: [1],
        )).single;

    expect((row['physical_trauma'], row['mental_trauma']), (1, 2));
  });

  test('undoing an upgrade makes the previous version the latest', () async {
    final first = rolandDeck(1);
    await first.fetchCards();
    final next = await upgraded(first, 5);

    await next.undoUpgrade();

    final decks = await db.query('decks');
    expect(decks.map((row) => row['id']), [1]);
    expect(decks.single['next_deck'], isNull);
    expect(
      await db.query('deck_cards', where: 'deck_id = ?', whereArgs: [next.id]),
      isEmpty,
    );
  });

  test('a new Lily Chen deck starts with her Disciplines', () async {
    await Deck.initInDb('Lily', await card('08010'), const {});
    final rows = await db.query(
      'deck_cards',
      where: 'deck_id = (SELECT MAX(id) FROM decks)',
    );

    expect(
      rows.map((row) => row['card_code']),
      containsAll(['08011a', '08012a', '08013a', '08014a', '08015']),
    );
  });
}
