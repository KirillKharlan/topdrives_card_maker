import 'package:flutter/material.dart';

import '../../data/iso_countries.dart';
import '../../data/models/showrum_data.dart';
import '../../ui/showrum/showrum_flow.dart';
import '../editor_controller.dart';

/// What the ShowRUm game needs besides the card and its Physics block: body style, braking time, size,
/// and a few choices (country, tyres, tier, picture). Closed by default. The rest of the car (brand, model,
/// year, drive, RQ, speed, 0-60, power, torque, mass, handling ...) is taken from the card and Physics.
class ShowrumSection extends StatelessWidget {
  const ShowrumSection({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = c.project;
    final sr = p.showrum;

    InputDecoration deco(String label, {String? help}) => InputDecoration(
          labelText: label,
          helperText: help,
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
          isDense: true,
        );

    Widget text(String key, String label, {String? help}) => TextFormField(
          key: ValueKey('${p.id}-sr-$key'),
          initialValue: sr[key],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: deco(label, help: help),
          onChanged: (v) => c.update((x) => x.showrum.set(key, v)),
        );

    // A list to pick from; a stored value that is not in it is added, so nothing is lost.
    Widget dropdown(String key, String label, Map<String, String> options, String emptyLabel) {
      final current = sr[key];
      final entries = <String, String>{
        '': emptyLabel,
        ...options,
        if (current.isNotEmpty && !options.containsKey(current)) current: current,
      };
      return DropdownButtonFormField<String>(
        key: ValueKey('${p.id}-sr-$key-$current'),
        initialValue: current,
        isExpanded: true,
        decoration: deco(label),
        items: [
          for (final e in entries.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => c.update((x) => x.showrum.set(key, v ?? '')),
      );
    }

    Widget row(Widget a, Widget b) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)],
          ),
        );

    final id = sr['externalId'];
    final name = '${p.brand} ${p.model}'.trim();
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        // Not a PageStorageKey (the text fields inside would fail, see PhysicsSection).
        key: const ValueKey('showrum-section'),
        title: Text('ShowRUm export', style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(
          sr['bodyStyle'].isEmpty ? 'Body style is not set yet' : 'ZIP for the ShowRUm game',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'The game takes brand, model, year, drive, RQ, top speed, 0-60, weight and the Physics numbers '
            '(power, torque, mass, handling, accel points, clearance) from this card. Fill in what the card '
            'does not have. The Check button shows what is still missing.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          row(
            dropdown('bodyStyle', 'Body style', ShowrumData.bodyStyles, 'Not set'),
            dropdown(
              'country',
              'Country',
              {for (final code in ShowrumData.countries) code: '$code · ${IsoCountries.nameOf(code) ?? code}'},
              p.country.isEmpty ? 'Same as the card' : 'Same as the card (${p.country})',
            ),
          ),
          row(
            dropdown('tyres', 'Tyres', {for (final t in ShowrumData.tyres) t: t}, 'Same as Physics'),
            dropdown('tier', 'Tier', ShowrumData.tiers, 'From the class'),
          ),
          row(
            dropdown(
              'photoMode',
              'Picture',
              {'template': 'Card picture (beta template)', 'photo': 'Original photo'},
              'Automatic',
            ),
            text('brakingSeconds', 'Braking 60 to 0 mph (s)', help: 'seconds'),
          ),
          row(
            text('lengthMm', 'Length (mm)'),
            text('widthMm', 'Width (mm)'),
          ),
          Text(
            id.isEmpty ? 'Id for the game: made on the first export.' : 'Id for the game: $id',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => exportForShowrum(context, c.store, [p], name: name, checkOnly: true),
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Check'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => exportForShowrum(context, c.store, [p], name: name),
                icon: const Icon(Icons.folder_zip_outlined),
                label: const Text('Export ZIP'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
