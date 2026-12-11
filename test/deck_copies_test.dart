import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/deck.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

void main() {
  const options =
      '[{"faction": ["guardian", "neutral"], "level": {"min": 0, "max": 5}}]';

  SimplifiedCard guardian(String code, {String? name, int level = 0}) =>
      testCard(code: code, name: name, faction: 'guardian', level: level);

  test('copies count by title across levels', () {
    final deck = testDeck(options);
    final basic = guardian('01017', name: 'Physical Training');

    addCards(deck, [
      basic,
      basic,
      guardian('50001', name: 'Physical Training', level: 2),
    ]);

    expect(deck.validate()?.text, DeckError.tooManyCopies.text);
  });

  test('a bought Thrice Spoken box allows a third Power Word', () {
    final powerWord = guardian('09081', name: 'Power Word');
    final partial = testDeck(options, selections: {'cus_09081': '0|1,7|2'});
    final bought = testDeck(options, selections: {'cus_09081': '0|1,7|3'});

    addCards(partial, [powerWord, powerWord]);
    addCards(bought, [powerWord, powerWord]);

    expect(partial.canAdd(powerWord, side: false), isFalse);
    expect(bought.canAdd(powerWord, side: false), isTrue);
    addCards(bought, [powerWord]);
    expect(bought.lookup(powerWord, side: false).count, 3);
    expect(bought.validate()?.text, isNot(DeckError.tooManyCopies.text));
    expect(bought.canAdd(powerWord, side: false), isFalse);
    expect(bought.thirdCopyCards.single.code, '09081');
  });

  test('myriad titles allow three copies across subtitles', () {
    final deck = testDeck(options);

    addCards(deck, [
      for (final code in ['06241', '06242', '06243'])
        SimplifiedCard.fromMap({
          'code': code,
          'name': 'Empower Self',
          'faction_code': 'guardian',
          'type_code': 'asset',
          'xp': 2,
          'deck_limit': 1,
          'myriad': 1,
        }),
    ]);

    expect(deck.validate()?.text, isNot(DeckError.tooManyCopies.text));
  });

  test('Eldritch Brand caps the branded spell at one copy', () {
    final shrivelling = testCard(
      code: '01060',
      name: 'Shrivelling',
      faction: 'guardian',
      traits: 'Spell.',
    );
    final deck = testDeck(options, selections: {'attachments_11080': '01060'});

    addCards(deck, [shrivelling, shrivelling]);
    expect(deck.brandedSpell, isNull);
    expect(deck.lookup(shrivelling, side: false).count, 2);

    addCards(deck, [
      testCard(code: '11080', name: 'Eldritch Brand', level: 5, deckLimit: 1),
    ]);
    expect(deck.brandedSpell, '01060');
    expect(deck.brandableSpells.single.code, '01060');
    expect(deck.validate()?.text, DeckError.tooManyCopies.text);
    expect(deck.canAdd(shrivelling, side: false), isFalse);
  });

  test('Underworld Support caps every title at one', () {
    final deck = testDeck(options);
    final machete = guardian('01020', name: 'Machete');

    addCards(deck, [
      testCard(code: '08046', faction: 'rogue', deckLimit: 1),
      machete,
    ]);
    expect(deck.validate()?.text, isNot(DeckError.tooManyCopies.text));

    addCards(deck, [machete]);
    expect(deck.validate()?.text, DeckError.tooManyCopies.text);
  });

  test('Underworld Support leaves weaknesses alone', () {
    final deck = testDeck(options);
    final weakness = testCard(
      code: '01102',
      subtype: 'basicweakness',
      level: null,
    );

    addCards(deck, [
      testCard(code: '08046', faction: 'rogue', deckLimit: 1),
      weakness,
      weakness,
    ]);

    expect(deck.validate()?.text, isNot(DeckError.tooManyCopies.text));
  });

  test('the two Precious Mementos are separate titles', () {
    final deck = testDeck(options);

    addCards(deck, [
      testCard(
        code: '08114',
        name: 'Precious Memento',
        subname: 'From a Former Life',
        faction: 'neutral',
        level: 4,
        deckLimit: 1,
      ),
      testCard(
        code: '08115',
        name: 'Precious Memento',
        subname: 'From a Future Life',
        faction: 'neutral',
        level: 4,
        deckLimit: 1,
      ),
    ]);

    expect(deck.validate()?.text, isNot(DeckError.tooManyCopies.text));
  });
}
