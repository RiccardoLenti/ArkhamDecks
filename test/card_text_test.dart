import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/card_list_widget.dart';
import 'package:arkham_decks/card_view.dart';
import 'package:arkham_decks/icon_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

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
      findsNWidgets(3),
    );
  });

  testWidgets('the Chapter 2 Head slot has an icon', (tester) async {
    await tester.runAsync(
      () => IconManager().loadIcons('assets/icons/investigator_cards.json'),
    );

    expect(IconManager().getIcon('head'), isA<SvgPicture>());
    expect(IconManager().getIcon('head_inverted'), isA<SvgPicture>());
  });
}
