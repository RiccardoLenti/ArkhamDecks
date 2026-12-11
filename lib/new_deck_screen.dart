import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/card_detail_screen.dart';
import 'package:arkham_decks/card_view.dart';
import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/icon_manager.dart';
import 'package:arkham_decks/new_deck_setup_screen.dart';
import 'package:arkham_decks/settings.dart';
import 'package:arkham_decks/theme.dart';
import 'package:flutter/material.dart';

class NewDeckScreen extends StatefulWidget {
  const NewDeckScreen({super.key});

  @override
  State<NewDeckScreen> createState() => _NewDeckScreenState();
}

class _NewDeckScreenState extends State<NewDeckScreen> {
  Map<Cycle, List<SimplifiedCard>>? _investigatorMap;
  final Map<String, String> _searchNames = {};
  final TextEditingController _searchController = TextEditingController();
  String _searchText = '';

  @override
  void initState() {
    super.initState();
    _loadInvestigators();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInvestigators() async {
    final Map<Cycle, List<SimplifiedCard>> res = {};

    final db = await DatabaseHelper.instance.db;

    final owned = Settings.instance.ownedPacks;

    for (final cycle in Cycle.values) {
      final packs =
          cycle.packs
              .map((pack) => pack.code)
              .where((code) => owned.isEmpty || owned.contains(code))
              .toList();
      if (packs.isEmpty) {
        res[cycle] = const [];
        continue;
      }

      final List<String> placeholders = List.filled(packs.length, '?');

      final taboo = TabooClause.active();
      final maps = await db.rawQuery(
        '''
        SELECT card_details.*, ${taboo.columns('card_details')}
        FROM card_details ${taboo.join('card_details')}
        WHERE type_code = ? AND alternate_of IS NULL AND pack_code in (${placeholders.join(', ')})
        AND bonded_to IS NULL GROUP BY card_details.code ORDER BY card_details.code''',
        [...taboo.args, 'investigator', ...packs],
      );

      res[cycle] = maps.map((map) => SimplifiedCard.fromMap(map)).toList();
      for (final map in maps) {
        _searchNames[map['code'] as String] = map['search_name'] as String;
      }
    }

    setState(() {
      _investigatorMap = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('New Deck')),
      body:
          _investigatorMap == null
              ? Center(child: CircularProgressIndicator())
              : Column(
                children: [
                  Container(
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: CustomSearchBar(
                        controller: _searchController,
                        onChanged:
                            (text) => setState(
                              () => _searchText = text.trim().toLowerCase(),
                            ),
                        clear: () {
                          _searchController.clear();
                          setState(() => _searchText = '');
                        },
                      ),
                    ),
                  ),
                  Expanded(child: _buildResults()),
                ],
              ),
    );
  }

  Widget _buildResults() {
    final results = [
      for (final cycle in Cycle.values) ..._buildInvestigatorsList(cycle),
    ];

    if (results.isEmpty) {
      return Center(
        child: Text(
          'No investigators found',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      );
    }

    return SingleChildScrollView(child: Column(children: results));
  }

  List<SimplifiedCard> _filtered(Cycle cycle) {
    final investigators = _investigatorMap![cycle]!;
    if (_searchText.isEmpty) return investigators;

    return investigators
        .where((i) => _searchNames[i.code]!.contains(_searchText))
        .toList();
  }

  List<Widget> _buildInvestigatorsList(Cycle cycle) {
    final investigators = _filtered(cycle);

    if (investigators.isEmpty) {
      return const [];
    }

    return [
      DividerWithText(text: cycle.name),
      ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        itemCount: investigators.length,
        itemBuilder: (context, index) {
          final investigator = investigators[index];
          final colorScheme = Theme.of(context).colorScheme;
          final faction = AppColors.factions[investigator.faction]!;

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
            child: Material(
              color: colorScheme.surfaceContainerLow,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8.0),
                side: BorderSide(color: colorScheme.outline),
              ),
              child: ListTile(
                leading: InvestigatorThumb(
                  code: investigator.code,
                  faction: investigator.faction,
                  light: true,
                ),
                titleAlignment: ListTileTitleAlignment.center,
                horizontalTitleGap: 12.0,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10.0),
                title: Text(
                  investigator.name,
                  style: Theme.of(context).listTileTheme.titleTextStyle!
                      .copyWith(color: faction.light),
                ),
                subtitle: Text(investigator.subname!),
                trailing: IconManager().getIcon(
                  investigator.faction.name,
                  color: faction.light,
                  size: 30,
                ),
                onTap: () => _openDeckSetup(investigator),
              ),
            ),
          );
        },
      ),
    ];
  }

  Future<void> _openDeckSetup(SimplifiedCard investigator) async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => NewDeckSetupScreen(investigator: investigator),
      ),
    );

    if (created == true && mounted) Navigator.pop(context);
  }
}
