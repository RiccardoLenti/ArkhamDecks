import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/icon_manager.dart';
import 'package:arkham_decks/search_filters.dart';
import 'package:arkham_decks/search_filters_widgets.dart';
import 'package:arkham_decks/settings.dart';
import 'package:arkham_decks/theme.dart';
import 'package:flutter/material.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = Settings.instance;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: settings,
        builder:
            (context, _) => ListView(
              children: [
                _buildTabooTile(settings),
                SwitchListTile(
                  title: const Text('Show every card when building'),
                  subtitle: const Text(
                    'Cards the investigator cannot take are still reported',
                  ),
                  value: settings.relaxedPool,
                  onChanged: settings.setRelaxedPool,
                ),
                _buildCollectionTile(context, settings),
                SwitchListTile(
                  title: const Text('Show only owned cards'),
                  subtitle: const Text(
                    'Card lists and the random basic weakness follow the collection',
                  ),
                  value: settings.ownedOnly,
                  onChanged: settings.setOwnedOnly,
                ),
              ],
            ),
      ),
    );
  }

  Widget _buildCollectionTile(BuildContext context, Settings settings) {
    return ListTile(
      title: const Text('Collection'),
      subtitle: Text(
        settings.collection.isEmpty
            ? 'No packs'
            : '${settings.collection.length} packs',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _editCollection(context, settings),
    );
  }

  Future<void> _editCollection(BuildContext context, Settings settings) async {
    final packs = PackFilter();
    for (final pack in settings.collection.map(Pack.fromCode)) {
      packs.addPack(pack.cycle, pack);
    }

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CyclesSelectorScreen(filter: packs)),
    );
    await settings.setCollection(packs.packCodes);
    packs.dispose();
  }

  Widget _buildTabooTile(Settings settings) {
    return ListTile(
      leading: IconManager().getIcon('taboo', color: AppColors.taboo),
      title: const Text('Taboo list'),
      trailing: DropdownButton<String>(
        value: settings.taboo,
        onChanged: (taboo) => settings.setTaboo(taboo!),
        items: [
          const DropdownMenuItem(
            value: Settings.latestTaboo,
            child: Text('Latest'),
          ),
          const DropdownMenuItem(value: Settings.noTaboo, child: Text('None')),
          for (final MapEntry(key: code, value: date)
              in TabooClause.lists.entries.toList().reversed)
            DropdownMenuItem(value: code, child: Text('$code ($date)')),
        ],
      ),
    );
  }
}
