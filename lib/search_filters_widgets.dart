import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/cards_screen.dart';
import 'package:arkham_decks/database.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/factions.dart';
import 'package:arkham_decks/icon_manager.dart';
import 'package:arkham_decks/search_filters.dart';
import 'package:arkham_decks/theme.dart';
import 'package:flutter/material.dart';

class FilterBox extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool isActive;
  final Widget child;
  final Function clear;

  const FilterBox({
    super.key,
    required this.title,
    this.subtitle,
    required this.isActive,
    required this.child,
    required this.clear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const SizedBox(width: 4),
                  isActive
                      ? Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          shape: BoxShape.circle,
                        ),
                      )
                      : const SizedBox(width: 6),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: Theme.of(
                      context,
                    ).textTheme.headlineMedium!.copyWith(fontSize: 18),
                  ),
                  if (subtitle != null)
                    Text(
                      ' :  $subtitle',
                      style: Theme.of(
                        context,
                      ).textTheme.headlineMedium!.copyWith(fontSize: 18),
                    ),
                ],
              ),
              Row(
                children: [
                  IconButton(icon: Icon(Icons.clear), onPressed: () => clear()),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class FactionFilterWidget extends StatelessWidget {
  final FactionFilter filter;

  const FactionFilterWidget({super.key, required this.filter});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: filter,
      builder: (context, _) {
        return FilterBox(
          title: 'Faction',
          isActive: filter.isActive,
          clear: filter.clear,
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton(
              multiSelectionEnabled: true,
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              segments: [
                ...Faction.valuesWithoutMulti().map((faction) {
                  return ButtonSegment<Faction>(
                    value: faction,
                    icon:
                        filter.selected.contains(faction)
                            ? IconManager().getIcon(
                              faction.name,
                              color: AppColors.factions[faction]!.light,
                              size: 36,
                            )
                            : IconManager().getIcon(
                              faction.name,
                              size: 36,
                              color: Colors.white70,
                            ),
                  );
                }),
              ],
              selected: filter.selected,
              onSelectionChanged:
                  (Set<Faction> newSelection) =>
                      filter.setActives(newSelection),
            ),
          ),
        );
      },
    );
  }
}

class TypeFilterWidget extends StatelessWidget {
  final TypeFilter filter;

  const TypeFilterWidget({super.key, required this.filter});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: filter,
      builder: (context, _) {
        return FilterBox(
          title: 'Type',
          isActive: filter.isActive,
          clear: filter.clear,
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton(
              multiSelectionEnabled: true,
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              segments: [
                ...Type.values.map((type) {
                  return ButtonSegment<Type>(
                    value: type,
                    label: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4.0),
                      child: Text(
                        '${type.name[0].toUpperCase()}${type.name.substring(1)}',
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium!.copyWith(fontSize: 14.0),
                        maxLines: 1,
                      ),
                    ),
                  );
                }),
              ],
              selected: filter.selected,
              onSelectionChanged:
                  (Set<Type> newSelection) => filter.setActives(newSelection),
            ),
          ),
        );
      },
    );
  }
}

class WeaknessFilterWidget extends StatelessWidget {
  final WeaknessFilter filter;

  const WeaknessFilterWidget({super.key, required this.filter});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: filter,
      builder: (context, _) {
        return FilterBox(
          title: 'Weakness',
          isActive: filter.isActive,
          clear: filter.clear,
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton(
              multiSelectionEnabled: true,
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              segments: [
                ...Subtype.values.map((subtype) {
                  return ButtonSegment<Subtype>(
                    value: subtype,
                    label: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4.0),
                      child: Text(
                        subtype.label,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium!.copyWith(fontSize: 14.0),
                        maxLines: 1,
                      ),
                    ),
                  );
                }),
              ],
              selected: filter.selected,
              onSelectionChanged:
                  (Set<Subtype> newSelection) =>
                      filter.setActives(newSelection),
            ),
          ),
        );
      },
    );
  }
}

class LevelFilterWidget extends StatelessWidget {
  final LevelFilter filter;

  const LevelFilterWidget({super.key, required this.filter});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: filter,
      builder: (context, _) {
        return FilterBox(
          title: 'Level',
          subtitle: !filter.isActive ? null : '${filter.min} - ${filter.max}',
          isActive: filter.isActive,
          clear: filter.clear,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 22.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    FilledButton.tonal(
                      onPressed:
                          () => filter.updateValues(RangeValues(0.0, 0.0)),
                      child: Text('0'),
                    ),
                    FilledButton.tonal(
                      onPressed:
                          () => filter.updateValues(RangeValues(1.0, 5.0)),
                      child: Text('1 - 5'),
                    ),
                  ],
                ),
              ),
              RangeSlider(
                values: RangeValues(
                  filter.min.toDouble(),
                  filter.max.toDouble(),
                ),
                divisions: 5,
                min: 0.0,
                max: 5.0,
                onChanged: (values) => filter.updateValues(values),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CostFilterWidget extends StatelessWidget {
  final CostFilter filter;

  const CostFilterWidget({super.key, required this.filter});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: filter,
      builder: (context, _) {
        return FilterBox(
          title: 'Cost',
          subtitle: !filter.isActive ? null : '${filter.min} - ${filter.max}',
          isActive: filter.isActive,
          clear: filter.clear,
          child: RangeSlider(
            values: RangeValues(filter.min.toDouble(), filter.max.toDouble()),
            divisions: 20,
            min: 0.0,
            max: 20.0,
            onChanged: (values) => filter.updateValues(values),
          ),
        );
      },
    );
  }
}

class TraitFilterWidget extends StatelessWidget {
  final TraitFilter filter;

  const TraitFilterWidget({super.key, required this.filter});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: filter,
      builder: (context, _) {
        return FilterBox(
          title: 'Traits',
          isActive: filter.isActive,
          clear: filter.clear,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(width: 12.0),
              Expanded(
                child: Wrap(
                  children: [
                    Text(
                      filter.traits.isEmpty ? 'None' : filter.traits.join(', '),
                      softWrap: true,
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.arrow_right_alt),
                onPressed:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TraitsSelectorScreen(filter: filter),
                      ),
                    ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class TraitsSelectorScreen extends StatefulWidget {
  final TraitFilter filter;
  const TraitsSelectorScreen({super.key, required this.filter});

  @override
  State<TraitsSelectorScreen> createState() => _TraitsSelectorScreenState();
}

class _TraitsSelectorScreenState extends State<TraitsSelectorScreen> {
  final _searchController = TextEditingController();
  String _searchText = '';
  final traitsList = DatabaseHelper.instance.traitsSet.toList()..sort();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchText = '');
  }

  @override
  Widget build(BuildContext context) {
    final filtered =
        _searchText.isEmpty
            ? traitsList
            : traitsList
                .where(
                  (t) => t.toLowerCase().contains(_searchText.toLowerCase()),
                )
                .toList();

    return Scaffold(
      appBar: AppBar(title: Text('Traits')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: CustomSearchBar(
              controller: _searchController,
              onChanged: (text) => setState(() => _searchText = text.trim()),
              clear: _clearSearch,
            ),
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: widget.filter,
              builder: (context, _) {
                return ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => Divider(height: 0.0),
                  itemBuilder: (context, index) {
                    final trait = filtered[index];
                    final checked = widget.filter.contains(trait);

                    return CheckboxListTile(
                      title: Text(trait),
                      visualDensity: VisualDensity(
                        horizontal: 0.0,
                        vertical: -2.5,
                      ),
                      value: checked,
                      onChanged: (bool? value) {
                        if (value == true) {
                          widget.filter.addTrait(trait);
                        } else {
                          widget.filter.removeTrait(trait);
                        }
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class PackFilterWidget extends StatelessWidget {
  final PackFilter filter;

  const PackFilterWidget({super.key, required this.filter});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: filter,
      builder: (context, _) {
        return FilterBox(
          title: 'Pack',
          isActive: filter.isActive,
          clear: filter.clear,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(width: 12.0),
              Expanded(
                child: Wrap(
                  children: [
                    Text(
                      filter.isEmpty ? 'None' : filter.selectedText(),
                      softWrap: true,
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.arrow_right_alt),
                onPressed:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CyclesSelectorScreen(filter: filter),
                      ),
                    ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CyclesSelectorScreen extends StatefulWidget {
  final PackFilter filter;
  final String title;
  final ValueNotifier<bool>? everyCard;

  const CyclesSelectorScreen({
    super.key,
    required this.filter,
    this.title = 'Cycles',
    this.everyCard,
  });

  @override
  State<CyclesSelectorScreen> createState() => _CyclesSelectorScreenState();
}

class _CyclesSelectorScreenState extends State<CyclesSelectorScreen> {
  late final List<Cycle> _cycles;

  @override
  void initState() {
    super.initState();
    _cycles = Cycle.values;
  }

  @override
  Widget build(BuildContext context) {
    final everyCard = widget.everyCard;

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          widget.filter,
          if (everyCard != null) everyCard,
        ]),
        builder: (context, _) {
          final locked = everyCard?.value ?? false;

          return Column(
            children: [
              if (everyCard != null) ...[
                SwitchListTile(
                  title: const Text('Display every card'),
                  subtitle: const Text(
                    'Off: card lists and the random basic weakness follow the collection',
                  ),
                  value: everyCard.value,
                  onChanged: (value) => everyCard.value = value,
                ),
                const Divider(height: 0.0, thickness: 4.0),
              ],
              Expanded(
                child: ListView.separated(
                  itemCount: _cycles.length,
                  separatorBuilder: (_, _) => const Divider(height: 0.0),
                  itemBuilder:
                      (context, index) => _buildCycle(_cycles[index], locked),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCycle(Cycle cycle, bool locked) => ListTile(
    leading: _PackIcon(cycle.icon),
    title: Text(cycle.name),
    visualDensity: const VisualDensity(horizontal: 0.0, vertical: -2.5),
    onTap: () => _showCards(context, cycle.name, cycle.packs),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          value: widget.filter.contains(cycle),
          tristate: true,
          onChanged:
              locked
                  ? null
                  : (value) =>
                      value == true
                          ? widget.filter.addCycle(cycle)
                          : widget.filter.removeCycle(cycle),
        ),
        cycle.packs.length <= 1
            ? const SizedBox(width: 48.0)
            : IconButton(
              icon: const Icon(Icons.arrow_right_alt),
              onPressed:
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder:
                          (_) => PacksSelectorScreen(
                            filter: widget.filter,
                            cycle: cycle,
                            everyCard: widget.everyCard,
                          ),
                    ),
                  ),
            ),
      ],
    ),
  );
}

class PacksSelectorScreen extends StatelessWidget {
  final PackFilter filter;
  final Cycle cycle;
  final ValueNotifier<bool>? everyCard;

  const PacksSelectorScreen({
    super.key,
    required this.filter,
    required this.cycle,
    this.everyCard,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${cycle.name} Packs')),
      body: ListenableBuilder(
        listenable: filter,
        builder: (context, _) {
          final locked = everyCard?.value ?? false;

          return ListView.separated(
            itemCount: cycle.packs.length,
            separatorBuilder: (_, _) => const Divider(height: 0),
            itemBuilder: (context, index) {
              final pack = cycle.packs[index];

              return ListTile(
                leading: _PackIcon(pack.icon),
                title: Text(pack.name),
                visualDensity: const VisualDensity(
                  horizontal: 0.0,
                  vertical: -2.5,
                ),
                onTap: () => _showCards(context, pack.name, [pack]),
                trailing: Checkbox(
                  value: filter.containsPack(cycle, pack),
                  onChanged:
                      locked
                          ? null
                          : (value) =>
                              value == true
                                  ? filter.addPack(cycle, pack)
                                  : filter.removePack(cycle, pack),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

void _showCards(BuildContext context, String title, List<Pack> packs) =>
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PackCardsScreen(title: title, packs: packs),
      ),
    );

class _PackIcon extends StatelessWidget {
  final String name;

  const _PackIcon(this.name);

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 28.0,
    child: IconManager().getIcon(
      name,
      size: 28.0,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );
}
