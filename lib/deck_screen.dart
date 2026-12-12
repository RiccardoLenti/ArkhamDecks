import 'dart:convert';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/card_list.dart';
import 'package:arkham_decks/card_view.dart';
import 'package:arkham_decks/card_list_widget.dart';
import 'package:arkham_decks/cards_screen.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/deck.dart';
import 'package:arkham_decks/deck_history_screen.dart';
import 'package:arkham_decks/deck_choices.dart';
import 'package:arkham_decks/decks_screen.dart';
import 'package:arkham_decks/factions.dart';
import 'package:arkham_decks/icon_manager.dart';
import 'package:arkham_decks/search_filters.dart';
import 'package:arkham_decks/search_filters_widgets.dart';
import 'package:arkham_decks/settings.dart';
import 'package:arkham_decks/theme.dart';
import 'package:flutter/material.dart' hide BoxBorder;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

const _customPool = 'custom';

class DeckScreen extends StatefulWidget {
  final Deck deck;

  const DeckScreen({super.key, required this.deck});

  static MaterialPageRoute<Future<void>> route(Deck deck) => MaterialPageRoute(
    builder:
        (_) => ChangeNotifierProvider.value(
          value: deck,
          child: DeckScreen(deck: deck),
        ),
  );

  @override
  State<StatefulWidget> createState() => _DeckScreenState();
}

class _DeckScreenState extends State<DeckScreen> {
  late final SearchFilters _searchFilters;
  late final Future<void> _deckFuture;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _sideDeckKey = GlobalKey();
  bool _isDeckDeleted = false;

  @override
  void initState() {
    super.initState();
    _searchFilters = SearchFilters(
      deckOptions: widget.deck.deckOptions,
      investigator: widget.deck.investigator,
      requiredCodes: widget.deck.requiredCodes,
      selections: widget.deck.selections,
      taboo: widget.deck.taboo,
    );
    _deckFuture = widget.deck.fetchCards().then(_syncFilters);
    widget.deck.addListener(_syncFilters);
    Settings.instance.addListener(_syncFilters);
  }

  // TODO: re-queries the whole card list whenever a card with deck options is
  // added or removed, might get too slow
  void _syncFilters([_]) {
    _searchFilters.investigatorFilter
      ..setSelections(widget.deck.selections)
      ..setExtraOptions(widget.deck.extraDeckOptions)
      ..setRelaxed(Settings.instance.relaxedPool);
    _searchFilters.cardPoolFilter.setPacks(widget.deck.poolPacks);
  }

  @override
  void dispose() {
    widget.deck.removeListener(_syncFilters);
    Settings.instance.removeListener(_syncFilters);
    _searchFilters.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  double? get _sideDeckY {
    final box = _sideDeckKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.localToGlobal(Offset.zero).dy;
  }

  void keepSideDeckStill(VoidCallback action) {
    final before = _sideDeckY;
    action();
    if (before == null || !_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final after = _sideDeckY;
      if (after == null || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      final target = (position.pixels + after - before).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (target != position.pixels) _scrollController.jumpTo(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<Deck>(
      builder:
          (consumer, deck, _) => PopScope(
            onPopInvokedWithResult: (didPop, res) async {
              if (!_isDeckDeleted) {
                await deck.storeCardsToDb();
              }
            },

            child: FutureBuilder(
              future: _deckFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }

                if (snapshot.hasError) {
                  return Scaffold(
                    body: Center(
                      child: Text('Error loading deck: ${snapshot.error}'),
                    ),
                  );
                }

                final error = deck.validate();

                return Scaffold(
                  appBar: AppBar(
                    title: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(deck.name),
                        Text(
                          deck.investigatorName,
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium!.copyWith(fontSize: 12.0),
                        ),
                      ],
                    ),

                    actions: [
                      PopupMenuButton<String>(
                        tooltip: 'Card pool',
                        icon: IconManager().getIcon(
                          'deck',
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        initialValue: switch (deck.cardPool) {
                          null => '',
                          Deck.currentPool => Deck.currentPool,
                          _ => _customPool,
                        },
                        onSelected:
                            (pool) =>
                                pool == _customPool
                                    ? _editCustomPool(context, deck)
                                    : deck.updateCardPool(
                                      pool.isEmpty ? null : pool,
                                    ),
                        itemBuilder:
                            (_) => const [
                              PopupMenuItem(value: '', child: Text('Legacy')),
                              PopupMenuItem(
                                value: Deck.currentPool,
                                child: Text('Current'),
                              ),
                              PopupMenuItem(
                                value: _customPool,
                                child: Text('Custom…'),
                              ),
                            ],
                      ),
                      if (deck.previousDeck != null)
                        IconButton(
                          tooltip: 'History',
                          icon: const Icon(Icons.history),
                          onPressed: () => _showHistory(context, deck),
                        ),
                      IconButton(
                        icon: const Icon(Icons.share),
                        onPressed: () => _copyDeck(context, deck),
                      ),
                      IconButton(
                        icon: Icon(Icons.edit),
                        onPressed: () => _showRenameDeckDialog(context, deck),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete),
                        onPressed: () => _showDeleteDeckDialog(context, deck),
                      ),
                    ],
                  ),

                  body: Column(
                    children: [
                      Container(
                        height: 40.0,
                        color:
                            AppColors.factions[deck.investigator.faction]!.dark,
                        child: Row(
                          children: [
                            const SizedBox(width: 12.0),
                            IconManager().getIcon(
                              'xp-bold',
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            Text('${deck.xpCount} XP'),
                            const SizedBox(width: 16.0),
                            IconManager().getIcon(
                              'upgrade',
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            GestureDetector(
                              onTap: () => _showXpDialog(context, deck),
                              child: Text('${deck.xpAvailable} XP'),
                            ),
                            SizedBox(width: 16.0),
                            IconManager().getIcon(
                              'card-outline-bold',
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            Text(
                              'x ${deck.nonExtraCardsCount} (${deck.cardsCount})',
                            ),

                            const Spacer(),

                            Padding(
                              padding: const EdgeInsets.all(2.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color:
                                      Theme.of(
                                        context,
                                      ).colorScheme.primaryContainer,
                                ),
                                child: IconButton(
                                  icon: IconManager().getIcon(
                                    'upgrade',
                                    color:
                                        Theme.of(
                                          context,
                                        ).colorScheme.onPrimaryContainer,
                                  ),
                                  onPressed:
                                      () => _showUpgradeDialog(context, deck),
                                ),
                              ),
                            ),
                            const SizedBox(width: 20.0),
                          ],
                        ),
                      ),

                      Expanded(
                        child: SingleChildScrollView(
                          controller: _scrollController,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8.0,
                            ),
                            child: Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 12.0),
                                  child: Row(
                                    spacing: 10.0,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: _InvestigatorDetail(
                                          investigator: deck.investigator,
                                        ),
                                      ),
                                      Column(
                                        spacing: 12.0,
                                        children: [
                                          CardArt(
                                            card: deck.investigator,
                                            code: deck.alternateFront,
                                          ),
                                          InkWell(
                                            onTap:
                                                () => _showTraumaDialog(
                                                  context,
                                                  deck,
                                                ),
                                            child: HealthSanityIcon(
                                              valueHealth:
                                                  deck.investigator.health,
                                              valueSanity:
                                                  deck.investigator.sanity,
                                            ),
                                          ),
                                          if (deck.physicalTrauma > 0 ||
                                              deck.mentalTrauma > 0)
                                            _buildTrauma(context, deck),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                const Padding(
                                  padding: EdgeInsetsGeometry.symmetric(
                                    vertical: 4.0,
                                  ),
                                  child: Divider(height: 12.0),
                                ),

                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 8.0,
                                  children: [
                                    if (deck.choices.isNotEmpty)
                                      _DeckChoices(deck: deck),
                                    for (final card in deck.thirdCopyCards)
                                      _buildThirdCopy(deck, card),
                                    if (deck.hasEldritchBrand)
                                      _buildBrandedSpell(context, deck),
                                    if (error != null)
                                      _DeckInvalidError(error: error),
                                  ],
                                ),

                                const SizedBox(height: 12.0),
                                BoxBorder(
                                  color:
                                      AppColors
                                          .factions[deck.investigator.faction]!
                                          .dark,
                                  thickTop: true,
                                  center: Text(
                                    "Deck",
                                    style:
                                        Theme.of(
                                          context,
                                        ).textTheme.headlineMedium,
                                  ),
                                  trailing: Padding(
                                    padding: const EdgeInsetsGeometry.only(
                                      right: 16.0,
                                    ),
                                    child: IconButton(
                                      icon: const Icon(Icons.edit),
                                      onPressed:
                                          () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder:
                                                  (_) =>
                                                      ChangeNotifierProvider.value(
                                                        value: deck,
                                                        child: CardsScreen(
                                                          searchFilters:
                                                              _searchFilters,
                                                        ),
                                                      ),
                                            ),
                                          ),
                                    ),
                                  ),
                                  child: CardListWidget(
                                    cardList: CardList.fromList(deck.deckCards),
                                    deck: deck,
                                    sticky: false,
                                    dimRemoved: true,
                                    showDrawWeakness: true,
                                  ),
                                ),
                                const Divider(height: 64.0),
                                BoxBorder(
                                  key: _sideDeckKey,
                                  color:
                                      AppColors
                                          .factions[deck.investigator.faction]!
                                          .dark,
                                  thickTop: true,
                                  center: Text(
                                    "Side Deck",
                                    style:
                                        Theme.of(
                                          context,
                                        ).textTheme.headlineMedium,
                                  ),
                                  trailing: Padding(
                                    padding: const EdgeInsetsGeometry.only(
                                      right: 16.0,
                                    ),
                                    child: IconButton(
                                      icon: const Icon(Icons.edit),
                                      onPressed:
                                          () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder:
                                                  (_) =>
                                                      ChangeNotifierProvider.value(
                                                        value: deck,
                                                        child: CardsScreen(
                                                          searchFilters:
                                                              _searchFilters,
                                                          sideDeck: true,
                                                        ),
                                                      ),
                                            ),
                                          ),
                                    ),
                                  ),
                                  child: CardListWidget(
                                    cardList: CardList.fromList(deck.sideCards),
                                    deck: deck,
                                    sticky: false,
                                    side: true,
                                  ),
                                ),
                                const SizedBox(height: 75.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  floatingActionButton: FloatingActionButton(
                    onPressed:
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder:
                                (_) => ChangeNotifierProvider.value(
                                  value: deck,
                                  child: CardsScreen(
                                    searchFilters: _searchFilters,
                                  ),
                                ),
                          ),
                        ),
                    child: const Icon(Icons.add),
                  ),
                );
              },
            ),
          ),
    );
  }

  Future<void> _editCustomPool(BuildContext context, Deck deck) async {
    final packs = PackFilter();
    for (final pack in deck.poolPacks.map(Pack.fromCode)) {
      packs.addPack(pack.cycle, pack);
    }

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CyclesSelectorScreen(filter: packs)),
    );
    final codes = packs.packCodes;
    packs.dispose();
    await deck.updateCardPool(codes.isEmpty ? null : codes.join(','));
  }

  Future<void> _copyDeck(BuildContext context, Deck deck) async {
    await Clipboard.setData(ClipboardData(text: jsonEncode(deck.toArkhamDb())));

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Deck copied as ArkhamDB JSON')),
    );
  }

  Future<void> _showHistory(BuildContext context, Deck deck) async {
    await deck.storeCardsToDb();
    if (!context.mounted) return;

    final undone = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => DeckHistoryScreen(deck: deck)),
    );
    if (undone != true) return;

    _isDeckDeleted = true;
    if (!context.mounted) return;
    Navigator.pop(context);
  }

  Future<void> _showUpgradeDialog(BuildContext context, Deck deck) async {
    final earned = await _askNumber(context, 'Upgrade Deck', 'XP earned');
    if (earned == null || !context.mounted) return;

    final exiled =
        deck.exileCards.isEmpty
            ? const <String, int>{}
            : await _askExiled(context, deck);
    if (exiled == null) return;

    final nextId = await deck.upgrade(earned, exiled: exiled);
    _isDeckDeleted = true;
    final next = (await fetchDecks(id: nextId)).first.deck;

    if (!context.mounted) return;
    final route = DeckScreen.route(next);
    Navigator.pushReplacement(
      context,
      route,
      result: route.popped.then((after) async {
        await next.pendingWrite;
        await after;
      }),
    );
  }

  Future<void> _showXpDialog(BuildContext context, Deck deck) async {
    final adjustment = await _askNumber(
      context,
      'Adjust XP',
      '${deck.xp} earned, ${deck.xpSpent} spent',
      initial: deck.xpAdjustment,
    );
    if (adjustment == null) return;

    await deck.updateXpAdjustment(adjustment);
  }

  Widget _buildThirdCopy(Deck deck, SimplifiedCard card) => FilterChip(
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    label: Text('${card.name}: 3 copies'),
    selected: deck.hasThirdCopy(card.code),
    onSelected: (bought) => deck.setThirdCopy(card.code, bought),
  );

  Widget _buildBrandedSpell(BuildContext context, Deck deck) {
    final spells = deck.brandableSpells;
    final branded = spells.where((card) => card.code == deck.brandedSpell);

    return ActionChip(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      avatar: const Icon(Icons.auto_fix_high, size: 16.0),
      label: Text(
        'Branded spell: ${branded.isEmpty ? '—' : branded.first.name}',
      ),
      onPressed:
          () => showDialog(
            context: context,
            useRootNavigator: false,
            builder:
                (context) => SimpleDialog(
                  title: Text(
                    'Branded spell',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  children:
                      spells
                          .map(
                            (card) => SimpleDialogOption(
                              onPressed: () {
                                deck.setBrandedSpell(card.code);
                                Navigator.pop(context);
                              },
                              child: Text(card.name),
                            ),
                          )
                          .toList(),
                ),
          ),
    );
  }

  Widget _buildTrauma(BuildContext context, Deck deck) => Row(
    spacing: 4.0,
    children: [
      Text('Trauma', style: Theme.of(context).textTheme.bodySmall),
      IconManager().getIcon('health', size: 16.0, color: AppColors.health),
      Text('${deck.physicalTrauma}'),
      IconManager().getIcon('sanity', size: 16.0, color: AppColors.sanity),
      Text('${deck.mentalTrauma}'),
    ],
  );

  Future<void> _showTraumaDialog(BuildContext context, Deck deck) async {
    var physical = deck.physicalTrauma;
    var mental = deck.mentalTrauma;

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setDialogState) => AlertDialog(
                  title: Text(
                    'Trauma',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildStepper(
                        'Physical',
                        physical,
                        (value) => setDialogState(() => physical = value),
                      ),
                      _buildStepper(
                        'Mental',
                        mental,
                        (value) => setDialogState(() => mental = value),
                      ),
                    ],
                  ),
                  actions: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () => Navigator.pop(context, false),
                          label: const Text('Cancel'),
                          icon: Icon(Icons.close),
                        ),
                        TextButton.icon(
                          onPressed: () => Navigator.pop(context, true),
                          label: const Text('Confirm'),
                          icon: Icon(Icons.check),
                        ),
                      ],
                    ),
                  ],
                ),
          ),
    );
    if (confirmed != true) return;

    await deck.updateTrauma(physical, mental);
  }

  Future<Map<String, int>?> _askExiled(BuildContext context, Deck deck) {
    final exiled = <String, int>{};

    return showDialog<Map<String, int>>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setDialogState) => AlertDialog(
                  title: Text(
                    'Exiled',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children:
                        deck.exileCards
                            .map(
                              (card) => _buildStepper(
                                card.name,
                                exiled[card.code] ?? 0,
                                (value) => setDialogState(
                                  () => exiled[card.code] = value,
                                ),
                                max: deck.lookup(card, side: false).count,
                              ),
                            )
                            .toList(),
                  ),
                  actions: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () => Navigator.pop(context),
                          label: const Text('Cancel'),
                          icon: Icon(Icons.close),
                        ),
                        TextButton.icon(
                          onPressed: () => Navigator.pop(context, exiled),
                          label: const Text('Confirm'),
                          icon: Icon(Icons.check),
                        ),
                      ],
                    ),
                  ],
                ),
          ),
    );
  }

  Widget _buildStepper(
    String label,
    int value,
    ValueChanged<int> onChanged, {
    int? max,
  }) => Row(
    children: [
      Expanded(child: Text(label)),
      IconButton(
        icon: const Icon(Icons.remove),
        onPressed: value > 0 ? () => onChanged(value - 1) : null,
      ),
      Text('$value'),
      IconButton(
        icon: const Icon(Icons.add),
        onPressed:
            max == null || value < max ? () => onChanged(value + 1) : null,
      ),
    ],
  );

  Future<int?> _askNumber(
    BuildContext context,
    String title,
    String label, {
    int initial = 0,
  }) {
    final controller = TextEditingController(text: '$initial')
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: '$initial'.length,
      );

    return showDialog<int>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: InputDecoration(
                labelText: label,
                border: const OutlineInputBorder(),
              ),
            ),
            actions: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context),
                    label: const Text('Cancel'),
                    icon: Icon(Icons.close),
                  ),
                  TextButton.icon(
                    onPressed:
                        () => Navigator.pop(
                          context,
                          int.tryParse(controller.text.trim()),
                        ),
                    label: const Text('Confirm'),
                    icon: Icon(Icons.check),
                  ),
                ],
              ),
            ],
          ),
    );
  }

  void _showDeleteDeckDialog(BuildContext context, Deck deck) {
    showDialog(
      context: context,
      useRootNavigator: false,
      builder:
          (context) => AlertDialog(
            title: Text(
              'Delete Deck?',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            actions: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context),
                    label: const Text('Cancel'),
                    icon: Icon(Icons.close),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await deck.delete();

                      setState(() => _isDeckDeleted = true);

                      if (!context.mounted) return;
                      Navigator.pop(context);
                      Navigator.pop(context);
                    },
                    label: const Text('Confirm'),
                    icon: Icon(Icons.check),
                  ),
                ],
              ),
            ],
          ),
    );
  }

  void _showRenameDeckDialog(BuildContext context, Deck deck) {
    final controller = TextEditingController(text: deck.name);

    showDialog(
      context: context,
      builder: (context) {
        String? errorText;

        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(
                "Rename Deck",
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              content: TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: "Deck Name",
                  border: const OutlineInputBorder(),
                  errorText: errorText,
                ),
              ),
              actions: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context),
                      label: const Text('Cancel'),
                      icon: Icon(Icons.close),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final newName = controller.text.trim();
                        if (newName.isEmpty) {
                          setState(() {
                            errorText = "Name cannot be empty";
                          });
                          return;
                        }

                        await deck.updateName(newName);

                        if (!context.mounted) return;
                        Navigator.pop(context);
                      },
                      label: const Text('Confirm'),
                      icon: Icon(Icons.check),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class AddCardButton extends StatelessWidget {
  final SimplifiedCard card;
  final bool side;
  final bool showDrawWeakness;
  const AddCardButton({
    super.key,
    required this.card,
    required this.side,
    this.showDrawWeakness = false,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<Deck>(
      builder: (context, deck, _) {
        final deckCard = deck.lookup(card, side: side);
        final canRemove = deckCard.count > 0;
        final canAdd = deck.canAdd(card, side: side);
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(
                width: 36.0,
                height: 36.0,
              ),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(Icons.remove),
              onPressed: () {
                if (!canRemove) return;
                deck.removeCard(deckCard);
              },
              color:
                  canRemove
                      ? Theme.of(context).colorScheme.onSurface
                      : Theme.of(context).disabledColor,
            ),
            Text(
              '${deckCard.count}x',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(
                width: 36.0,
                height: 36.0,
              ),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(Icons.add),
              onPressed: () {
                if (!canAdd) return;
                deck.addCard(deckCard);
              },
              color:
                  canAdd
                      ? Theme.of(context).colorScheme.onSurface
                      : Theme.of(context).disabledColor,
            ),
            SizedBox(
              width: 20.0,
              child:
                  // TODO: this ui sucks. The code is a mess.
                  (showDrawWeakness &&
                          !side &&
                          deckCard.card.code == "01000" &&
                          deckCard.count > 0)
                      ? IconButton(
                        padding: EdgeInsets.zero,
                        icon: OverflowBox(
                          maxWidth: 40.0,
                          maxHeight: 40.0,
                          child: Icon(Icons.shuffle, size: 22.0),
                        ),
                        onPressed: () async {
                          final name = await deck.drawRandomBasicWeakness();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                name == null
                                    ? 'No basic weaknesses available'
                                    : 'You drew $name',
                              ),
                            ),
                          );
                        },
                      )
                      : (side && deckCard.count > 0)
                      ? IconButton(
                        padding: EdgeInsets.zero,
                        icon: OverflowBox(
                          maxWidth: 40.0,
                          maxHeight: 40.0,
                          child: IconManager().getIcon(
                            'above_arrow',
                            size: 28.0,
                            color:
                                deck.canAdd(card, side: false)
                                    ? Theme.of(context).colorScheme.onSurface
                                    : Theme.of(context).disabledColor,
                          ),
                        ),
                        onPressed: () {
                          if (!deck.canAdd(card, side: false)) return;
                          final screen =
                              context
                                  .findAncestorStateOfType<_DeckScreenState>();
                          if (screen == null) {
                            deck.moveToMain(deckCard);
                          } else {
                            screen.keepSideDeckStill(
                              () => deck.moveToMain(deckCard),
                            );
                          }
                        },
                      )
                      : const SizedBox(width: 48.0),
            ),
          ],
        );
      },
    );
  }
}

class _InvestigatorDetail extends StatelessWidget {
  final ArkhamCard investigator;

  const _InvestigatorDetail({required this.investigator});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12.0,
      children: [
        InvestigatorStats(card: investigator),
        CardText(card: investigator, buildBar: false),
      ],
    );
  }
}

class _DeckChoices extends StatelessWidget {
  final Deck deck;

  const _DeckChoices({required this.deck});

  @override
  Widget build(BuildContext context) {
    if (deck.choices.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.start,
      spacing: 8.0,
      children:
          deck.choices.map((choice) => _buildChip(context, choice)).toList(),
    );
  }

  Widget _buildChip(BuildContext context, DeckChoice choice) {
    final selected = deck.selections[choice.key];
    final value = choice.values.where((value) => value.id == selected);
    final faction = Faction.fromString(selected);

    return ActionChip(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      avatar:
          faction == null
              ? const Icon(Icons.tune, size: 16.0)
              : IconManager().getIcon(
                faction.name,
                size: 16.0,
                color: AppColors.factions[faction]!.light,
              ),
      label: Text(
        '${choice.label}: ${value.isEmpty ? '—' : value.first.label}',
      ),
      onPressed: () => _showChoiceDialog(context, choice),
    );
  }

  void _showChoiceDialog(BuildContext context, DeckChoice choice) {
    showDialog(
      context: context,
      useRootNavigator: false,
      builder: (context) {
        final selections = {...deck.selections};

        return StatefulBuilder(
          builder:
              (context, setState) => AlertDialog(
                title: Text(
                  choice.label,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                content: DeckChoicePicker(
                  choices: deck.choices,
                  only: choice.key,
                  selections: selections,
                  onChanged: (key, id) => setState(() => selections[key] = id),
                ),
                actions: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        onPressed: () => Navigator.pop(context),
                        label: const Text('Cancel'),
                        icon: Icon(Icons.close),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await deck.updateSelections(selections);

                          if (context.mounted) Navigator.pop(context);
                        },
                        label: const Text('Confirm'),
                        icon: Icon(Icons.check),
                      ),
                    ],
                  ),
                ],
              ),
        );
      },
    );
  }
}

class _DeckInvalidError extends StatelessWidget {
  final DeckError? error;

  const _DeckInvalidError({required this.error});

  @override
  Widget build(BuildContext context) {
    if (error == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        border: Border.all(color: scheme.error, width: 1.0),
        borderRadius: BorderRadiusGeometry.circular(8.0),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, size: 18.0),
          const SizedBox(width: 10.0),
          Expanded(
            child: Text(
              error!.text,
              style: TextStyle(color: scheme.onErrorContainer, fontSize: 13.0),
            ),
          ),
        ],
      ),
    );
  }
}
