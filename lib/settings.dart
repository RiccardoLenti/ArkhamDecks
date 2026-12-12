import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/database.dart';
import 'package:flutter/foundation.dart';

class Settings extends ChangeNotifier {
  static final Settings instance = Settings._();

  static const latestTaboo = 'latest';
  static const noTaboo = 'none';

  String _taboo = latestTaboo;
  bool _relaxedPool = false;
  Set<String> _collection = const {};
  bool _ownedOnly = false;

  Settings._();

  String get taboo => _taboo;
  bool get relaxedPool => _relaxedPool;
  Set<String> get collection => _collection;
  bool get ownedOnly => _ownedOnly;
  List<String> get ownedPacks =>
      _ownedOnly ? (_collection.toList()..sort()) : const [];

  void initValues(List<Map<String, dynamic>> rows) {
    final values = {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };

    final taboo = values['taboo'];
    _taboo =
        taboo == noTaboo || TabooClause.lists.containsKey(taboo)
            ? taboo!
            : latestTaboo;
    _relaxedPool = values['relaxed_pool'] == '1';
    _collection =
        (values['collection'] ?? '')
            .split(',')
            .where((code) => code.isNotEmpty)
            .toSet();
    _ownedOnly = values['owned_only'] == '1';
    _selectTaboo();
  }

  void _selectTaboo() => TabooClause.select(switch (_taboo) {
    latestTaboo => TabooClause.lists.keys.lastOrNull,
    noTaboo => null,
    _ => _taboo,
  });

  Future<void> setTaboo(String taboo) async {
    _taboo = taboo;
    _selectTaboo();
    notifyListeners();
    await _store('taboo', taboo);
  }

  Future<void> setRelaxedPool(bool relaxed) async {
    _relaxedPool = relaxed;
    notifyListeners();
    await _store('relaxed_pool', relaxed ? '1' : '0');
  }

  Future<void> setCollection(
    Set<String> packs, {
    required bool ownedOnly,
  }) async {
    if (setEquals(packs, _collection) && ownedOnly == _ownedOnly) return;
    _collection = packs;
    _ownedOnly = ownedOnly;
    notifyListeners();
    await _store('collection', packs.join(','));
    await _store('owned_only', ownedOnly ? '1' : '0');
  }

  Future<void> _store(String key, String value) async {
    final db = await DatabaseHelper.instance.db;
    await db.rawInsert(
      'INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)',
      [key, value],
    );
  }
}
