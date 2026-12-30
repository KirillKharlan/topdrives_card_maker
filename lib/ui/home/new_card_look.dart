import 'package:flutter/material.dart';

import '../../data/repositories/app_store.dart';

/// What every new card starts with: template, tag look and flag look.
Future<void> showNewCardLook(BuildContext context, AppStore store) {
  final settings = store.settings;
  return showDialog<void>(
    context: context,
    builder: (dialog) => ListenableBuilder(
      listenable: settings,
      builder: (_, __) => AlertDialog(
        title: const Text('New card look'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Template'),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in store.templates.values)
                    ChoiceChip(
                      label: Text(t.name),
                      selected: (settings.defaultTemplate.isEmpty ? 'standard' : settings.defaultTemplate) == t.id,
                      onSelected: (_) => settings.setDefaultLook(template: t.id),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tags with a side stripe'),
                value: settings.defaultStripeTags,
                onChanged: (v) => settings.setDefaultLook(stripeTags: v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show the flag'),
                value: settings.defaultShowFlag,
                onChanged: (v) => settings.setDefaultLook(showFlag: v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Waving flag'),
                value: settings.defaultFlagWavy,
                onChanged: settings.defaultShowFlag ? (v) => settings.setDefaultLook(flagWavy: v) : null,
              ),
              Text('Flag darkening: ${(settings.defaultFlagDarken * 100).round()}%'),
              Slider(
                max: 0.8,
                value: settings.defaultFlagDarken,
                onChanged: settings.defaultShowFlag ? (v) => settings.setDefaultLook(flagDarken: v) : null,
              ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Done'))],
      ),
    ),
  );
}
