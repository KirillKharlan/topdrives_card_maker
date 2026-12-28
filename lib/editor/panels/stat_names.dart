import 'package:flutter/material.dart';

import '../editor_controller.dart';

/// Own names for the stats and own bottom line, with saved sets of them.
class StatNames extends StatelessWidget {
  const StatNames({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = c.project;
    Widget field(String label, String value, ValueChanged<String> onChanged) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          // A bucket of its own: the text inside must not read the tile's "expanded" flag
          // as its scroll position.
          child: PageStorage(
            bucket: PageStorageBucket(),
            child: TextFormField(
              initialValue: value,
              decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
              onChanged: onChanged,
            ),
          ),
        );
    return ExpansionTile(
      // Its own storage slot: otherwise it reads the form's scroll offset as "expanded".
      key: const PageStorageKey('stat-names'),
      tilePadding: EdgeInsets.zero,
      title: const Text('Custom stat names'),
      childrenPadding: const EdgeInsets.only(top: 8),
      children: [
        field('Instead of TOP SPEED', p.speedLabel, (v) => c.update((x) => x.speedLabel = v)),
        field('Instead of 0-60MPH', p.accelLabel, (v) => c.update((x) => x.accelLabel = v)),
        field('Instead of HANDLING', p.handlingLabel, (v) => c.update((x) => x.handlingLabel = v)),
        field('Instead of the word Tyres', p.bottomText, (v) => c.update((x) => x.bottomText = v)),
        field('Instead of DRIVE', p.driveLabel, (v) => c.update((x) => x.driveLabel = v)),
        field('Value instead of RWD', p.driveValue, (v) => c.update((x) => x.driveValue = v)),
        ListenableBuilder(
          listenable: c.store.settings,
          builder: (context, _) => Wrap(
            spacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.save, size: 18),
                label: const Text('Save this set'),
                onPressed: () => c.store.settings
                    .addLabelSet([p.speedLabel, p.accelLabel, p.handlingLabel, p.bottomText, p.driveLabel]),
              ),
              for (final set in c.store.settings.labelSets)
                InputChip(
                  label: Text(set.where((s) => s.isNotEmpty).join(' / ')),
                  onPressed: () {
                    c.update((x) {
                      x.speedLabel = set[0];
                      x.accelLabel = set[1];
                      x.handlingLabel = set[2];
                      x.bottomText = set[3];
                      x.driveLabel = set[4];
                    });
                    c.rebuildForm();
                  },
                  onDeleted: () => c.store.settings.removeLabelSet(set),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
