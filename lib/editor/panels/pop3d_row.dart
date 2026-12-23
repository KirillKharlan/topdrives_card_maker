import 'package:flutter/material.dart';

import '../../photo_fill/cutout.dart';
import '../../photo_fill/isnet_model.dart';
import '../editor_controller.dart';
import 'cutout_editor.dart';

class Pop3dRow extends StatefulWidget {
  const Pop3dRow({super.key, required this.controller});

  final EditorController controller;

  @override
  State<Pop3dRow> createState() => _Pop3dRowState();
}

class _Pop3dRowState extends State<Pop3dRow> {
  bool _busy = false;
  bool _better = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    IsnetModel.fileIfReady().then((file) {
      if (mounted) setState(() => _better = file != null);
    });
  }

  Future<void> _download() async {
    setState(() => _progress = 0);
    try {
      await IsnetModel.download((f) {
        if (mounted) setState(() => _progress = f);
      });
      if (!mounted) return;
      setState(() => _better = true);
      await _set(true, redo: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _set(bool on, {bool redo = false}) async {
    final c = widget.controller;
    final photo = c.photoFile;
    if (photo == null) return;
    setState(() => _busy = true);
    try {
      if (on && (redo || !cutoutFileFor(photo).existsSync())) {
        await makeCutout(photo);
        await FileImage(cutoutFileFor(photo)).evict();
      }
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
    final toggle = SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('3D: car out of the frame'),
      subtitle: _busy ? const LinearProgressIndicator() : const Text('Move or zoom the photo up'),
      value: on,
      onChanged: _busy || photo == null || c.project.hasVideo ? null : _set,
    );
    final Widget model = _better
        ? const Text('Cut-out model: IS-Net')
        : _progress != null
            ? LinearProgressIndicator(value: _progress)
            : TextButton(
                onPressed: _busy || photo == null ? null : _download,
                child: const Text('Download the better model (170 MB)'),
              );
    if (!on) return Column(children: [toggle, model]);
    // What the network cut out, on magenta: shows at once whether the mask is good.
    final cut = cutoutFileFor(photo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        toggle,
        model,
        ColoredBox(
          color: const Color(0xFFFF00FF),
          child: Image.file(cut, key: ValueKey(cut.lastModifiedSync()), height: 160, errorBuilder: (_, e, __) => Text('Cut-out error: $e')),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.brush),
              label: const Text('Fix the cut-out'),
              onPressed: _busy
                  ? null
                  : () async {
                      await Navigator.push(context,
                          MaterialPageRoute<void>(builder: (_) => CutoutEditor(photo: photo)));
                      if (!mounted) return;
                      setState(() {});
                      c.update((p) => p.pop3d = true);
                    },
            ),
            TextButton(
              onPressed: _busy ? null : () => _set(true, redo: true),
              child: const Text('Redo (drops your edits)'),
            ),
          ],
        ),
      ],
    );
  }
}
