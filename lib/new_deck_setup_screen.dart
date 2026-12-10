import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/card_list_widget.dart';
import 'package:arkham_decks/card_pool_setup_screen.dart';
import 'package:arkham_decks/card_view.dart';
import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/deck.dart';
import 'package:arkham_decks/deck_choices.dart';
import 'package:arkham_decks/factions.dart';
import 'package:arkham_decks/icon_manager.dart';
import 'package:arkham_decks/theme.dart';
import 'package:flutter/material.dart';

const _tabooLists = <({String code, String version, String date})>[
  (code: '010', version: '2.5', date: '21 feb 2026'),
  (code: '009', version: '2.4', date: '11 jul 2025'),
  (code: '008', version: '2.3', date: '23 oct 2024'),
  (code: '007', version: '2.2', date: '20 feb 2024'),
  (code: '006', version: '2.1', date: '30 aug 2023'),
  (code: '005', version: '2.0', date: '26 aug 2022'),
  (code: '004', version: '1.9', date: '28 jun 2021'),
  (code: '003', version: '1.8', date: '15 oct 2020'),
  (code: '002', version: '1.6', date: '27 sep 2019'),
  (code: '001', version: '1.5', date: '20 apr 2019'),
];

class NewDeckSetupScreen extends StatefulWidget {
  final SimplifiedCard investigator;

  const NewDeckSetupScreen({super.key, required this.investigator});

  @override
  State<NewDeckSetupScreen> createState() => _NewDeckSetupScreenState();
}

class _SetupCards {
  final ArkhamCard investigator;
  final SimplifiedCard? parallel;
  final List<SimplifiedCard> basicWeakness;
  final List<SimplifiedCard> signatures;
  final List<SimplifiedCard> advanced;
  final List<SimplifiedCard> replacements;

  const _SetupCards({
    required this.investigator,
    required this.parallel,
    required this.basicWeakness,
    required this.signatures,
    required this.advanced,
    required this.replacements,
  });
}

class _NewDeckSetupScreenState extends State<NewDeckSetupScreen> {
  late final TextEditingController _nameController;
  late List<DeckChoice> _choices;
  late Map<String, String> _selections;
  late Future<_SetupCards> _cards;
  late final Future<SimplifiedCard?> _parallel = _loadParallel();
  String _cardPool = 'Legacy';
  String _taboo = 'latest';
  String? _openChoice;
  String? _nameError;
  String _front = 'Standard';
  String _back = 'Standard';
  bool _tabooOpen = false;
  bool _saveOnArkhamDb = false;
  bool _creating = false;
  bool _signatures = true;
  bool _advanced = false;
  bool _replacements = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: '${widget.investigator.name} deck',
    );
    _choices = DeckChoice.parse(widget.investigator.deckOptions);
    _selections = DeckChoice.defaults(_choices);
    _cards = _loadCards();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String get _tabooLabel {
    if (_taboo == 'none') return 'None';
    final list =
        _taboo == 'latest'
            ? _tabooLists.first
            : _tabooLists.firstWhere((list) => list.code == _taboo);
    return '${list.version} (${list.date})';
  }

  Future<SimplifiedCard?> _loadParallel() async {
    final db = await DatabaseHelper.instance.db;
    final taboo = TabooClause.active();
    final rows = await db.rawQuery(
      'SELECT card_simplified.*, ${taboo.columns('card_simplified')} '
      'FROM card_simplified ${taboo.join('card_simplified')} '
      'WHERE card_simplified.alternate_of = ?',
      [...taboo.args, widget.investigator.code],
    );

    return rows.map(SimplifiedCard.fromMap).firstOrNull;
  }

  SimplifiedCard _side(String side, SimplifiedCard? parallel) =>
      side == 'Parallel' && parallel != null ? parallel : widget.investigator;

  void _setBack(String value, SimplifiedCard? parallel) => setState(() {
    _back = value;
    _choices = DeckChoice.parse(_side(value, parallel).deckOptions);
    _selections = DeckChoice.defaults(_choices);
    _cards = _loadCards();
  });

  Future<_SetupCards> _loadCards() async {
    final parallel = await _parallel;
    final investigator = await ArkhamCard.fromDb(_side(_front, parallel).code);
    final groups =
        Deck.requiredCards(
          _side(_back, parallel).deckRequirements ?? '',
        ).toList();
    final signatureCodes = groups.map((codes) => codes.first).toList();
    final advancedCodes =
        groups
            .expand((codes) => codes.skip(1))
            .where((code) => code.startsWith('90'))
            .toSet()
            .toList();
    final replacementCodes =
        groups
            .expand((codes) => codes.skip(1))
            .where((code) => code.startsWith('98'))
            .toSet()
            .toList();
    final codes = {
      '01000',
      ...signatureCodes,
      ...advancedCodes,
      ...replacementCodes,
    };
    final db = await DatabaseHelper.instance.db;
    final taboo = TabooClause.active();
    final rows = await db.rawQuery(
      'SELECT card_details.*, ${taboo.columns('card_details')} '
      'FROM card_details ${taboo.join('card_details')} '
      'WHERE card_details.code IN (${List.filled(codes.length, '?').join(', ')}) '
      'GROUP BY card_details.code',
      [...taboo.args, ...codes],
    );
    final cards = {
      for (final row in rows)
        row['code'] as String: SimplifiedCard.fromMap(row),
    };

    return _SetupCards(
      investigator: investigator,
      parallel: parallel,
      basicWeakness: [if (cards['01000'] != null) cards['01000']!],
      signatures:
          signatureCodes
              .map((code) => cards[code])
              .whereType<SimplifiedCard>()
              .toList(),
      advanced:
          advancedCodes
              .map((code) => cards[code])
              .whereType<SimplifiedCard>()
              .toList(),
      replacements:
          replacementCodes
              .map((code) => cards[code])
              .whereType<SimplifiedCard>()
              .toList(),
    );
  }

  void _openCardPool() {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const CardPoolSetupScreen()),
    );
  }

  Future<void> _createDeck() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Name cannot be empty');
      return;
    }
    if (_creating) return;

    setState(() {
      _creating = true;
      _nameError = null;
    });
    try {
      final parallel = await _parallel;
      await Deck.initInDb(
        name,
        widget.investigator,
        _selections,
        standardSignatures: _signatures,
        advancedSignatures: _advanced,
        replacementSignatures: _replacements,
        alternateFront: _front == 'Parallel' ? parallel?.code : null,
        alternateBack: _back == 'Parallel' ? parallel?.code : null,
        cardPool: _cardPool == 'Current' ? Deck.currentPool : null,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not create deck: $error')));
      setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'New ${widget.investigator.name} deck',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: FutureBuilder<_SetupCards>(
        future: _cards,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Could not load investigator: ${snapshot.error}'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _content(snapshot.data!);
        },
      ),
    );
  }

  Widget _content(_SetupCards cards) {
    return ListView(
      children: [
        _investigatorPreview(cards.investigator),
        _inputPanel(cards.parallel),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.trailing,
            title: Row(
              spacing: 8.0,
              children: [
                IconManager().getIcon(
                  "world",
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                Text('Save on ArkhamDB'),
              ],
            ),
            value: _saveOnArkhamDb,
            onChanged:
                (value) => setState(() => _saveOnArkhamDb = value ?? false),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _signatureBox(
            'Random basic weakness',
            true,
            null,
            cards.basicWeakness,
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _signatureBox(
            'Signatures',
            _signatures,
            (value) => setState(() {
              _signatures = value;
              if (value) _advanced = false;
            }),
            cards.signatures,
          ),
        ),
        if (cards.advanced.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _signatureBox(
              'Advanced signatures',
              _advanced,
              (value) => setState(() {
                _advanced = value;
                if (value) _signatures = false;
              }),
              cards.advanced,
            ),
          ),
        ],
        if (cards.replacements.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _signatureBox(
              'Replacements',
              _replacements,
              (value) => setState(() => _replacements = value),
              cards.replacements,
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 24, 12, 24),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _creating ? null : _createDeck,
              child: Text(_creating ? 'Creating...' : 'Create deck'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _investigatorPreview(ArkhamCard card) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final portraitSize = constraints.maxWidth * 0.21;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: InvestigatorStats(card: card),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (card.text != null)
                      CardText(card: card, buildBar: false),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: portraitSize,
                child: Column(
                  children: [
                    InvestigatorThumb(
                      code: card.code,
                      faction: card.faction,
                      size: portraitSize,
                    ),
                    const SizedBox(height: 9),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: HealthSanityIcon(
                        valueHealth: card.health,
                        valueSanity: card.sanity,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _inputPanel(SimplifiedCard? parallel) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameController,
            style: Theme.of(context).textTheme.bodyMedium,
            decoration: InputDecoration(
              hintText: 'Deck name',
              border: const OutlineInputBorder(),
              errorText: _nameError,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: 10),
          _settingRow(
            icon: 'deck',
            title: 'Card pool',
            value: _cardPool,
            onTap: _openCardPool,
            controls: Row(
              children: [
                for (final option in ['Legacy', 'Current']) ...[
                  Expanded(
                    child: _selectionButton(
                      label: option,
                      selected: _cardPool == option,
                      onTap: () => setState(() => _cardPool = option),
                      expand: true,
                      compact: true,
                    ),
                  ),
                  if (option == 'Legacy') const SizedBox(width: 7),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          _settingRow(
            icon: 'taboo',
            title: 'Taboo list',
            value: _tabooLabel,
            trailing:
                _tabooOpen
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_down,
            onTap: () => setState(() => _tabooOpen = !_tabooOpen),
            controls: Row(
              children: [
                for (final option in ['None', 'Latest']) ...[
                  Expanded(
                    child: _selectionButton(
                      label: option,
                      selected: _taboo == option.toLowerCase(),
                      onTap:
                          () => setState(() {
                            _taboo = option.toLowerCase();
                            _tabooOpen = false;
                          }),
                      expand: true,
                      compact: true,
                    ),
                  ),
                  if (option == 'None') const SizedBox(width: 7),
                ],
              ],
            ),
          ),
          if (_tabooOpen) _tabooOptions(),
          if (parallel != null) ...[
            const SizedBox(height: 14),
            _parallelChoice(
              'Front',
              _front,
              (value) => setState(() {
                _front = value;
                _cards = _loadCards();
              }),
            ),
            const SizedBox(height: 12),
            _parallelChoice(
              'Back',
              _back,
              (value) => _setBack(value, parallel),
            ),
          ],
          if (_choices.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final choice in _choices) ...[
              _choiceRow(choice),
              if (choice != _choices.last) const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }

  Widget _settingRow({
    String? icon,
    required String title,
    required VoidCallback onTap,
    String? value,
    IconData trailing = Icons.chevron_right,
    Widget? controls,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  if (icon != null) ...[
                    IconManager().getIcon(
                      icon,
                      size: 24,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 11),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (value != null) ...[
                    Text(value, style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(width: 5),
                  ],
                  Icon(trailing, color: colors.onSurfaceVariant),
                ],
              ),
            ),
          ),
          if (controls != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: controls,
            ),
        ],
      ),
    );
  }

  Widget _tabooOptions() {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: colors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: colors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var index = 0; index < _tabooLists.length; index++) ...[
              InkWell(
                onTap:
                    () => setState(() {
                      _taboo = _tabooLists[index].code;
                      _tabooOpen = false;
                    }),
                child: Container(
                  color:
                      _taboo == _tabooLists[index].code
                          ? colors.primaryContainer
                          : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_tabooLists[index].version} (${_tabooLists[index].date})',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      if (_taboo == _tabooLists[index].code)
                        Icon(Icons.check, size: 18, color: colors.primary),
                    ],
                  ),
                ),
              ),
              if (index != _tabooLists.length - 1)
                Divider(height: 1, color: colors.outlineVariant),
            ],
          ],
        ),
      ),
    );
  }

  Widget _parallelChoice(
    String title,
    String value,
    ValueChanged<String> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 55,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(width: 8),
        for (final option in ['Standard', 'Parallel']) ...[
          Expanded(
            child: _selectionButton(
              label: option,
              selected: value == option,
              onTap: () => onChanged(option),
              expand: true,
            ),
          ),
          if (option == 'Standard') const SizedBox(width: 7),
        ],
      ],
    );
  }

  Widget _choiceRow(DeckChoice choice) {
    final selected = choice.values.firstWhere(
      (value) => value.id == _selections[choice.key],
      orElse: () => choice.values.first,
    );
    final sameLabel =
        _choices.where((other) => other.label == choice.label).toList();
    final title =
        sameLabel.length > 1
            ? '${choice.label} ${sameLabel.indexOf(choice) + 1}'
            : choice.label;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _settingRow(
          title: title,
          value: selected.label,
          trailing:
              _openChoice == choice.key
                  ? Icons.keyboard_arrow_up
                  : Icons.keyboard_arrow_down,
          onTap:
              () => setState(() {
                _openChoice = _openChoice == choice.key ? null : choice.key;
              }),
        ),
        if (_openChoice == choice.key)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child:
                choice.kind == ChoiceKind.faction
                    ? _factionChoices(choice)
                    : LayoutBuilder(
                      builder: (context, constraints) {
                        final fillRow = choice.values.length <= 3;
                        final width =
                            fillRow
                                ? (constraints.maxWidth -
                                        7 * (choice.values.length - 1)) /
                                    choice.values.length
                                : null;
                        return Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final value in choice.values)
                              SizedBox(
                                width: width,
                                child: _selectionButton(
                                  label: value.label,
                                  selected: selected.id == value.id,
                                  enabled: !_takenByOther(choice, value),
                                  onTap: () => _selectChoice(choice, value),
                                  expand: fillRow,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
          ),
      ],
    );
  }

  bool _takenByOther(DeckChoice choice, DeckChoiceValue value) => _choices.any(
    (other) =>
        other.key != choice.key &&
        other.kind == choice.kind &&
        _selections[other.key] == value.id,
  );

  void _selectChoice(DeckChoice choice, DeckChoiceValue value) {
    setState(() {
      _selections[choice.key] = value.id;
      _openChoice = null;
    });
  }

  Widget _factionChoices(DeckChoice choice) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      children: [
        for (final value in choice.values) ...[
          Expanded(
            child: Material(
              color:
                  _selections[choice.key] == value.id
                      ? colors.primaryContainer
                      : colors.surfaceContainer,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: colors.outline),
              ),
              child: InkWell(
                onTap:
                    _takenByOther(choice, value)
                        ? null
                        : () => _selectChoice(choice, value),
                child: Opacity(
                  opacity: _takenByOther(choice, value) ? 0.4 : 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      children: [
                        IconManager().getIcon(
                          value.id,
                          size: 22,
                          color:
                              AppColors
                                  .factions[Faction.fromString(value.id)]!
                                  .light,
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          child: Text(
                            value.label,
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (value != choice.values.last) const SizedBox(width: 4),
        ],
      ],
    );
  }

  Widget _selectionButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool enabled = true,
    bool expand = false,
    bool compact = false,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: selected ? colors.primaryContainer : colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: selected ? colors.primary : colors.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 10,
              vertical: compact ? 5 : 9,
            ),
            child: Text(
              label,
              textAlign: expand ? TextAlign.center : TextAlign.start,
            ),
          ),
        ),
      ),
    );
  }

  Widget _signatureBox(
    String title,
    bool selected,
    ValueChanged<bool>? onChanged,
    List<SimplifiedCard> cards,
  ) {
    final color = AppColors.factions[widget.investigator.faction]!.dark;

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onChanged == null ? null : () => onChanged(!selected),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 5, 8, 3),
              child: Row(
                children: [
                  Checkbox(
                    value: selected,
                    onChanged:
                        onChanged == null
                            ? null
                            : (value) => onChanged(value ?? false),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.labelLarge!.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (var index = 0; index < cards.length; index++)
            CardListTile(
              card: cards[index],
              cards: cards,
              index: index,
              trailing:
                  cards[index].code != '01000' && cards[index].deckLimit > 1
                      ? Text(
                        '${cards[index].deckLimit}x',
                        style: Theme.of(context).textTheme.bodyMedium,
                      )
                      : null,
            ),
        ],
      ),
    );
  }
}
