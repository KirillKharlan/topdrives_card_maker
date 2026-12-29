import 'package:flutter/material.dart';

import '../editor_controller.dart';
import 'section_card.dart';

/// The author's mark: the nick, a switch for this card, and whether new cards get it.
class WatermarkSection extends StatelessWidget {
  const WatermarkSection({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = c.project;
    final settings = c.store.settings;
    return SectionCard(
      title: 'Author watermark',
      children: [
        TextFormField(
          initialValue: p.watermark,
          maxLength: 24,
          decoration: const InputDecoration(labelText: 'Nick', border: OutlineInputBorder(), isDense: true),
          onChanged: (v) => c.update((x) => x.watermark = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show on this card'),
          value: p.watermarkOn,
          onChanged: (on) {
            c.update((x) {
              x.watermarkOn = on;
              if (on && x.watermark.isEmpty) x.watermark = settings.watermarkNick;
            });
            c.rebuildForm();
          },
        ),
        ListenableBuilder(
          listenable: settings,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('On for new cards'),
                subtitle: Text(settings.watermarkNick.isEmpty
                    ? 'Type a nick first'
                    : 'Saved nick: ${settings.watermarkNick}'),
                value: settings.watermarkByDefault,
                onChanged: (on) {
                  if (on && p.watermark.trim().isNotEmpty) settings.setWatermarkNick(p.watermark.trim());
                  if (!on || p.watermark.trim().isNotEmpty || settings.watermarkNick.isNotEmpty) {
                    settings.setWatermarkByDefault(on);
                  }
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.save),
                label: const Text('Save this nick'),
                onPressed: () {
                  final nick = p.watermark.trim();
                  if (nick.isNotEmpty) settings.setWatermarkNick(nick);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
