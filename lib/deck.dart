import 'dart:convert';
import 'dart:math';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/deck_choices.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/investigator_filter.dart';
import 'package:arkham_decks/search_filters.dart';
import 'package:arkham_decks/settings.dart';
import 'package:flutter/material.dart';

// hardcoded
const _deckSizeModifiers = {
  '06167': 5,
  '07303': 5,
  '08031': 15,
  '09077': 10,
  '08046': -5,
};

// hardcoded
const _occultEvidence = '06008';

// hardcoded
const _randomBasicWeakness = '01000';

// hardcoded
const _ascetic = '11095';

// hardcoded
const _underworldSupport = '08046';

// hardcoded
const _preciousMementos = {'08114', '08115'};

// hardcoded
const _adaptable = '02110';
const _arcaneResearch = '04109';
const _downTheRabbitHole = '08059';
const _dejaVu = '60531';

// hardcoded
const _eldritchBrand = '11080';
const _brandedKey = 'attachments_$_eldritchBrand';

const _versions =
    'WITH RECURSIVE versions(id) AS (VALUES (?) UNION ALL '
    'SELECT previous_deck FROM decks JOIN versions USING (id) '
    'WHERE previous_deck IS NOT NULL) ';

// hardcoded, deck_requirements does not carry Lily Chen's Disciplines
const _startingCards = {
  '08010': ['08011a', '08012a', '08013a', '08014a'],
};

// hardcoded, customization_options are not in the db and only these boxes raise deck_limit
const _thirdCopyBoxes = {'09061': 6, '09081': 7};

class Deck extends ChangeNotifier {
  static const currentPool = 'current';

  final int id;
  String _name;
  final ArkhamCard investigator;
  final String deckOptions;
  final String deckRequirements;
  Map<String, String> _selections;
  final String? alternateFront;
  final String? alternateBack;
  String? _cardPool;
  final String? taboo;
  final int? previousDeck;
  final int _xp;
  int _xpAdjustment;
  int _physicalTrauma;
  int _mentalTrauma;
  final Map<String, DeckCard> _main = {};
  final Map<String, DeckCard> _side = {};
  final Map<String, DeckCard> _previous = {};
  Map<String, String> _previousSelections = const {};
  Map<String, int> _exiled = const {};
  Set<String> _outOfPool = const {};

  Deck({
    required this.id,
    required String name,
    required this.investigator,
    required this.deckOptions,
    required this.deckRequirements,
    Map<String, String> selections = const {},
    this.alternateFront,
    this.alternateBack,
    String? cardPool,
    this.taboo,
    this.previousDeck,
    int? xp,
    int? xpAdjustment,
    int? physicalTrauma,
    int? mentalTrauma,
  }) : _name = name,
       _cardPool = cardPool,
       _selections = selections,
       _xp = xp ?? 0,
       _xpAdjustment = xpAdjustment ?? 0,
       _physicalTrauma = physicalTrauma ?? 0,
       _mentalTrauma = mentalTrauma ?? 0;

  String get name => _name;
  Map<String, String> get selections => _selections;
  int get xpAdjustment => _xpAdjustment;
  int get physicalTrauma => _physicalTrauma;
  int get mentalTrauma => _mentalTrauma;
  String? get cardPool => _cardPool;
  TabooClause get tabooClause => TabooClause.of(taboo);

  List<String> get poolPacks => switch (_cardPool) {
    null => const [],
    currentPool =>
      Cycle.values
          .expand((cycle) => cycle.packs)
          .where((pack) => pack.chapter == 2)
          .map((pack) => pack.code)
          .toList(),
    final packs => packs.split(','),
  };

  Map<String, dynamic> toArkhamDb() => {
    'name': name,
    'investigator_code': investigator.code,
    'slots': _slots(_main),
    'sideSlots': _slots(_side),
    'meta': jsonEncode({
      ..._selections,
      if (alternateFront != null) 'alternate_front': alternateFront,
      if (alternateBack != null) 'alternate_back': alternateBack,
    }),
    'taboo_id': int.tryParse(tabooClause.list ?? ''),
    'xp': xp,
    'xp_adjustment': _xpAdjustment,
  };

  static Uri? arkhamDbApiUrl(String text) {
    final match = RegExp(
      r'arkhamdb\.com/(deck|decklist)/view/(\d+)',
    ).firstMatch(text);

    return match == null
        ? null
        : Uri.https('arkhamdb.com', '/api/public/${match[1]}/${match[2]}');
  }

  static Future<void> importArkhamDb(Map<String, dynamic> json) async {
    final metaText = json['meta'] as String? ?? '';
    final meta =
        {
          ...metaText.isEmpty ? const {} : jsonDecode(metaText) as Map,
        }.cast<String, dynamic>();
    final alternateFront = meta.remove('alternate_front') as String?;
    final alternateBack = meta.remove('alternate_back') as String?;
    final investigatorCode = json['investigator_code'] as String;
    final taboo = json['taboo_id']?.toString();

    final db = await DatabaseHelper.instance.db;
    final investigator = await db.query(
      'cards',
      where: 'code = ? AND type_code = ?',
      whereArgs: [investigatorCode, 'investigator'],
    );
    if (investigator.isEmpty) {
      throw FormatException('Unknown investigator $investigatorCode');
    }

    await db.transaction((txn) async {
      final deckId = await txn.insert('decks', {
        'name': json['name'] as String? ?? 'Imported deck',
        'investigator_code': investigatorCode,
        'alternate_front': alternateFront,
        'alternate_back': alternateBack,
        'selections': jsonEncode({
          for (final entry in meta.entries)
            if (entry.value is String) entry.key: entry.value,
        }),
        'xp': json['xp'] as int?,
        'xp_adjustment': json['xp_adjustment'] as int?,
        'taboo': TabooClause.lists.containsKey(taboo) ? taboo : null,
      });
      final batch = txn.batch();

      for (final (slots, side) in [
        (json['slots'], 0),
        (json['sideSlots'], 1),
      ]) {
        if (slots is! Map) continue;
        for (final entry in slots.entries) {
          batch.insert('deck_cards', {
            'deck_id': deckId,
            'card_code': entry.key,
            'count': entry.value,
            'side_deck': side,
          });
        }
      }

      await batch.commit(noResult: true);
    });
  }

  static Map<String, int> _slots(Map<String, DeckCard> cards) => {
    for (final deckCard in cards.values.where((deckCard) => deckCard.count > 0))
      deckCard.card.code: deckCard.count,
  };

  Future<void> updateCardPool(String? cardPool) async {
    _cardPool = cardPool;
    await _checkPool();
    notifyListeners();

    final db = await DatabaseHelper.instance.db;
    await db.update(
      'decks',
      {'card_pool': cardPool},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> _checkPool() async {
    final codes = [..._main.keys, ..._side.keys];
    if (poolPacks.isEmpty || codes.isEmpty) {
      _outOfPool = const {};
      return;
    }

    final pool = SqlClause.printedIn(poolPacks);
    final db = await DatabaseHelper.instance.db;
    final rows = await db.rawQuery(
      'SELECT code FROM card_simplified WHERE xp IS NOT NULL AND code IN '
      '(${List.filled(codes.length, '?').join(', ')}) AND NOT ${pool.sql}',
      [...codes, ...pool.args],
    );
    _outOfPool = rows.map((row) => row['code'] as String).toSet();
  }

  late final List<DeckChoice> choices = DeckChoice.parse(deckOptions);

  late final int _requiredSize = requiredSize(deckRequirements);

  late final int _randomWeaknesses = randomWeaknesses(deckRequirements);

  late final bool _hasSizeChoice = choices.any(
    (choice) => choice.kind == ChoiceKind.deckSize,
  );

  int get size =>
      ((_hasSizeChoice ? int.tryParse(_selections[deckSizeKey] ?? '') : null) ??
          _requiredSize) +
      _optionSize;

  int get _optionSize => choices
      .where((choice) => choice.kind == ChoiceKind.option)
      .fold(
        0,
        (acc, choice) =>
            acc +
            (choice.values
                    .where((value) => value.id == _selections[choice.key])
                    .firstOrNull
                    ?.size ??
                0),
      );

  static int requiredSize(String deckRequirements) =>
      deckRequirements
          .split(',')
          .map((part) => part.trim())
          .where((part) => part.startsWith('size:'))
          .map((part) => int.parse(part.substring(5)))
          .firstOrNull ??
      0;

  static int randomWeaknesses(String deckRequirements) =>
      'random:subtype:basicweakness'.allMatches(deckRequirements).length;

  static Iterable<List<String>> requiredCards(String deckRequirements) =>
      deckRequirements
          .split(',')
          .map((part) => part.trim())
          .where((part) => part.startsWith('card:'))
          .map((part) => part.split(':').skip(1).toList());

  late final List<String> requiredCodes =
      requiredCards(deckRequirements).expand((codes) => codes).toList();

  static Set<String> initialSignatureCodes(
    String deckRequirements, {
    bool standardSignatures = true,
    bool advancedSignatures = false,
    bool replacementSignatures = false,
  }) =>
      requiredCards(deckRequirements)
          .expand(
            (group) => [
              if (advancedSignatures &&
                  group.any((code) => code.startsWith('90')))
                ...group.where((code) => code.startsWith('90'))
              else if (standardSignatures)
                group.first,
              if (replacementSignatures)
                ...group.where((code) => code.startsWith('98')),
            ],
          )
          .toSet();

  static Future<void> initInDb(
    String name,
    SimplifiedCard investigator,
    Map<String, String> selections, {
    bool standardSignatures = true,
    bool advancedSignatures = false,
    bool replacementSignatures = false,
    String? alternateFront,
    String? alternateBack,
    String? cardPool,
    String? taboo,
  }) async {
    final db = await DatabaseHelper.instance.db;
    final clause = TabooClause.of(taboo);
    final deckRequirements =
        (await db.rawQuery(
              'SELECT ${clause.resolve('deck_requirements', 'card_simplified')} '
              'FROM card_simplified ${clause.join('card_simplified')} '
              'WHERE card_simplified.code = ?',
              [...clause.args, alternateBack ?? investigator.code],
            )).first['deck_requirements']
            as String;
    final codes = initialSignatureCodes(
      deckRequirements,
      standardSignatures: standardSignatures,
      advancedSignatures: advancedSignatures,
      replacementSignatures: replacementSignatures,
    );
    final limits = await db.rawQuery(
      'SELECT card_simplified.code, '
      '${clause.resolve('deck_limit', 'card_simplified')} '
      'FROM card_simplified ${clause.join('card_simplified')} '
      'WHERE card_simplified.code IN '
      '(${List.filled(codes.length, '?').join(', ')})',
      [...clause.args, ...codes],
    );
    final cards = {
      _randomBasicWeakness: max(1, randomWeaknesses(deckRequirements)),
      for (final row in limits) row['code'] as String: row['deck_limit'] as int,
      for (final code in _startingCards[investigator.code] ?? const []) code: 1,
    };

    final size =
        int.tryParse(selections[deckSizeKey] ?? '') ??
        requiredSize(deckRequirements);

    if (cards.containsKey(_occultEvidence)) {
      cards[_occultEvidence] = (size - 20) ~/ 10;
    }

    final deckId = await db.insert('decks', {
      'name': name,
      'investigator_code': investigator.code,
      'alternate_front': alternateFront,
      'alternate_back': alternateBack,
      'card_pool': cardPool,
      'taboo': taboo,
      'selections': jsonEncode(selections),
    });

    await Future.wait(
      cards.entries.map(
        (entry) => db.insert('deck_cards', {
          'deck_id': deckId,
          'card_code': entry.key,
          'count': entry.value,
          'side_deck': 0,
        }),
      ),
    );
  }

  Future<void> updateName(String newName) async {
    _name = newName;
    notifyListeners();

    final db = await DatabaseHelper.instance.db;
    await db.update(
      'decks',
      {'name': newName},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateSelections(Map<String, String> selections) async {
    _selections = selections;

    final occultEvidence = _main[_occultEvidence];
    occultEvidence?.count = (size - 20) ~/ 10;

    _limitFilter.setSelections(selections);
    _cachedLimitCounts = null;
    _cachedXpSpent = null;
    notifyListeners();

    final db = await DatabaseHelper.instance.db;
    await db.update(
      'decks',
      {'selections': jsonEncode(selections)},
      where: 'id = ?',
      whereArgs: [id],
    );

    if (occultEvidence != null) {
      await db.update(
        'deck_cards',
        {'count': occultEvidence.count},
        where: 'deck_id = ? AND card_code = ?',
        whereArgs: [id, _occultEvidence],
      );
    }
  }

  List<SimplifiedCard> get deckCards =>
      _main.values.map((card) => card.card).toList(growable: false);

  List<String> get extraDeckOptions =>
      _main.values
          .where((deckCard) => deckCard.card.deckOptions != null)
          .expand(
            (deckCard) =>
                List.filled(deckCard.count, deckCard.card.deckOptions!),
          )
          .toList();

  List<SimplifiedCard> get sideCards =>
      _side.values.map((card) => card.card).toList(growable: false);

  factory Deck.fromMap(Map<String, dynamic> map) {
    return Deck(
      id: map['id'],
      name: map['deck_name'],
      deckOptions: map['investigator_deck_options'],
      deckRequirements: map['investigator_deck_requirements'],
      selections: decodeSelections(map['selections']),
      investigator: ArkhamCard.fromMap({
        ...map,
        'code': map['investigator_code'],
      }),
      alternateFront: map['alternate_front'],
      alternateBack: map['alternate_back'],
      cardPool: map['card_pool'],
      taboo: map['deck_taboo'],
      previousDeck: map['previous_deck'],
      xp: map['deck_xp'],
      xpAdjustment: map['xp_adjustment'],
      physicalTrauma: map['physical_trauma'],
      mentalTrauma: map['mental_trauma'],
    );
  }

  static Map<String, String> decodeSelections(String? json) =>
      json == null
          ? const {}
          : (jsonDecode(json) as Map).cast<String, String>();

  DeckCard lookup(SimplifiedCard card, {required bool side}) =>
      (side ? _side[card.code] : _main[card.code]) ?? DeckCard(card, 0, side);

  late final InvestigatorFilter _limitFilter = InvestigatorFilter(
    deckOptions,
    investigator: investigator,
    selections: _selections,
  );
  List<int>? _cachedLimitCounts;

  List<int> get _limitCounts {
    if (_cachedLimitCounts != null) {
      return _cachedLimitCounts!;
    }

    final counts = List.filled(_limitFilter.limits.length, 0);

    for (final deckCard in _main.values.where(
      (deckCard) => !_isExtra(deckCard.card),
    )) {
      for (var copy = 0; copy < deckCard.count; copy++) {
        final charged = _limitFilter.chargedLimit(deckCard.card, counts);

        if (charged != null) {
          counts[charged]++;
        }
      }
    }

    return _cachedLimitCounts = counts;
  }

  bool canAdd(SimplifiedCard card, {required bool side}) =>
      lookup(card, side: side).count < deckLimit(card);

  int deckLimit(SimplifiedCard card) =>
      hasThirdCopy(card.code)
          ? 3
          : card.code == brandedSpell
          ? 1
          : card.deckLimit;

  bool get hasEldritchBrand => (_main[_eldritchBrand]?.count ?? 0) > 0;

  String? get brandedSpell =>
      hasEldritchBrand ? _selections[_brandedKey] : null;

  List<SimplifiedCard> get brandableSpells =>
      _main.values
          .map((deckCard) => deckCard.card)
          .where(
            (card) =>
                card.type == 'asset' &&
                card.traits.contains('Spell.') &&
                card.restrictions == null,
          )
          .toList();

  Future<void> setBrandedSpell(String code) =>
      updateSelections({..._selections, _brandedKey: code});

  List<SimplifiedCard> get thirdCopyCards =>
      _thirdCopyBoxes.keys.map((code) => _main[code]?.card).nonNulls.toList();

  bool hasThirdCopy(String code) =>
      _thirdCopyBoxes.containsKey(code) &&
      customizationXp(code, _thirdCopyBoxes[code]!) >= 3;

  List<String> _customizations(String code) =>
      _selections['cus_$code']?.split(',') ?? const [];

  List<String> _customization(String code, int option) => _customizations(code)
      .firstWhere((entry) => entry.startsWith('$option|'), orElse: () => '')
      .split('|');

  Map<int, ({int xp, String? choice})> customizations(String code) => {
    for (final [option, xp, ...choice] in _customizations(
      code,
    ).where((entry) => entry.contains('|')).map((entry) => entry.split('|')))
      if (int.tryParse(option) case final index?)
        index: (xp: int.tryParse(xp) ?? 0, choice: choice.firstOrNull),
  };

  int customizationXp(String code, int option) =>
      int.tryParse(_customization(code, option).elementAtOrNull(1) ?? '') ?? 0;

  Future<void> setCustomization(String code, int option, int xp) {
    final choice = _customization(code, option).skip(2);
    final boxes = [
      ..._customizations(code).where((entry) => !entry.startsWith('$option|')),
      if (xp > 0 || choice.isNotEmpty) ['$option', '$xp', ...choice].join('|'),
    ];

    return updateSelections({..._selections, 'cus_$code': boxes.join(',')});
  }

  Future<void> setThirdCopy(String code, bool bought) =>
      setCustomization(code, _thirdCopyBoxes[code]!, bought ? 3 : 0);

  void _invalidateLimits() {
    _cachedLimitCounts = null;
    _cachedXpSpent = null;
    _limitFilter.setExtraOptions(extraDeckOptions);
  }

  bool _isRequired(String code) =>
      requiredCodes.contains(code) || code == _randomBasicWeakness;

  void _add(SimplifiedCard card, {required bool side}) {
    final collection = side ? _side : _main;
    final deckCard = collection[card.code];

    if (deckCard == null) {
      collection[card.code] = DeckCard(card, 1, side);
    } else {
      deckCard.count++;
    }
  }

  bool _remove(SimplifiedCard card, {required bool side}) {
    final collection = side ? _side : _main;
    final deckCard = collection[card.code];

    if (deckCard == null || deckCard.count == 0) {
      return false;
    }

    deckCard.count--;

    if (deckCard.count == 0 && (side || !_isRequired(card.code))) {
      collection.remove(card.code);
    }

    return true;
  }

  void addCard(DeckCard cardToAdd) {
    if (!canAdd(cardToAdd.card, side: cardToAdd.side)) {
      return;
    }

    _add(cardToAdd.card, side: cardToAdd.side);
    _invalidateLimits();
    notifyListeners();
  }

  void removeCard(DeckCard cardToRemove) {
    if (!_remove(cardToRemove.card, side: cardToRemove.side)) {
      return;
    }

    _invalidateLimits();
    notifyListeners();
  }

  void moveToMain(DeckCard cardToMove) {
    if (!canAdd(cardToMove.card, side: false) ||
        !_remove(cardToMove.card, side: true)) {
      return;
    }

    _add(cardToMove.card, side: false);
    _invalidateLimits();
    notifyListeners();
  }

  Future<String?> drawRandomBasicWeakness() async {
    final placeholder = _main[_randomBasicWeakness];
    if (placeholder == null || placeholder.count == 0) return null;

    final db = await DatabaseHelper.instance.db;
    final taboo = tabooClause;
    final pools = [
      poolPacks,
      Settings.instance.ownedPacks,
    ].where((packs) => packs.isNotEmpty).map(SqlClause.printedIn);
    final rows = await db.rawQuery(
      'SELECT card_simplified.*, ${taboo.columns('card_simplified')} '
      'FROM card_simplified ${taboo.join('card_simplified')} '
      'WHERE card_simplified.subtype_code = ? '
      'AND card_simplified.code != ? AND NOT card_simplified.hidden'
      '${pools.map((pool) => ' AND ${pool.sql}').join()}',
      [
        ...taboo.args,
        'basicweakness',
        _randomBasicWeakness,
        ...pools.expand((pool) => pool.args),
      ],
    );

    final candidates =
        rows
            .map(SimplifiedCard.fromMap)
            .where(_limitFilter.allows)
            .expand(
              (card) => List.filled(
                (card.deckLimit -
                        lookup(card, side: false).count -
                        lookup(card, side: true).count)
                    .clamp(0, card.deckLimit),
                card,
              ),
            )
            .toList();
    if (candidates.isEmpty) return null;

    final chosen = candidates[Random().nextInt(candidates.length)];
    if (placeholder.count == 0) return null;
    _remove(placeholder.card, side: false);
    _add(chosen, side: false);
    _invalidateLimits();
    notifyListeners();
    return chosen.name;
  }

  String get investigatorName => investigator.name;

  int get cardsCount => _main.values.fold(0, (acc, el) => acc + el.count);

  int get xpCount =>
      _main.values.fold(0, (acc, el) => acc + el.count * _xpCost(el.card));

  static int _xpCost(SimplifiedCard card) =>
      (card.level ?? 0) * (card.exceptional ? 2 : 1) + (card.taboo?.xp ?? 0);

  int? _cachedXpSpent;

  bool get _isAscetic => (_main[_ascetic]?.count ?? 0) > 0;

  int get xp => previousDeck == null ? (_isAscetic ? 10 : 0) : _xp;

  int get xpSpent =>
      _cachedXpSpent ??=
          previousDeck != null
              ? _xpSpent()
              : _isAscetic
              ? xpCount
              : 0;

  int get xpAvailable => xp + _xpAdjustment - xpSpent;

  int _previousCount(String code) =>
      max((_previous[code]?.count ?? 0) - (_exiled[code] ?? 0), 0);

  int _xpSpent() {
    final removed = <String, List<int>>{};
    final myriads = <String>{};
    final rabbitHole = (_previous[_downTheRabbitHole]?.count ?? 0) > 0;
    var freeLevel0 =
        2 * (_main[_adaptable]?.count ?? 0) +
        _exiled.values.fold(0, (acc, count) => acc + count) +
        _deckSizeModifiers.entries.fold(
          0,
          (acc, entry) =>
              acc +
              max(entry.value, 0) *
                  max(
                    (_main[entry.key]?.count ?? 0) - _previousCount(entry.key),
                    0,
                  ),
        );
    var arcaneDiscount = _previous[_arcaneResearch]?.count ?? 0;
    var rabbitHoleDiscounts = rabbitHole ? 2 : 0;
    final dejaVuCopies = _main[_dejaVu]?.count ?? 0;
    var dejaVuDiscounts = 3 * dejaVuCopies;

    for (final previous in _previous.values) {
      final count =
          _previousCount(previous.card.code) -
          (_main[previous.card.code]?.count ?? 0);
      removed
          .putIfAbsent(previous.card.name, () => [])
          .addAll(List.filled(max(count, 0), _xpCost(previous.card)));
    }

    return _main.values.where((deckCard) => !_isExtra(deckCard.card)).fold(0, (
          acc,
          deckCard,
        ) {
          final card = deckCard.card;
          final added = deckCard.count - _previousCount(card.code);
          final cost = _xpCost(card);
          final replaced = removed[card.name] ?? [];
          var spent = 0;

          for (var copy = 0; copy < added; copy++) {
            if (card.myriad && !myriads.add('${card.name}_${card.level}')) {
              continue;
            }
            final upgradedFrom = replaced
                .where((removedCost) => removedCost < cost)
                .fold<int?>(null, (best, el) => max(best ?? el, el));
            replaced.remove(upgradedFrom);

            if (upgradedFrom == null && cost == 0 && freeLevel0 > 0) {
              freeLevel0--;
            } else if (upgradedFrom == null &&
                copy < (_exiled[card.code] ?? 0)) {
              final discount = min(min(dejaVuCopies, cost), dejaVuDiscounts);
              dejaVuDiscounts -= discount;
              spent += max(cost - discount, cost > 0 ? 0 : 1);
            } else if (upgradedFrom == null) {
              spent += max(cost, 1) + (rabbitHole && cost > 0 ? 1 : 0);
            } else {
              var upgrade = cost - upgradedFrom;
              if (arcaneDiscount > 0 && card.traits.contains('Spell.')) {
                upgrade = max(upgrade - arcaneDiscount, 0);
                arcaneDiscount = 0;
              }
              if (rabbitHoleDiscounts > 0) {
                upgrade = max(upgrade - 1, 0);
                rabbitHoleDiscounts--;
              }
              spent += upgrade;
            }
          }

          return acc + spent;
        }) +
        _customizationXp;
  }

  int get _customizationXp => _selections.entries
      .where(
        (entry) =>
            entry.key.startsWith('cus_') &&
            _main.containsKey(entry.key.substring(4)),
      )
      .fold(
        0,
        (acc, entry) =>
            acc +
            max(
              _boxesXp(entry.value) - _boxesXp(_previousSelections[entry.key]),
              0,
            ),
      );

  static int _boxesXp(String? boxes) => (boxes ?? '')
      .split(',')
      .map((box) => int.tryParse(box.split('|').elementAtOrNull(1) ?? '') ?? 0)
      .fold(0, (acc, xp) => acc + xp);

  Future<void> updateXpAdjustment(int adjustment) async {
    _xpAdjustment = adjustment;
    notifyListeners();

    final db = await DatabaseHelper.instance.db;
    await db.update(
      'decks',
      {'xp_adjustment': adjustment},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateTrauma(int physical, int mental) async {
    _physicalTrauma = physical;
    _mentalTrauma = mental;
    notifyListeners();

    final db = await DatabaseHelper.instance.db;
    await db.update(
      'decks',
      {'physical_trauma': physical, 'mental_trauma': mental},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  List<SimplifiedCard> get exileCards =>
      _main.values
          .map((deckCard) => deckCard.card)
          .where((card) => card.exile)
          .toList();

  Future<int> upgrade(int earned, {Map<String, int> exiled = const {}}) async {
    await storeCardsToDb();
    final db = await DatabaseHelper.instance.db;

    return db.transaction((txn) async {
      final nextId = await txn.insert('decks', {
        'name': name,
        'investigator_code': investigator.code,
        'selections': jsonEncode(_selections),
        'alternate_front': alternateFront,
        'alternate_back': alternateBack,
        'card_pool': _cardPool,
        'taboo': taboo,
        'previous_deck': id,
        'xp': (_isAscetic ? 0 : earned) + xpAvailable,
        'physical_trauma': _physicalTrauma,
        'mental_trauma': _mentalTrauma,
        'exiles': exiled.entries
            .expand((entry) => List.filled(entry.value, entry.key))
            .join(','),
      });
      await txn.rawInsert(
        'INSERT INTO deck_cards (deck_id, card_code, count, side_deck) '
        'SELECT ?, card_code, count, side_deck FROM deck_cards WHERE deck_id = ?',
        [nextId, id],
      );
      for (final MapEntry(key: code, value: count) in exiled.entries) {
        await txn.rawUpdate(
          'UPDATE deck_cards SET count = count - ? '
          'WHERE deck_id = ? AND card_code = ? AND side_deck = 0',
          [count, nextId, code],
        );
      }
      await txn.delete(
        'deck_cards',
        where: 'deck_id = ? AND count <= 0',
        whereArgs: [nextId],
      );
      await txn.update(
        'decks',
        {'next_deck': nextId},
        where: 'id = ?',
        whereArgs: [id],
      );
      return nextId;
    });
  }

  Future<void> delete() async {
    final db = await DatabaseHelper.instance.db;

    await db.rawDelete(
      '${_versions}DELETE FROM deck_cards WHERE deck_id IN versions',
      [id],
    );
    await db.rawDelete('${_versions}DELETE FROM decks WHERE id IN versions', [
      id,
    ]);
  }

  Future<void> undoUpgrade() async {
    final db = await DatabaseHelper.instance.db;

    await db.transaction((txn) async {
      await txn.delete('deck_cards', where: 'deck_id = ?', whereArgs: [id]);
      await txn.delete('decks', where: 'id = ?', whereArgs: [id]);
      await txn.update(
        'decks',
        {'next_deck': null},
        where: 'id = ?',
        whereArgs: [previousDeck],
      );
    });
  }

  Future<List<DeckVersion>> history() async {
    final db = await DatabaseHelper.instance.db;
    final decks = await db.rawQuery(
      '${_versions}SELECT id, xp, xp_spent, xp_adjustment FROM decks '
      'WHERE id IN versions ORDER BY id DESC',
      [id],
    );
    final cards = await db.rawQuery(
      '${_versions}SELECT deck_cards.deck_id, deck_cards.count, cards.code, '
      'cards.name, cards.xp FROM deck_cards '
      'JOIN cards ON cards.code = deck_cards.card_code '
      'WHERE deck_cards.deck_id IN versions AND NOT deck_cards.side_deck',
      [id],
    );

    return decks
        .map(
          (row) => DeckVersion.fromMap(
            row,
            cards.where((card) => card['deck_id'] == row['id']),
          ),
        )
        .toList();
  }

  int get _deckSizeModifier => _main.values.fold(
    0,
    (acc, el) => acc + el.count * (_deckSizeModifiers[el.card.code] ?? 0),
  );

  bool _isExtra(SimplifiedCard card) =>
      card.subtype != null || requiredCodes.contains(card.code);

  int get nonExtraCardsCount => _main.values
      .where((deckCard) => !_isExtra(deckCard.card) && !deckCard.card.permanent)
      .fold(0, (acc, el) => acc + el.count);

  bool get _hasRequiredCards =>
      requiredCards(deckRequirements).every(_hasEveryCopyOf) &&
      _main.values
              .where(
                (deckCard) => deckCard.card.subtype == Subtype.basicWeakness,
              )
              .fold(0, (acc, deckCard) => acc + deckCard.count) >=
          _randomWeaknesses;

  // TODO: recheck deck_limit is the required count once more cards are supported
  bool _hasEveryCopyOf(List<String> codes) {
    final held = codes.map((code) => _main[code]).whereType<DeckCard>();

    if (held.isEmpty) {
      return false;
    }

    return held.every(
      (deckCard) =>
          deckCard.count ==
          (deckCard.card.code == _occultEvidence
              ? (size - 20) ~/ 10
              : deckCard.card.deckLimit),
    );
  }

  // TODO: Eldritch Brand caps its branded spell at 1, but nothing records which spell
  bool get _hasTooManyCopies {
    final underworld = (_main[_underworldSupport]?.count ?? 0) > 0;
    final byTitle = <String, (int, int)>{};

    for (final deckCard in _main.values) {
      final card = deckCard.card;
      final title =
          card.level == null
              ? card.code
              : _preciousMementos.contains(card.code)
              ? '${card.name} (${card.subname})'
              : card.name;
      final limit =
          underworld && !_isExtra(card)
              ? 1
              : card.myriad
              ? 3
              : deckLimit(card);
      final (count, lowest) = byTitle[title] ?? (0, limit);

      byTitle[title] = (count + deckCard.count, min(lowest, limit));
    }

    return byTitle.values.any((entry) => entry.$1 > entry.$2) ||
        _side.values.any(
          (deckCard) => deckCard.count > deckCard.card.deckLimit,
        );
  }

  DeckError? get _limitError {
    final limits = _limitFilter.limits;

    for (var i = 0; i < limits.length; i++) {
      if (limits[i] != null && _limitCounts[i] > limits[i]!.limit) {
        return DeckError(limits[i]!.error);
      }
    }

    return null;
  }

  bool get _hasOutOfPoolCards => _outOfPool.any(
    (code) => (_main[code]?.count ?? 0) + (_side[code]?.count ?? 0) > 0,
  );

  DeckError? get _notAllowedError =>
      _main.values
              .where((deckCard) => !_isExtra(deckCard.card))
              .every((deckCard) => _limitFilter.allows(deckCard.card))
          ? null
          : DeckError.notAllowed;

  DeckError? get _atLeastError {
    final error = _limitFilter.atLeastError(
      _main.values
          .where((deckCard) => !_isExtra(deckCard.card))
          .map((deckCard) => (deckCard.card, deckCard.count)),
    );

    return error == null ? null : DeckError(error);
  }

  DeckError? validate() {
    if (!_hasRequiredCards) {
      return DeckError.missingRequired;
    } else if (_hasTooManyCopies) {
      return DeckError.tooManyCopies;
    } else if (_notAllowedError != null) {
      return _notAllowedError;
    } else if (_hasOutOfPoolCards) {
      return DeckError.outOfPool;
    } else if (_limitError != null) {
      return _limitError;
    } else if (_atLeastError != null) {
      return _atLeastError;
    } else if (nonExtraCardsCount > size + _deckSizeModifier) {
      return DeckError.tooManyCards;
    } else if (nonExtraCardsCount < size + _deckSizeModifier) {
      return DeckError.notEnoughCards;
    }

    return null;
  }

  Future<void> fetchCards() async {
    final db = await DatabaseHelper.instance.db;
    final taboo = tabooClause;
    final rows = await db.rawQuery(
      'SELECT card_simplified.*, deck_cards.deck_id, deck_cards.count, '
      'deck_cards.side_deck, ${taboo.columns('card_simplified')} '
      'FROM card_simplified JOIN deck_cards ON card_code = card_simplified.code '
      '${taboo.join('card_simplified')} '
      'WHERE deck_cards.deck_id IN (?, ?)',
      [...taboo.args, id, previousDeck],
    );

    _main.clear();
    _side.clear();
    _previous.clear();

    for (final map in rows) {
      final deckCard = DeckCard.fromMap(map);

      if (map['deck_id'] != id) {
        if (!deckCard.side) _previous[deckCard.card.code] = deckCard;
      } else if (deckCard.side) {
        _side[deckCard.card.code] = deckCard;
      } else {
        _main[deckCard.card.code] = deckCard;
      }
    }

    if (previousDeck != null) {
      final versions = await db.query(
        'decks',
        columns: ['id', 'selections', 'exiles'],
        where: 'id IN (?, ?)',
        whereArgs: [id, previousDeck],
      );

      for (final version in versions) {
        if (version['id'] == id) {
          _exiled = ((version['exiles'] as String?) ?? '')
              .split(',')
              .where((code) => code.isNotEmpty)
              .fold(
                {},
                (acc, code) =>
                    acc..update(code, (n) => n + 1, ifAbsent: () => 1),
              );
        } else {
          _previousSelections = decodeSelections(
            version['selections'] as String?,
          );
        }
      }
    }

    await _checkPool();
    _invalidateLimits();
  }

  Future<void>? _pendingWrite;
  Future<void> get pendingWrite => _pendingWrite ?? Future.value();

  Future<void> storeCardsToDb() {
    final write = _storeCardsToDb();
    _pendingWrite = write;
    return write;
  }

  Future<void> _storeCardsToDb() async {
    final db = await DatabaseHelper.instance.db;
    await db.delete('deck_cards', where: 'deck_id = ?', whereArgs: [id]);
    final batch = db.batch();

    for (final card in _main.values) {
      batch.insert('deck_cards', card.toMap(id));
    }

    for (final card in _side.values) {
      batch.insert('deck_cards', card.toMap(id));
    }

    batch.update(
      'decks',
      {'xp': xp, 'xp_spent': xpSpent},
      where: 'id = ?',
      whereArgs: [id],
    );

    await batch.commit(noResult: true);
  }
}

class DeckVersion {
  final int id;
  final int xp;
  final int xpSpent;
  final int xpAdjustment;
  final Map<String, ({String name, int? level, int count})> cards;

  const DeckVersion({
    required this.id,
    required this.xp,
    required this.xpSpent,
    required this.xpAdjustment,
    required this.cards,
  });

  factory DeckVersion.fromMap(
    Map<String, dynamic> map,
    Iterable<Map<String, dynamic>> cards,
  ) => DeckVersion(
    id: map['id'],
    xp: map['xp'] ?? 0,
    xpSpent: map['xp_spent'] ?? 0,
    xpAdjustment: map['xp_adjustment'] ?? 0,
    cards: {
      for (final card in cards)
        card['code'] as String: (
          name: card['name'] as String,
          level: card['xp'] as int?,
          count: card['count'] as int,
        ),
    },
  );

  int get xpAvailable => xp + xpAdjustment;

  List<({String name, int? level, int change})> changesFrom(
    DeckVersion previous,
  ) =>
      {...previous.cards.keys, ...cards.keys}
          .map(
            (code) => (
              name: (cards[code] ?? previous.cards[code])!.name,
              level: (cards[code] ?? previous.cards[code])!.level,
              change:
                  (cards[code]?.count ?? 0) -
                  (previous.cards[code]?.count ?? 0),
            ),
          )
          .where((entry) => entry.change != 0)
          .toList();
}

class DeckCard {
  final SimplifiedCard card;
  int count;
  final bool side;

  DeckCard(this.card, this.count, this.side);

  DeckCard.fromMap(Map<String, dynamic> map)
    : card = SimplifiedCard.fromMap(map),
      count = map['count'],
      side = map['side_deck'] == 1;

  Map<String, dynamic> toMap(int deckId) {
    return {
      'deck_id': deckId,
      'card_code': card.code,
      'count': count,
      'side_deck': side ? 1 : 0,
    };
  }
}

@immutable
class DeckError {
  final String text;

  const DeckError(this.text);

  static const notEnoughCards = DeckError("Deck contains too few cards");
  static const tooManyCards = DeckError("Deck contains too many cards");
  static const missingRequired = DeckError("Deck is missing a required card");
  static const notAllowed = DeckError(
    "Deck contains a card the investigator cannot take",
  );
  static const tooManyCopies = DeckError(
    "Deck contains too many copies of a card",
  );
  static const outOfPool = DeckError(
    "Deck contains a card outside its card pool",
  );
  static const generic = DeckError("");
}
