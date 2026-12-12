import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/card_list_widget.dart';
import 'package:arkham_decks/card_view.dart';
import 'package:arkham_decks/deck.dart';
import 'package:arkham_decks/icon_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'fixtures.dart';

void main() {
  testWidgets('a wrapped bullet lines up under its text', (tester) async {
    await tester.runAsync(
      () => IconManager().loadIcons('assets/icons/investigator_cards.json'),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: TextWithIcons(
                      text:
                          'Choose one -\n'
                          '- The next time that card would be healed this round, heal +1 damage/horror.\n'
                          '- The next time that card would be dealt damage this round, deal +1 damage.\n'
                          'Then exhaust it.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final lefts =
        find
            .byType(Html)
            .evaluate()
            .map(
              (element) => tester.getTopLeft(find.byWidget(element.widget)).dx,
            )
            .toList();

    expect(lefts, hasLength(4));
    expect(lefts[1], greaterThan(lefts[0]));
    expect(lefts[2], lefts[1]);
    expect(lefts[3], lefts[0]);
  });

  testWidgets('victory points close the card text', (tester) async {
    final card = ArkhamCard.fromMap({
      'code': '03016',
      'name': 'Bury Them Deep',
      'faction_code': 'guardian',
      'type_code': 'event',
      'deck_limit': 2,
      'is_unique': 0,
      'text': 'Add this card to the victory display.',
      'victory': 1,
    });
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: CardText(card: card))),
    );

    expect(
      find.textContaining('Victory 1.', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('the customization table ticks boxes only inside a deck', (
    tester,
  ) async {
    final card = ArkhamCard.fromMap({
      'code': '09079',
      'name': 'Living Ink',
      'faction_code': 'mystic',
      'type_code': 'asset',
      'is_unique': 0,
      'customization_text':
          '□ <b>Eldritch Ink.</b> Choose a skill.\n□□ <b>Vibrant.</b> Gain 1 resource.',
    });
    final deck = testDeck('[]', selections: {'cus_09079': '0|0|intellect,1|1'});
    addCards(deck, [card]);

    Widget table(Deck? deck) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child:
              deck == null
                  ? CustomizationTable(card: card, text: card.customizationText)
                  : ChangeNotifierProvider.value(
                    value: deck,
                    child: CustomizationTable(
                      card: card,
                      text: card.customizationText,
                    ),
                  ),
        ),
      ),
    );

    await tester.pumpWidget(table(null));
    expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);

    await tester.pumpWidget(table(deck));
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    expect(find.byIcon(Icons.check_box_outline_blank), findsNWidgets(2));
  });

  testWidgets('a list tile shows the card commit icons', (tester) async {
    await tester.runAsync(
      () => IconManager().loadIcons('assets/icons/investigator_cards.json'),
    );
    final card = SimplifiedCard.fromMap({
      'code': '01025',
      'name': 'Vicious Blow',
      'faction_code': 'guardian',
      'type_code': 'skill',
      'skill_combat': 1,
      'skill_wild': 2,
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CardListTile(card: card, cards: [card], index: 0)),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is SvgPicture && widget.width == 15.0,
      ),
      findsNWidgets(6),
    );
  });

  testWidgets('the Chapter 2 Head slot has an icon', (tester) async {
    await tester.runAsync(
      () => IconManager().loadIcons('assets/icons/investigator_cards.json'),
    );

    expect(IconManager().getIcon('head'), isA<SvgPicture>());
    expect(IconManager().getIcon('head_inverted'), isA<SvgPicture>());
  });

  ArkhamCard customizable(String text, String change, String options) =>
      ArkhamCard.fromMap({
        'code': '09022',
        'name': 'Runic Axe',
        'faction_code': 'guardian',
        'type_code': 'asset',
        'is_unique': 0,
        'text': text,
        'customization_change': change,
        'customization_options': options,
      });

  test('fully ticked customizations edit the card text in place', () {
    final axe = customizable(
      'Customizable. Replenish 1.\n[action]: Fight.\n- Accuracy\n- Power',
      'Relic.\n- Glory\n\nYou may imbue twice.\nCustomizable. Replenish 2.',
      '[{"xp": 1, "text_change": "trait"}, {"xp": 1, "text_change": "append"},'
          ' {"xp": 1, "text_change": "append"},'
          ' {"xp": 3, "text_change": "insert", "position": 1},'
          ' {"xp": 3, "text_change": "replace", "position": 0}]',
    );

    final text = axe.customizedText(axe.text!, {
      0: (xp: 1, choice: null),
      1: (xp: 1, choice: null),
      3: (xp: 3, choice: null),
      4: (xp: 2, choice: null),
    });

    expect(text.split('\n'), [
      'Customizable. Replenish 1.',
      '[action]: Fight.',
      'You may imbue twice.',
      '- Accuracy',
      '- Power',
      '- Glory',
    ]);
  });

  test('a chosen skill fills the customization blank', () {
    final ink = customizable(
      'Living Ink.',
      'Choose a skill: _____.',
      '[{"xp": 0, "choice": "choose_skill", "text_change": "replace", "position": 0}]',
    );

    expect(
      ink.customizedText(ink.text!, {0: (xp: 0, choice: 'combat')}),
      'Choose a skill: [combat].',
    );
    expect(ink.customizedText(ink.text!, const {}), 'Living Ink.');
  });

  test('a deck reads every customization of a card with its choice', () {
    final deck = testDeck(
      '[]',
      selections: {'cus_09079': '0|0|combat,4|2|agility,1|1'},
    );

    expect(deck.customizations('09079'), {
      0: (xp: 0, choice: 'combat'),
      4: (xp: 2, choice: 'agility'),
      1: (xp: 1, choice: null),
    });
  });
}
