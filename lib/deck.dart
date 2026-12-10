import 'dart:convert';
import 'dart:math';

import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/deck_choices.dart';
import 'package:arkham_decks/investigator_filter.dart';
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

class Deck extends ChangeNotifier {
  final int id;
  String _name;
  final ArkhamCard investigator;
  final String deckOptions;
  final String deckRequirements;
  int _size;
  Map<String, String> _selections;
  final int signaturesCount;
  final Map<String, DeckCard> _main = {};
  final Map<String, DeckCard> _side = {};

  Deck({
    required this.id,
    required String name,
    required this.investigator,
    required this.deckOptions,
    required this.deckRequirements,
    required int size,
    required this.signaturesCount,
    Map<String, String> selections = const {},
  }) : _name = name,
       _size = size,
       _selections = selections;

  String get name => _name;
  int get size => _size;
  Map<String, String> get selections => _selections;

  late final List<DeckChoice> choices = DeckChoice.parse(deckOptions);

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
  }) async {
    final db = await DatabaseHelper.instance.db;
    final taboo = TabooClause.active();
    final deckRequirements =
        (await db.rawQuery(
              'SELECT ${taboo.resolve('deck_requirements', 'card_simplified')} '
              'FROM card_simplified ${taboo.join('card_simplified')} '
              'WHERE card_simplified.code = ?',
              [...taboo.args, investigator.code],
            )).first['deck_requirements']
            as String;
    final parts = deckRequirements.split(',').map((s) => s.trim());
    int size = 0;
    final codes = initialSignatureCodes(
      deckRequirements,
      standardSignatures: standardSignatures,
      advancedSignatures: advancedSignatures,
      replacementSignatures: replacementSignatures,
    );
    final limits = await db.rawQuery(
      'SELECT card_simplified.code, '
      '${taboo.resolve('deck_limit', 'card_simplified')} '
      'FROM card_simplified ${taboo.join('card_simplified')} '
      'WHERE card_simplified.code IN '
      '(${List.filled(codes.length, '?').join(', ')})',
      [...taboo.args, ...codes],
    );
    final cards = {
      _randomBasicWeakness: 1,
      for (final row in limits) row['code'] as String: row['deck_limit'] as int,
    };

    for (final part in parts) {
      if (part.startsWith('size:')) {
        size = int.parse(part.substring(5));
      }
    }

    size = int.tryParse(selections[deckSizeKey] ?? '') ?? size;

    if (cards.containsKey(_occultEvidence)) {
      cards[_occultEvidence] = (size - 20) ~/ 10;
    }

    final deckId = await db.insert('decks', {
      'name': name,
      'investigator_code': investigator.code,
      'size': size,
      'selections': jsonEncode(selections),
      'signatures_count': cards.values.fold<int>(0, (acc, el) => acc + el),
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
    _size = int.tryParse(selections[deckSizeKey] ?? '') ?? _size;

    final occultEvidence = _main[_occultEvidence];
    occultEvidence?.count = (_size - 20) ~/ 10;

    _limitFilter.setSelections(selections);
    _cachedLimitCounts = null;
    notifyListeners();

    final db = await DatabaseHelper.instance.db;
    await db.update(
      'decks',
      {'selections': jsonEncode(selections), 'size': _size},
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
      size: map['size'],
      selections: decodeSelections(map['selections']),
      signaturesCount: map['signatures_count'],
      investigator: ArkhamCard.fromMap(map),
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
      lookup(card, side: side).count < card.deckLimit;

  void _invalidateLimits() {
    _cachedLimitCounts = null;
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
    final taboo = TabooClause.active();
    //TODO: limit this to the current collection
    final rows = await db.rawQuery(
      'SELECT card_simplified.*, ${taboo.columns('card_simplified')} '
      'FROM card_simplified ${taboo.join('card_simplified')} '
      'WHERE card_simplified.subtype_code = ? '
      'AND card_simplified.code != ? AND NOT card_simplified.hidden',
      [...taboo.args, 'basicweakness', _randomBasicWeakness],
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

  int get xpCount => _main.values.fold(
    0,
    (acc, el) =>
        acc +
        el.count *
            ((el.card.level ?? 0) * (el.card.exceptional ? 2 : 1) +
                (el.card.taboo?.xp ?? 0)),
  );

  int get _deckSizeModifier => _main.values.fold(
    0,
    (acc, el) => acc + el.count * (_deckSizeModifiers[el.card.code] ?? 0),
  );

  bool _isExtra(SimplifiedCard card) =>
      card.subtype != null || requiredCodes.contains(card.code);

  // TODO: signaturesCount is dead now, drop the column
  int get nonExtraCardsCount => _main.values
      .where((deckCard) => !_isExtra(deckCard.card) && !deckCard.card.permanent)
      .fold(0, (acc, el) => acc + el.count);

  bool get _hasRequiredCards =>
      requiredCards(deckRequirements).every(_hasEveryCopyOf) &&
      (!deckRequirements.contains('random:subtype:basicweakness') ||
          _main.values.any(
            (deckCard) =>
                deckCard.count > 0 &&
                deckCard.card.subtype == Subtype.basicWeakness,
          ));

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
              ? (_size - 20) ~/ 10
              : deckCard.card.deckLimit),
    );
  }

  bool get _hasTooManyCopies => [
    ..._main.values,
    ..._side.values,
  ].any((deckCard) => deckCard.count > deckCard.card.deckLimit);

  DeckError? get _limitError {
    final limits = _limitFilter.limits;

    for (var i = 0; i < limits.length; i++) {
      if (limits[i] != null && _limitCounts[i] > limits[i]!.limit) {
        return DeckError(limits[i]!.error);
      }
    }

    return null;
  }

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
    } else if (_limitError != null) {
      return _limitError;
    } else if (_atLeastError != null) {
      return _atLeastError;
    } else if (nonExtraCardsCount > _size + _deckSizeModifier) {
      return DeckError.tooManyCards;
    } else if (nonExtraCardsCount < _size + _deckSizeModifier) {
      return DeckError.notEnoughCards;
    }

    return null;
  }

  Future<void> fetchCards() async {
    final db = await DatabaseHelper.instance.db;
    final taboo = TabooClause.active();
    final rows = await db.rawQuery(
      'SELECT card_simplified.*, deck_cards.count, deck_cards.side_deck, '
      '${taboo.columns('card_simplified')} '
      'FROM card_simplified JOIN deck_cards ON card_code = card_simplified.code '
      '${taboo.join('card_simplified')} '
      'WHERE deck_cards.deck_id = ?',
      [...taboo.args, id],
    );

    _main.clear();
    _side.clear();

    rows.map((map) => DeckCard.fromMap(map)).forEach((deckCard) {
      if (deckCard.side) {
        _side[deckCard.card.code] = deckCard;
      } else {
        _main[deckCard.card.code] = deckCard;
      }
    });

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

    await batch.commit(noResult: true);
  }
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
  static const generic = DeckError("");
}
