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
