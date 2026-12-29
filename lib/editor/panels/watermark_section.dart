import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/models/card_project.dart';
import '../../data/tag_images.dart';
import '../editor_controller.dart';
import 'section_card.dart';

/// The author's mark: the nick, a switch for this card, and whether new cards get it.
class WatermarkSection extends StatelessWidget {
  const WatermarkSection({super.key, required this.controller});

  final EditorController controller;

  /// A picture from the gallery, stored small as PNG next to the tag pictures.
  Future<void> _pick(BuildContext context) async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    try {
      final codec = await ui.instantiateImageCodec(await file.readAsBytes(),
          targetWidth: 256, allowUpscaling: false);
      final image = (await codec.getNextFrame()).image;
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      codec.dispose();
      final name = await TagImages.add(png!.buffer.asUint8List());
      controller.update((x) => x.watermarkLogo = name);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cannot use this picture: $e')));
      }
    }
  }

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
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: '', label: Text('TD')),
            ButtonSegment(value: 'own', label: Text('My picture')),
            ButtonSegment(value: CardProject.noWatermarkLogo, label: Text('None')),
          ],
          selected: {
            p.watermarkLogo.isEmpty || p.watermarkLogo == CardProject.noWatermarkLogo ? p.watermarkLogo : 'own'
          },
          onSelectionChanged: (v) {
            if (v.first == 'own') {
              _pick(context);
            } else {
              c.update((x) => x.watermarkLogo = v.first);
            }
          },
        ),
        if (p.watermarkLogo.isNotEmpty && p.watermarkLogo != CardProject.noWatermarkLogo)
          TextButton(onPressed: () => _pick(context), child: const Text('Choose another picture')),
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
                  if (on && p.watermark.trim().isNotEmpty) {
                    settings.setWatermarkNick(p.watermark.trim());
                    settings.setWatermarkLogo(p.watermarkLogo);
                  }
                  if (!on || p.watermark.trim().isNotEmpty || settings.watermarkNick.isNotEmpty) {
                    settings.setWatermarkByDefault(on);
                  }
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.save),
                label: const Text('Save nick and logo'),
                onPressed: () {
                  final nick = p.watermark.trim();
                  if (nick.isNotEmpty) settings.setWatermarkNick(nick);
                  settings.setWatermarkLogo(p.watermarkLogo);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
