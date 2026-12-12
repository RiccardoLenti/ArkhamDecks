import 'dart:async';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/card_list.dart';
import 'package:arkham_decks/card_list_widget.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/deck.dart';
import 'package:arkham_decks/filter_screen.dart';
import 'package:arkham_decks/search_filters.dart';
import 'package:arkham_decks/theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class CardsScreen extends StatefulWidget {
  final SearchFilters searchFilters;
  final bool sideDeck;
  final String title;

  const CardsScreen({
    super.key,
    required this.searchFilters,
    bool? sideDeck,
    this.title = 'Investigator Cards',
  }) : sideDeck = sideDeck ?? false;

  @override
  State<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen> {
  bool _isLoading = true;
  CardList _cardList = CardList();
  late final TextEditingController _searchController;
  late final SearchFilters _searchFilters;
  Deck? _deck;

  @override
  void initState() {
    super.initState();
    _searchFilters = widget.searchFilters;
    _searchFilters.addListener(_updateCards);
    _searchController = TextEditingController(text: _searchFilters.searchText);
    _updateCards();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFilters.removeListener(_updateCards);
    super.dispose();
  }

  Future<void> _updateCards() async {
    final spinner = Timer(
      const Duration(milliseconds: 300),
      () => mounted ? setState(() => _isLoading = true) : null,
    );

    final cards = await _searchFilters.queryDb();
    spinner.cancel();
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _cardList = cards;
    });
  }

  @override
  Widget build(BuildContext context) {
    _deck = context.watch<Deck?>();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FilterScreen(filters: _searchFilters),
                ),
              );
            },
            icon: Icon(Icons.filter_alt),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(
                children: [
                  Expanded(
                    child: CustomSearchBar(
                      controller: _searchController,
                      onChanged:
                          (searchText) =>
                              _searchFilters.updateSearchText(searchText),
                      clear: () {
                        _searchController.clear();
                        _searchFilters.updateSearchText('');
                      },
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _searchFilters.includeText,
                    builder:
                        (context, includeText, _) => IconButton(
                          tooltip: 'Search card text',
                          isSelected: includeText,
                          icon: const Icon(Icons.subject),
                          onPressed: _searchFilters.toggleIncludeText,
                        ),
                  ),
                ],
              ),
            ),
          ),

          Expanded(
            child: Stack(
              children: [
                CardListWidget(
                  cardList: _cardList,
                  deck: _deck,
                  side: widget.sideDeck,
                ),
                if (_isLoading)
                  const Center(child: CircularProgressIndicator()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InvestigatorCardsScreen extends StatefulWidget {
  final SimplifiedCard investigator;

  const InvestigatorCardsScreen({super.key, required this.investigator});

  @override
  State<InvestigatorCardsScreen> createState() =>
      _InvestigatorCardsScreenState();
}

class _InvestigatorCardsScreenState extends State<InvestigatorCardsScreen> {
  late final SearchFilters _searchFilters = SearchFilters(
    deckOptions: widget.investigator.deckOptions,
    investigator: widget.investigator,
    requiredCodes:
        Deck.requiredCards(
          widget.investigator.deckRequirements ?? '',
        ).expand((codes) => codes).toList(),
  );

  @override
  void dispose() {
    _searchFilters.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CardsScreen(searchFilters: _searchFilters);
}

class PackCardsScreen extends StatefulWidget {
  final String title;
  final List<Pack> packs;

  const PackCardsScreen({super.key, required this.title, required this.packs});

  @override
  State<PackCardsScreen> createState() => _PackCardsScreenState();
}

class _PackCardsScreenState extends State<PackCardsScreen> {
  late final SearchFilters _searchFilters = SearchFilters(collection: false)
    ..packFilter.setPacks(widget.packs);

  @override
  void dispose() {
    _searchFilters.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CardsScreen(searchFilters: _searchFilters, title: widget.title);
}
