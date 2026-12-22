import 'package:flutter/material.dart';

import '../../photo_fill/cutout.dart';
import '../editor_controller.dart';

class Pop3dRow extends StatefulWidget {
  const Pop3dRow({super.key, required this.controller});

  final EditorController controller;

  @override
  State<Pop3dRow> createState() => _Pop3dRowState();
}

class _Pop3dRowState extends State<Pop3dRow> {
  bool _busy = false;

  Future<void> _set(bool on) async {
    final c = widget.controller;
    final photo = c.photoFile;
    if (photo == null) return;
    setState(() => _busy = true);
    try {
      if (on && !await cutoutFileFor(photo).exists()) await makeCutout(photo);
      c.update((p) => p.pop3d = on);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('3D failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    // A new photo has no cut-out yet, so the switch shows off until it is made.
    final photo = c.photoFile;
    final on = c.project.pop3d && photo != null && cutoutFileFor(photo).existsSync();
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('3D: car out of the frame'),
      subtitle: _busy ? const LinearProgressIndicator() : const Text('Move or zoom the photo up'),
      value: on,
      onChanged: _busy || photo == null || c.project.hasVideo ? null : _set,
    );
  }
}
