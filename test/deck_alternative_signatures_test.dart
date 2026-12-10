import 'package:arkham_decks/deck.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

const requirements =
    'size:30, card:01006:98005:90030, card:01007:98006:90031, random:subtype:basicweakness';

void main() {
  test('standard signatures are the default', () {
    expect(Deck.initialSignatureCodes(requirements), {'01006', '01007'});
  });

  test('advanced signatures replace the standard pair', () {
    expect(
      Deck.initialSignatureCodes(
        requirements,
        standardSignatures: false,
        advancedSignatures: true,
      ),
      {'90030', '90031'},
    );
  });

  test('replacements can be added to either pair', () {
    expect(
      Deck.initialSignatureCodes(requirements, replacementSignatures: true),
      {'01006', '01007', '98005', '98006'},
    );
    expect(
      Deck.initialSignatureCodes(
        requirements,
        standardSignatures: false,
        advancedSignatures: true,
        replacementSignatures: true,
      ),
      {'90030', '90031', '98005', '98006'},
    );
  });

  test('both standard and replacement sets satisfy required cards', () {
    final deck = testDeck(seekerOptions, deckRequirements: requirements);
    addCards(deck, [
      testCard(code: '01006', deckLimit: 1),
      testCard(code: '01007', subtype: 'weakness', deckLimit: 1),
      testCard(code: '98005', deckLimit: 1),
      testCard(code: '98006', subtype: 'weakness', deckLimit: 1),
      testCard(code: '01000', subtype: 'basicweakness', deckLimit: 1),
    ]);

    expect(deck.validate(), isNot(DeckError.missingRequired));
  });
}
