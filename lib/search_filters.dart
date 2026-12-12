import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/card_list.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/factions.dart';
import 'package:arkham_decks/investigator_filter.dart';
import 'package:arkham_decks/settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class SearchFilters extends ChangeNotifier {
  String _searchText = '';
  final ValueNotifier<bool> includeText = ValueNotifier(false);
  final bool _collection;
  final String? taboo;
  final ValueNotifier<int> cardCount = ValueNotifier<int>(0);
  final FactionFilter factionFilter = FactionFilter();
  final TypeFilter typeFilter = TypeFilter();
  final WeaknessFilter weaknessFilter = WeaknessFilter();
  final LevelFilter levelFilter = LevelFilter();
  final CostFilter costFilter = CostFilter();
  final TraitFilter traitFilter = TraitFilter();
  final PackFilter packFilter = PackFilter();
  final CardPoolFilter cardPoolFilter = CardPoolFilter();
  final CardPoolFilter collectionFilter = CardPoolFilter();
  late final InvestigatorFilter investigatorFilter;

  Iterable<BaseFilter> get filters => [
    factionFilter,
    typeFilter,
    weaknessFilter,
    levelFilter,
    costFilter,
    traitFilter,
    packFilter,
    cardPoolFilter,
    collectionFilter,
    investigatorFilter,
  ];
  //TODO: investigatorFilter might be handled differently if the computation becomes too slow
  //(the query is quite long and it's constant, it can be computed only once instead of at every call)

  @override
  SearchFilters({
    String? deckOptions,
    SimplifiedCard? investigator,
    List<String> requiredCodes = const [],
    Map<String, String> selections = const {},
    bool collection = true,
    this.taboo,
  }) : _collection = collection {
    investigatorFilter = InvestigatorFilter(
      deckOptions,
      investigator: investigator,
      requiredCodes: requiredCodes,
      selections: selections,
    );

    for (final filter in filters) {
      filter.addListener(notifyListeners);
    }
    if (!collection) return;
    _syncCollection();
    Settings.instance.addListener(_syncCollection);
  }

  void _syncCollection() =>
      collectionFilter.setPacks(Settings.instance.ownedPacks);

  @override
  void dispose() {
    if (_collection) Settings.instance.removeListener(_syncCollection);
    includeText.dispose();
    for (final filter in filters) {
      filter.removeListener(notifyListeners);
    }
    super.dispose();
  }

  void clear() {
    for (final filter in filters) {
      filter.clear();
    }
  }

  void refresh() => notifyListeners();

  void updateSearchText(String text) {
    _searchText = text.trim();
    notifyListeners();
  }

  String get searchText => _searchText;

  void toggleIncludeText() {
    includeText.value = !includeText.value;
    if (_searchText.isNotEmpty) notifyListeners();
  }

  Future<CardList> queryDb() async {
    List<String> whereConditions = [];
    List<String> whereArgs = [];

    if (_searchText.isNotEmpty) {
      final pattern = '%${_searchText.toLowerCase()}%';
      whereConditions.add(
        'code IN (SELECT code FROM cards WHERE search_name LIKE ?'
        '${includeText.value ? ' OR LOWER(text) LIKE ?' : ''})',
      );
      whereArgs.addAll([pattern, if (includeText.value) pattern]);
    }

    for (final filter in filters) {
      if (filter.isActive) {
        final clause = filter.whereClause;
        whereConditions.add('(${clause.sql})');
        whereArgs.addAll(clause.args);
      }
    }

    whereConditions.add('NOT hidden');

    final cardList = await CardList.queryDb(
      whereConditions.join(' AND '),
      whereArgs,
      TabooClause.of(taboo),
    );

    cardCount.value = cardList.length;
    return cardList;
  }
}

class SqlClause {
  final String sql;
  final List<String> args;
  SqlClause(this.sql, this.args);

  // card_simplified keeps a single printing per card, reprints live in printings
  SqlClause.printedIn(List<String> packs)
    : sql =
          'code IN (SELECT canonical_code FROM printings WHERE pack_code IN '
              '(${List.filled(packs.length, '?').join(', ')}))',
      args = packs;
}

abstract class BaseFilter extends ChangeNotifier {
  bool get isActive;

  ///This is only called if the filter is active
  SqlClause get whereClause;
  void clear();
}

class FactionFilter extends BaseFilter {
  final Set<Faction> _selected = {};

  Set<Faction> get selected => Set.unmodifiable(_selected);

  @override
  bool get isActive => selected.isNotEmpty;

  void setActives(Set<Faction> actives) {
    _selected
      ..clear()
      ..addAll(actives);
    notifyListeners();
  }

  bool isFactionSelected(Faction faction) {
    return selected.contains(faction);
  }

  @override
  void clear() {
    _selected.clear();
    notifyListeners();
  }

  @override
  SqlClause get whereClause {
    final placeholders = List.filled(selected.length, '?').join(',');
    final args = selected.map((faction) => faction.name).toList();

    return SqlClause(
      '(faction_code IN ($placeholders) OR faction2_code IN ($placeholders) OR faction3_code IN ($placeholders))',
      [...args, ...args, ...args],
    );
  }
}

//TODO: export this somewhere decent
enum Type {
  //investigator('investigator'),
  asset('asset'),
  event('event'),
  skill('skill');

  const Type(this.name);

  final String name;
}

class TypeFilter extends BaseFilter {
  final Set<Type> _selected = {};

  Set<Type> get selected => Set.unmodifiable(_selected);

  @override
  bool get isActive => _selected.isNotEmpty;

  void setActives(Set<Type> actives) {
    _selected
      ..clear()
      ..addAll(actives);
    notifyListeners();
  }

  @override
  void clear() {
    _selected.clear();
    notifyListeners();
  }

  @override
  SqlClause get whereClause {
    final placeholders = List.filled(selected.length, '?').join(',');
    final args =
        selected.map((type) {
          return type.name;
        }).toList();

    return SqlClause('(type_code IN ($placeholders))', args);
  }
}

class WeaknessFilter extends BaseFilter {
  final Set<Subtype> _selected = {};

  Set<Subtype> get selected => Set.unmodifiable(_selected);

  @override
  bool get isActive => _selected.isNotEmpty;

  void setActives(Set<Subtype> actives) {
    _selected
      ..clear()
      ..addAll(actives);
    notifyListeners();
  }

  @override
  void clear() {
    _selected.clear();
    notifyListeners();
  }

  @override
  SqlClause get whereClause {
    final placeholders = List.filled(selected.length, '?').join(',');
    final args = selected.map((subtype) => subtype.name).toList();

    return SqlClause('(subtype_code IN ($placeholders))', args);
  }
}

class LevelFilter extends BaseFilter {
  int _min = 0, _max = 5;

  int get min => _min;
  int get max => _max;

  @override
  bool get isActive => _min != 0 || _max != 5;

  void updateValues(RangeValues values) {
    _min = values.start.toInt();
    _max = values.end.toInt();
    notifyListeners();
  }

  @override
  void clear() {
    _min = 0;
    _max = 5;
    notifyListeners();
  }

  @override
  SqlClause get whereClause {
    //TODO: this should not be called xp
    return SqlClause('(xp BETWEEN ? AND ?)', [
      _min.toString(),
      _max.toString(),
    ]);
  }
}

class CostFilter extends BaseFilter {
  int _min = 0, _max = 20;

  int get min => _min;
  int get max => _max;

  @override
  bool get isActive => _min != 0 || _max != 20;

  void updateValues(RangeValues values) {
    _min = values.start.toInt();
    _max = values.end.toInt();

    notifyListeners();
  }

  @override
  void clear() {
    _min = 0;
    _max = 20;
    notifyListeners();
  }

  @override
  SqlClause get whereClause {
    return SqlClause('(cost <= ? AND cost >= ?)', [
      _max.toString(),
      _min.toString(),
    ]);
  }
}

class TraitFilter extends BaseFilter {
  final Set<String> _traits = {};

  Set<String> get traits => Set.unmodifiable(_traits);

  @override
  void clear() {
    _traits.clear();
    notifyListeners();
  }

  @override
  bool get isActive => _traits.isNotEmpty;

  bool contains(String trait) => _traits.contains(trait);

  void addTrait(String trait) {
    if (_traits.add(trait)) {
      notifyListeners();
    }
  }

  void removeTrait(String trait) {
    if (_traits.remove(trait)) {
      notifyListeners();
    }
  }

  @override
  SqlClause get whereClause {
    final condition = List.filled(_traits.length, 'traits LIKE ?').join(' OR ');
    final args = _traits.map((trait) => '%$trait%').toList();

    return SqlClause('($condition)', args);
  }
}

class PackFilter extends BaseFilter {
  final Map<Cycle, List<Pack>> _selectedPacks = {};

  PackFilter() {
    for (final cycle in Cycle.values) {
      _selectedPacks[cycle] = [];
    }
  }

  @override
  void clear() {
    _selectedPacks.forEach((key, value) => value.clear());
    notifyListeners();
  }

  @override
  bool get isActive => _selectedPacks.entries
      .map((entry) => entry.value.isNotEmpty)
      .fold(false, (p, v) => p | v);

  bool get isEmpty => !isActive;

  String selectedText() {
    final List<String> res = [];

    for (final entry in _selectedPacks.entries) {
      final cycle = entry.key;
      final packs = entry.value;

      if (cycle.packs.length == packs.length) {
        res.add(cycle.name);
      } else {
        res.addAll(packs.map((p) => p.name));
      }

      // 100 character limit for this field
      if (res.fold<int>(0, (prev, el) => prev + el.length) >= 100) {
        res.add('...');
        break;
      }
    }

    return res.join(', ');
  }

  void setPacks(List<Pack> packs) {
    for (final pack in packs) {
      _selectedPacks[pack.cycle]!.add(pack);
    }
    notifyListeners();
  }

  void addCycle(Cycle cycle) {
    _selectedPacks[cycle]!.addAll(cycle.packs);
    notifyListeners();
  }

  void removeCycle(Cycle cycle) {
    _selectedPacks[cycle] = [];
    notifyListeners();
  }

  void addPack(Cycle cycle, Pack pack) {
    _selectedPacks[cycle]!.add(pack);
    notifyListeners();
  }

  void removePack(Cycle cycle, Pack pack) {
    _selectedPacks[cycle]!.remove(pack);
    notifyListeners();
  }

  bool? contains(Cycle cycle) {
    if (_selectedPacks[cycle]!.isEmpty) {
      return false;
    } else if (cycle.packs.length == _selectedPacks[cycle]!.length) {
      return true;
    } else {
      return null;
    }
  }

  bool containsPack(Cycle cycle, Pack pack) {
    return _selectedPacks[cycle]!.contains(pack);
  }

  Set<String> get packCodes =>
      _selectedPacks.values.expand((packs) => packs).map((p) => p.code).toSet();

  @override
  SqlClause get whereClause => SqlClause.printedIn(packCodes.toList());
}

class CardPoolFilter extends BaseFilter {
  List<String> _packs = const [];

  void setPacks(List<String> packs) {
    if (listEquals(_packs, packs)) {
      return;
    }

    _packs = packs;
    notifyListeners();
  }

  @override
  bool get isActive => _packs.isNotEmpty;

  @override
  SqlClause get whereClause => SqlClause.printedIn(_packs);

  @override
  /// The pool belongs to the deck, clearing the filters keeps it
  void clear() {}
}
