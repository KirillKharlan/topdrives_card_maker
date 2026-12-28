import 'package:flutter/material.dart';

import '../../data/models/card_project.dart';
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
      title: const Text('Stat names'),
      childrenPadding: const EdgeInsets.only(top: 8),
      children: [
        field('Name of the first stat', p.speedLabel, (v) => c.update((x) => x.speedLabel = v)),
        field('Name of the second stat', p.accelLabel, (v) => c.update((x) => x.accelLabel = v)),
        field('Name of the third stat', p.handlingLabel, (v) => c.update((x) => x.handlingLabel = v)),
        field('Word after the tyre', p.bottomText, (v) => c.update((x) => x.bottomText = v)),
        field('Name under the drive', p.driveLabel, (v) => c.update((x) => x.driveLabel = v)),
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
                      // old sets kept '' for "as printed"
                      String or(String s, String standard) => s.isEmpty ? standard : s;
                      x.speedLabel = or(set[0], CardProject.speedLabelDefault);
                      x.accelLabel = or(set[1], CardProject.accelLabelDefault);
                      x.handlingLabel = or(set[2], CardProject.handlingLabelDefault);
                      x.bottomText = or(set[3], CardProject.bottomTextDefault);
                      x.driveLabel = or(set[4], CardProject.driveLabelDefault);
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
