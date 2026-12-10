import 'dart:convert';

import 'package:arkham_decks/deck.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
