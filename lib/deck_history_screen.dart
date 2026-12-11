import 'package:arkham_decks/deck.dart';
import 'package:flutter/material.dart';

class DeckHistoryScreen extends StatefulWidget {
  final Deck deck;

  const DeckHistoryScreen({super.key, required this.deck});

  @override
  State<DeckHistoryScreen> createState() => _DeckHistoryScreenState();
}

class _DeckHistoryScreenState extends State<DeckHistoryScreen> {
  late final Future<List<DeckVersion>> _versions = widget.deck.history();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(
            tooltip: 'Undo the last upgrade',
            icon: const Icon(Icons.undo),
            onPressed: () => _undoUpgrade(context),
          ),
        ],
      ),
      body: FutureBuilder(
        future: _versions,
        builder: (context, snapshot) {
          final versions = snapshot.data;
          if (versions == null) {
            return const Center(child: CircularProgressIndicator());
          }

          return ListView.separated(
            itemCount: versions.length,
            separatorBuilder: (_, _) => const Divider(height: 0.0),
            itemBuilder:
                (context, index) => _buildVersion(context, versions, index),
          );
        },
      ),
    );
  }

  Widget _buildVersion(
    BuildContext context,
    List<DeckVersion> versions,
    int index,
  ) {
    final version = versions[index];
    final previous = versions.elementAtOrNull(index + 1);

    return ListTile(
      title: Text(
        previous == null
            ? 'Initial deck'
            : 'Upgrade ${versions.length - index - 1}',
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${version.xpSpent} of ${version.xpAvailable} XP spent'),
          if (previous != null) ..._buildChanges(context, version, previous),
        ],
      ),
    );
  }

  List<Widget> _buildChanges(
    BuildContext context,
    DeckVersion version,
    DeckVersion previous,
  ) {
    final colors = Theme.of(context).colorScheme;

    return version
        .changesFrom(previous)
        .map(
          (entry) => Text(
            '${entry.change > 0 ? '+' : ''}${entry.change} ${entry.name}'
            '${(entry.level ?? 0) > 0 ? ' (${entry.level})' : ''}',
            style: TextStyle(
              color: entry.change > 0 ? colors.primary : colors.error,
            ),
          ),
        )
        .toList();
  }

  Future<void> _undoUpgrade(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(
              'Undo the last upgrade?',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            content: const Text(
              'The latest version and every change made in it are deleted.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Undo'),
              ),
            ],
          ),
    );
    if (confirmed != true) return;

    await widget.deck.undoUpgrade();
    if (context.mounted) Navigator.pop(context, true);
  }
}
