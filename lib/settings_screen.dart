import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/settings.dart';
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
              ],
            ),
      ),
    );
  }

  Widget _buildTabooTile(Settings settings) {
    return ListTile(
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
