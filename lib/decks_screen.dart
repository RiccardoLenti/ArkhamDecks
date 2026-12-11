import 'dart:convert';
import 'dart:io';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/deck.dart';
import 'package:arkham_decks/deck_screen.dart';
import 'package:arkham_decks/card_view.dart';
import 'package:arkham_decks/factions.dart';
import 'package:arkham_decks/icon_manager.dart';
import 'package:arkham_decks/new_deck_screen.dart';
import 'package:arkham_decks/settings.dart';
import 'package:arkham_decks/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class DeckSummary {
  final Deck deck;
  final int cardsCount;
  final int nonExtraCardsCount;
  final int xpCount;
  final int xpAvailable;

  const DeckSummary({
    required this.deck,
    required this.cardsCount,
    required this.nonExtraCardsCount,
    required this.xpCount,
    required this.xpAvailable,
  });

  factory DeckSummary.fromMap(Map<String, dynamic> map) => DeckSummary(
    deck: Deck.fromMap(map),
    cardsCount: map['cards_count'],
    nonExtraCardsCount: map['non_extra_count'],
    xpCount: map['xp_count'],
    xpAvailable: map['xp_available'],
  );
}

class DecksScreen extends StatefulWidget {
  const DecksScreen({super.key});

  @override
  State<DecksScreen> createState() => _DecksScreenState();
}

class _DecksScreenState extends State<DecksScreen> {
  late Future<List<DeckSummary>> _decksFuture;
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _decksFuture = fetchDecks();
    Settings.instance.addListener(_refresh);
  }

  @override
  void dispose() {
    Settings.instance.removeListener(_refresh);
    _searchController.dispose();
    super.dispose();
  }

  void _refresh() => setState(() => _decksFuture = fetchDecks());

  Future<void> _importDeck() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    try {
      final url = Deck.arkhamDbApiUrl(text);
      final json = url == null ? text : await _fetch(url);
      await Deck.importArkhamDb(jsonDecode(json) as Map<String, dynamic>);
      _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Clipboard holds no ArkhamDB deck: $error')),
      );
    }
  }

  static Future<String> _fetch(Uri url) async {
    final client = HttpClient();
    try {
      final response = await (await client.getUrl(url)).close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('ArkhamDB answered ${response.statusCode}');
      }
      return await response.transform(utf8.decoder).join();
    } finally {
      client.close();
    }
  }

  List<DeckSummary> _filter(List<DeckSummary> decks) {
    if (_query.isEmpty) {
      return decks;
    }

    final query = _query.toLowerCase();

    return decks
        .where(
          (summary) =>
              summary.deck.name.toLowerCase().contains(query) ||
              summary.deck.investigatorName.toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Decks'),
        actions: [
          IconButton(
            tooltip: 'Import an ArkhamDB deck link or JSON from the clipboard',
            icon: const Icon(Icons.content_paste),
            onPressed: _importDeck,
          ),
        ],
      ),
      body: Column(
        children: [
          // TODO: maybe implement faction filtering
          Container(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: CustomSearchBar(
                controller: _searchController,
                onChanged: (searchText) => setState(() => _query = searchText),
                clear: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
              ),
            ),
          ),

          Expanded(
            child: FutureBuilder(
              future: _decksFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                final decks = _filter(snapshot.data!);

                return ListView.builder(
                  itemCount: decks.length,
                  itemBuilder: (context, index) {
                    return _DeckTile(
                      summary: decks[index],
                      onReturn:
                          () => setState(() {
                            _decksFuture = fetchDecks();
                          }),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),

      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => NewDeckScreen()),
          );

          if (!mounted) {
            return;
          }

          setState(() {
            _decksFuture = fetchDecks();
          }); //rebuilds
        },
        child: const Icon(Icons.add),
      ),
    );
  }

  // instr on deck_requirements instead of parsing requiredCodes
  Future<List<DeckSummary>> fetchDecks() async {
    final db = await DatabaseHelper.instance.db;

    final taboo = TabooClause.active();
    final requirements = taboo.value(
      'deck_requirements',
      'investigator_resolved',
      as: 'investigator_taboo',
    );
    final exceptional = taboo.value('exceptional', 'cards', as: 'card_taboo');

    final rows = await db.rawQuery(
      '''SELECT decks.id, decks.name AS deck_name,
      decks.selections AS selections, decks.previous_deck, decks.xp AS deck_xp,
      decks.xp_adjustment,
      decks.investigator_code, decks.alternate_front, decks.alternate_back,
      decks.card_pool,
      decks.physical_trauma,
      decks.mental_trauma,
      IFNULL(decks.xp, 0) + IFNULL(decks.xp_adjustment, 0)
        - IFNULL(decks.xp_spent, 0) AS xp_available,
      investigator.*,
      ${taboo.resolve('deck_options', 'investigator_resolved', as: 'investigator_taboo', name: 'investigator_deck_options')},
      $requirements AS investigator_deck_requirements,
      IFNULL(SUM(deck_cards.count), 0) AS cards_count,
      IFNULL(SUM(deck_cards.count *
        (IFNULL(cards.xp, 0) * (CASE WHEN $exceptional = 1 THEN 2 ELSE 1 END)
        + IFNULL(card_taboo.taboo_xp, 0))), 0) AS xp_count,
      IFNULL(SUM(CASE WHEN cards.subtype_code IS NULL
        AND instr($requirements, deck_cards.card_code) = 0
        THEN deck_cards.count END), 0) AS non_extra_count
      FROM decks
      JOIN cards AS investigator
        ON investigator.code = IFNULL(decks.alternate_front, decks.investigator_code)
      JOIN card_simplified AS investigator_resolved
        ON investigator_resolved.code = IFNULL(decks.alternate_back, decks.investigator_code)
      ${taboo.join('investigator_resolved', as: 'investigator_taboo')}
      LEFT JOIN deck_cards ON deck_cards.deck_id = decks.id AND deck_cards.side_deck = 0
      LEFT JOIN card_simplified AS cards ON cards.code = deck_cards.card_code
      ${taboo.join('cards', as: 'card_taboo')}
      WHERE decks.next_deck IS NULL
      GROUP BY decks.id
      ORDER BY decks.id DESC''',
      [...taboo.args, ...taboo.args],
    );

    return rows.map((map) => DeckSummary.fromMap(map)).toList();
  }
}

class _DeckTile extends StatelessWidget {
  final DeckSummary summary;
  final VoidCallback onReturn;

  const _DeckTile({required this.summary, required this.onReturn});

  @override
  Widget build(BuildContext context) {
    final deck = summary.deck;
    final faction = deck.investigator.faction;
    final colorScheme = Theme.of(context).colorScheme;
    final listTileTheme = Theme.of(context).listTileTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      child: Material(
        color: colorScheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.0),
          side: BorderSide(color: colorScheme.outline),
        ),
        child: InkWell(
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder:
                    (_) => ChangeNotifierProvider.value(
                      value: deck,
                      child: DeckScreen(deck: deck),
                    ),
              ),
            );

            await deck.pendingWrite;
            onReturn();
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10.0, 8.0, 10.0, 4.0),
                child: Row(
                  spacing: 10.0,
                  children: [
                    InvestigatorThumb(
                      code: deck.alternateFront ?? deck.investigator.code,
                      faction: faction,
                    ),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            deck.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: listTileTheme.titleTextStyle!.copyWith(
                              fontSize: 24.0,
                              height: 1.0,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),

                          Row(
                            spacing: 8.0,
                            children: [
                              Expanded(
                                child: Text(
                                  deck.investigatorName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: listTileTheme.subtitleTextStyle!
                                      .copyWith(height: 1.0),
                                ),
                              ),

                              _buildStats(context),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // TODO: ArkhamDB and deck tags go here once syncing exists
              Ink(
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  border: Border(top: BorderSide(color: colorScheme.outline)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8.0, 3.0, 8.0, 4.0),
                  child: Row(children: [_FactionChip(faction: faction)]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStats(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final style = Theme.of(context).textTheme.bodyMedium!.copyWith(
      fontSize: 14.0,
      fontVariations: const [FontVariation('wght', 700)],
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2.0,
      children: [
        IconManager().getIcon('xp-bold', color: color, size: 18),
        Text('${summary.xpCount} XP', style: style),
        const SizedBox(width: 7.0),
        IconManager().getIcon('upgrade', color: color, size: 18),
        Text('${summary.xpAvailable} XP', style: style),
        const SizedBox(width: 7.0),
        IconManager().getIcon('card-outline-bold', color: color, size: 18),
        Text(
          '\u00d7 ${summary.nonExtraCardsCount} (${summary.cardsCount})',
          style: style,
        ),
      ],
    );
  }
}

class _FactionChip extends StatelessWidget {
  final Faction faction;

  const _FactionChip({required this.faction});

  @override
  Widget build(BuildContext context) {
    final name = faction.name;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4.0),
        color: Theme.of(context).colorScheme.surfaceDim,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2.0,
        children: [
          Transform.translate(
            offset: const Offset(0, -0.5),
            child: IconManager().getIcon(
              name,
              color: AppColors.factions[faction]!.light,
              size: 18,
            ),
          ),
          Text(
            '${name[0].toUpperCase()}${name.substring(1)}',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium!.copyWith(fontSize: 15.0),
          ),
        ],
      ),
    );
  }
}
