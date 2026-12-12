class Cycle {
  static late List<Cycle> _values;

  final String code;
  final String name;
  final List<Pack> packs;

  Cycle({required this.code, required this.name, required List<Pack> packs})
    : packs = List.unmodifiable(packs);

  static const _icons = {
    'investigator': 'core',
    'investigator_decks_ch2': 'core_ch2',
    'side_stories': 'core',
  };

  static List<Cycle> get values => List.unmodifiable(_values);

  String get icon => _icons[code] ?? code;

  static void initValues(
    List<Map<String, dynamic>> cyclesRows,
    List<Map<String, dynamic>> packsRows,
  ) {
    final Map<String, List<Pack>> packsByCycle = {};

    for (final packMap in packsRows) {
      final cycleCode = packMap['cycle_code'] as String;
      packsByCycle
          .putIfAbsent(cycleCode, () => [])
          .add(
            Pack(
              code: packMap['code'],
              name: packMap['name'],
              chapter: packMap['chapter'] as int? ?? 1,
            ),
          );
    }

    _values = cyclesRows
        .map((cycleMap) {
          final code = cycleMap['code'] as String;
          return Cycle(
            code: code,
            name: cycleMap['name'],
            packs: packsByCycle[code]!,
          );
        })
        .toList(growable: false);
  }

  @override
  bool operator ==(Object other) {
    if (other is! Cycle) {
      return false;
    }
    return code == other.code;
  }

  @override
  int get hashCode => code.hashCode;

  static Cycle fromPackCode(String code) {
    for (final cycle in _values) {
      for (final pack in cycle.packs) {
        if (pack.code == code) {
          return cycle;
        }
      }
    }

    // should never get here
    return _values[0];
  }
}

class Pack {
  final String code;
  final String name;
  final int chapter;

  Pack({required this.code, required this.name, this.chapter = 1});

  String get icon => cycle.code.startsWith('investigator') ? code : cycle.icon;

  @override
  bool operator ==(Object other) {
    if (other is! Pack) {
      return false;
    }

    return code == other.code;
  }

  Cycle get cycle {
    for (final cycle in Cycle._values) {
      for (final pack in cycle.packs) {
        if (pack.code == code) {
          return cycle;
        }
      }
    }

    // should never get here
    return Cycle._values[0];
  }

  @override
  int get hashCode => code.hashCode;

  static Pack fromCode(String code) {
    for (final cycle in Cycle._values) {
      for (final pack in cycle.packs) {
        if (pack.code == code) {
          return pack;
        }
      }
    }
    // should never get here
    return Cycle._values[0].packs[0];
  }
}
