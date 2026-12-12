import 'dart:convert';
import 'dart:math';

import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/theme.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:arkham_decks/factions.dart';
import 'package:arkham_decks/icon_manager.dart';

typedef CustomizationOption =
    ({int xp, String? textChange, int position, String? choice});

List<CustomizationOption>? _parseCustomizationOptions(String? json) =>
    json == null
        ? null
        : [
          for (final option in jsonDecode(json) as List)
            (
              xp: option['xp'] as int? ?? 0,
              textChange: option['text_change'] as String?,
              position: option['position'] as int? ?? 0,
              choice: option['choice'] as String?,
            ),
        ];

const _commitSkillNames = [
  'skill_willpower',
  'skill_intellect',
  'skill_combat',
  'skill_agility',
  'skill_wild',
];

List<int?> _commitSkills(Map<String, dynamic> map) =>
    _commitSkillNames.map((name) => map[name] as int?).toList();

class SimplifiedCard {
  final String code;
  final int? cost;
  final String name;
  final String? subname;
  final Faction faction;
  final List<Faction> multiFactions;
  final String type;
  final Subtype? subtype;
  final List<String>? slots;
  final int? level;
  final int deckLimit;
  final bool exceptional;
  final bool permanent;
  final bool myriad;
  final bool exile;
  final Taboo? taboo;
  final String? deckOptions;
  final String? deckRequirements;
  final List<String> traits;
  final String? restrictions;
  final String? tags;
  final String? uses;
  final List<int?> commitSkills;

  SimplifiedCard({
    required this.code,
    required this.cost,
    required this.name,
    required this.subname,
    required this.faction,
    required this.type,
    List<String>? slots,
    required this.level,
    required this.deckLimit,
    this.exceptional = false,
    this.permanent = false,
    this.myriad = false,
    this.exile = false,
    this.multiFactions = const [],
    this.subtype,
    this.taboo,
    this.deckOptions,
    this.deckRequirements,
    List<String>? traits,
    this.restrictions,
    this.tags,
    this.uses,
    List<int?>? commitSkills,
  }) : slots = slots ?? const [],
       traits = traits ?? const [],
       commitSkills = commitSkills ?? const [];

  factory SimplifiedCard.fromMap(Map<String, dynamic> map) {
    if (map['faction2_code'] != null) {
      final multiFactions = [
        Faction.fromString(map['faction_code']),
        Faction.fromString(map['faction2_code']),
        Faction.fromString(map['faction3_code']),
      ];

      // TODO: fix the deckLimit check. The only cards without a deck_limit
      // are sophie and the disciplines back sides. They are linked with back_link
      return SimplifiedCard(
        code: map['code'],
        cost: map['cost'],
        name: map['name'],
        subname: map['subname'],
        faction: Faction.multi,
        multiFactions: multiFactions.nonNulls.toList(growable: false),
        type: map['type_code'],
        subtype: Subtype.fromString(map['subtype_code']),
        slots: (map['slot'] as String?)?.split('. '),
        level: map['xp'],
        deckLimit: map['deck_limit'] ?? 1,
        exceptional: map['exceptional'] == 1,
        permanent: map['permanent'] == 1,
        myriad: map['myriad'] == 1,
        exile: map['exile'] == 1,
        taboo: Taboo.fromSimplifiedMap(map),
        deckOptions: map['deck_options'],
        deckRequirements: map['deck_requirements'],
        traits: (map['traits'] as String?)?.split(' '),
        restrictions: map['restrictions'],
        tags: map['tags'],
        uses: map['uses'],
        commitSkills: _commitSkills(map),
      );
    } else {
      return SimplifiedCard(
        code: map['code'],
        cost: map['cost'],
        name: map['name'],
        subname: map['subname'],
        faction: Faction.fromString(map['faction_code'])!,
        type: map['type_code'],
        subtype: Subtype.fromString(map['subtype_code']),
        slots: (map['slot'] as String?)?.split('. '),
        level: map['xp'],
        deckLimit: map['deck_limit'] ?? 1,
        exceptional: map['exceptional'] == 1,
        permanent: map['permanent'] == 1,
        myriad: map['myriad'] == 1,
        exile: map['exile'] == 1,
        taboo: Taboo.fromSimplifiedMap(map),
        deckOptions: map['deck_options'],
        deckRequirements: map['deck_requirements'],
        traits: (map['traits'] as String?)?.split(' '),
        restrictions: map['restrictions'],
        tags: map['tags'],
        uses: map['uses'],
        commitSkills: _commitSkills(map),
      );
    }
  }
}

class ArkhamCard extends SimplifiedCard {
  final String? text;
  final String? flavor;
  final String? backText;
  final String? backFlavor;
  final int? health, sanity;
  final int? enemyFight, enemyEvade;
  final int enemyDamage, enemyHorror;
  final int? victory;
  final bool isUnique;
  final List<String> customizationText;
  final String? _customizationChange;
  final List<CustomizationOption>? _customizationOptions;
  final List<String> additionalCards;
  final List<Printing>? printings;

  ArkhamCard({
    required super.code,
    required super.cost,
    required super.name,
    required super.subname,
    required super.faction,
    required super.type,
    required super.level,
    required super.deckLimit,
    super.exceptional,
    super.multiFactions,
    super.subtype,
    super.slots,

    this.text,
    this.flavor,
    super.traits,
    super.restrictions,
    this.health,
    this.sanity,
    this.enemyFight,
    this.enemyEvade,
    int? enemyDamage,
    int? enemyHorror,
    this.victory,
    this.isUnique = false,
    List<String>? customizationText,
    String? customizationChange,
    List<CustomizationOption>? customizationOptions,
    List<String>? additionalCards,
    super.commitSkills,
    this.printings,
    this.backText,
    this.backFlavor,
    super.taboo,
  }) : customizationText = customizationText ?? const [],
       _customizationChange = customizationChange,
       _customizationOptions = customizationOptions,
       additionalCards = additionalCards ?? const [],
       enemyDamage = enemyDamage ?? 0,
       enemyHorror = enemyHorror ?? 0;

  ///calling this constructor directly DOES NOT handle bonded cards
  factory ArkhamCard.fromMap(
    Map<String, dynamic> map, {
    List<Printing>? printings,
    List<String>? restrictedCards,
  }) {
    final simplified = SimplifiedCard.fromMap(map);

    final isUnique = (map['is_unique'] as int) == 1 ? true : false;
    final customizationText = (map['customization_text'] as String?)?.split(
      '\n',
    );

    return ArkhamCard(
      code: simplified.code,
      cost: simplified.cost,
      name: simplified.name,
      subname: simplified.subname,
      faction: simplified.faction,
      multiFactions: simplified.multiFactions,
      type: simplified.type,
      subtype: simplified.subtype,
      slots: simplified.slots,
      level: simplified.level,
      deckLimit: simplified.deckLimit,
      exceptional: simplified.exceptional,
      traits: simplified.traits,
      restrictions: simplified.restrictions,
      printings: printings,

      text: map['text'] as String?,
      health: map['health'] as int?,
      sanity: map['sanity'] as int?,
      enemyFight: map['enemy_fight'] as int?,
      enemyEvade: map['enemy_evade'] as int?,
      enemyDamage: map['enemy_damage'] as int?,
      enemyHorror: map['enemy_horror'] as int?,
      victory: map['victory'] as int?,
      flavor: map['flavor'] as String?,
      backText: map['back_text'] as String?,
      backFlavor: map['back_flavor'] as String?,
      isUnique: isUnique,
      customizationText: customizationText,
      customizationChange: map['customization_change'] as String?,
      customizationOptions: _parseCustomizationOptions(
        map['customization_options'] as String?,
      ),
      additionalCards: [...?restrictedCards],
      commitSkills: simplified.commitSkills,
      taboo: Taboo.fromFullMap(map),
    );
  }

  List<CustomizationOption>? get customizationOptions =>
      taboo?.customizationOptions ?? _customizationOptions;

  String customizedText(
    String text,
    Map<int, ({int xp, String? choice})> customizations,
  ) {
    final options = customizationOptions;
    final changes = (taboo?.customizationChange ?? _customizationChange)?.split(
      '\n',
    );
    if (options == null || changes == null) return text;

    final lines = text.split('\n');
    final inserts = <({int position, int index, String edit})>[];

    for (final (index, option) in options.indexed) {
      final customization = customizations[index];
      if (customization == null || customization.xp < option.xp) continue;

      final choice = customization.choice ?? '';
      // TODO: choose_card should append the chosen card names
      final edit = switch (option.choice) {
        'choose_skill' when choice.isNotEmpty => changes[index].replaceFirst(
          '_____',
          '[$choice]',
        ),
        'choose_trait' when choice.isNotEmpty => changes[index].replaceFirst(
          '_____',
          choice
              .split('^')
              .where((trait) => trait.isNotEmpty)
              .map((trait) => '[[$trait]]')
              .join(', '),
        ),
        _ => changes[index],
      };

      switch (option.textChange) {
        case 'append':
          lines.add(edit);
        case 'replace' when option.position < lines.length:
          lines[option.position] = edit;
        case 'insert':
          inserts.add((position: option.position, index: index, edit: edit));
      }
    }

    inserts.sort(
      (a, b) =>
          a.position != b.position
              ? b.position - a.position
              : b.index - a.index,
    );
    for (final insert in inserts) {
      lines.insert(min(insert.position + 1, lines.length), insert.edit);
    }

    return lines.join('\n');
  }

  static Future<ArkhamCard> fromDb(
    String code, {
    required TabooClause taboo,
  }) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.rawQuery(
      'SELECT card_details.*, ${taboo.detailColumns('card_details')} '
      'FROM card_details ${taboo.join('card_details')} '
      'WHERE card_details.code = ?',
      [...taboo.args, code],
    );

    final printings =
        rows.map((row) {
          final packCode = row['pack_code'] as String;
          final pack = Pack.fromCode(packCode);

          return Printing(
            pack: pack,
            position: row['position'] as int,
            quantity: row['quantity'] as int,
          );
        }).toList();

    final additionalCards = await db.query(
      'cards',
      distinct: true,
      columns: ['code'],
      where:
          "restrictions LIKE 'investigator:' || ? || '%' OR bonded_to LIKE ?",
      whereArgs: [code, rows.first['name']],
    );

    return ArkhamCard.fromMap(
      rows.first,
      printings: printings,
      restrictedCards:
          additionalCards.map((map) => map['code'] as String).toList(),
    );
  }
}

class Printing {
  final int position;
  final int quantity;
  final Pack pack;

  const Printing({
    required this.position,
    required this.quantity,
    required this.pack,
  });
}

enum Subtype {
  weakness('weakness', 'Weakness'),
  basicWeakness('basicweakness', 'Basic Weakness');

  const Subtype(this.name, this.label);

  final String name;
  final String label;

  static Subtype? fromString(String? value) =>
      Subtype.values.firstWhereOrNull((subtype) => subtype.name == value);
}

/// Binding a null list does nothing
class TabooClause {
  static const _printedColumns = [
    'deck_limit',
    'exceptional',
    'deck_options',
    'deck_requirements',
  ];

  static const _tabooColumns = [
    'code',
    'xp',
    'text',
    'replacement_text',
    'replacement_back_text',
    'customization_text',
    'customization_change',
    'customization_options',
    ..._printedColumns,
  ];

  static Map<String, String> _lists = const {};
  static String? _active;

  final String? list;

  const TabooClause(this.list);

  TabooClause.active() : list = _active;

  static const none = 'none';

  factory TabooClause.of(String? deckTaboo) => switch (deckTaboo) {
    null => TabooClause.active(),
    none => const TabooClause(null),
    final list => TabooClause(list),
  };

  static Map<String, String> get lists => _lists;

  static void initValues(List<Map<String, dynamic>> rows) {
    _lists = {
      for (final row in rows)
        row['code'] as String: row['date_start'] as String,
    };
    _active = _lists.keys.lastOrNull;
  }

  static void select(String? list) => _active = list;

  List<Object?> get args => [list];

  String join(String source, {String as = 'taboo_cards', String list = '?'}) =>
      'LEFT JOIN (SELECT taboo_list, '
      '${_tabooColumns.map((column) => '$column AS taboo_$column').join(', ')} '
      'FROM taboo_cards) AS $as '
      'ON $as.taboo_code = $source.code AND $as.taboo_list = $list';

  String value(String column, String source, {String as = 'taboo_cards'}) =>
      'IFNULL($as.taboo_$column, $source.printed_$column)';

  String resolve(
    String column,
    String source, {
    String as = 'taboo_cards',
    String? name,
  }) => '${value(column, source, as: as)} AS ${name ?? column}';

  String columns(String source, {String as = 'taboo_cards'}) =>
      '${_printedColumns.map((column) => resolve(column, source, as: as)).join(', ')}, '
      '$as.taboo_code AS "taboo.code", $as.taboo_xp AS "taboo.xp"';

  String detailColumns(String source, {String as = 'taboo_cards'}) =>
      '${columns(source, as: as)}, '
      '$as.taboo_text AS "taboo.text", '
      '$as.taboo_replacement_text AS "taboo.replacement_text", '
      '$as.taboo_replacement_back_text AS "taboo.replacement_back_text", '
      '$as.taboo_customization_text AS "taboo.customization_text", '
      '$as.taboo_customization_change AS "taboo.customization_change", '
      '$as.taboo_customization_options AS "taboo.customization_options"';
}

/// Only for when the UI needs both the pre-taboo and post-taboo values.
/// The other fields are overwritten in SimplifiedCard / ArkhamCard
class Taboo {
  final int? xp;
  final String? text;
  final String? replacementText;
  final String? replacementBackText;
  final List<String> customizationText;
  final String? customizationChange;
  final List<CustomizationOption>? customizationOptions;

  Taboo({
    required this.xp,
    this.text,
    this.replacementText,
    this.replacementBackText,
    List<String>? customizationText,
    this.customizationChange,
    this.customizationOptions,
  }) : customizationText = customizationText ?? const [];

  static Taboo? fromSimplifiedMap(Map<String, dynamic> map) {
    if (map['taboo.code'] == null) return null;

    return Taboo(xp: map['taboo.xp'] as int?);
  }

  static Taboo? fromFullMap(Map<String, dynamic> map) {
    if (map['taboo.code'] == null) return null;

    return Taboo(
      text: map['taboo.text'],
      xp: map['taboo.xp'] as int?,
      replacementText: map['taboo.replacement_text'],
      replacementBackText: map['taboo.replacement_back_text'],
      customizationText: (map['taboo.customization_text'] as String?)?.split(
        '\n',
      ),
      customizationChange: map['taboo.customization_change'],
      customizationOptions: _parseCustomizationOptions(
        map['taboo.customization_options'],
      ),
    );
  }
}

class CostLevelCircle extends StatelessWidget {
  final SimplifiedCard card;
  final bool onlyOutline;

  const CostLevelCircle({
    super.key,
    required this.card,
    this.onlyOutline = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final circleDiameter = constraints.maxHeight * 0.9;
        late final Widget composedIcon;

        if (card.type == 'investigator') {
          composedIcon = Transform.translate(
            offset: Offset(0, -constraints.maxHeight * 0.08),
            child: IconManager().getIcon(
              card.faction.name,
              // TODO: I don't like this being light but on dark neutral is impossible to see
              color: AppColors.factions[card.faction]!.light,
            ),
          );
        } else if (card.type == 'skill' ||
            card.type == 'event' ||
            card.type == 'asset') {
          composedIcon = Stack(
            alignment: Alignment.center,
            fit: StackFit.expand,
            children: [
              onlyOutline
                  ? IconManager().getIcon(
                    'inverted_level_${card.level ?? 'none'}',
                    color: Theme.of(context).colorScheme.onSurface,
                  )
                  : IconManager().getIcon(
                    'level_${card.level ?? 'none'}',
                    color: AppColors.factions[card.faction]!.light,
                  ),

              _buildInnerPart(context, circleDiameter, onlyOutline),
            ],
          );
        } else {
          composedIcon = IconManager().getIcon(
            'weakness',
            color:
                onlyOutline
                    ? Theme.of(context).colorScheme.onSurface
                    : AppColors.factions[card.faction]!.light,
          );
        }

        return SizedBox(
          height: circleDiameter,
          width: circleDiameter,
          child: composedIcon,
        );
      },
    );
  }

  Widget _buildInnerPart(
    BuildContext context,
    double circleDiameter,
    bool onlyOutline,
  ) {
    final color =
        onlyOutline
            ? Theme.of(context).colorScheme.onSurface
            : Theme.of(context).colorScheme.surface;

    if (card.type == 'skill') {
      return Container(
        padding: EdgeInsets.only(
          left: circleDiameter * 0.1,
          right: circleDiameter * 0.1,
          top: circleDiameter * 0.04,
          bottom: circleDiameter * 0.28,
        ),
        child: IconManager().getIcon(card.faction.name, color: color),
      );
    } else if (card.cost == -2) {
      return Padding(
        padding: EdgeInsets.only(
          right: 10.0,
          left: 10.0,
          top: 8.0,
          bottom: 13.5,
        ),
        child: IconManager().getIcon('x-fill', color: color),
      );
    }

    return Align(
      alignment: Alignment(0, -0.55),
      child: Text(
        card.cost?.toString() ?? '-',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: circleDiameter * 0.5,
          color: color,
          fontFamily: 'Cost',
        ),
      ),
    );
  }
}
