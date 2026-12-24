import 'package:flutter/material.dart';

import '../../data/repositories/settings_repository.dart';
import '../../photo_fill/sd_model.dart';

/// Turns the Stable Diffusion fill on or off; the first time it downloads the model.
Future<void> toggleSdFill(BuildContext context, SettingsRepository settings) async {
  if (settings.sdFill) return settings.setSdFill(false);
  if (await SdModel.isReady()) return settings.setSdFill(true);
  if (!context.mounted) return;
  final progress = ValueNotifier<double?>(null);
  var started = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => ValueListenableBuilder<double?>(
      valueListenable: progress,
      builder: (_, value, __) => AlertDialog(
        title: const Text('Stable Diffusion fill'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Downloads about 1.4 GB once. Filling takes minutes and needs several GB of free memory. '
                'Keep the app open.'),
            if (value != null) ...[const SizedBox(height: 12), LinearProgressIndicator(value: value)],
          ],
        ),
        actions: value != null
            ? null
            : [
                TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
                FilledButton(
                  onPressed: () async {
                    if (started) return;
                    started = true;
                    progress.value = 0;
                    try {
                      await SdModel.download((f) => progress.value = f);
                      await settings.setSdFill(true);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download failed: $e')));
                      }
                    }
                    if (dialog.mounted) Navigator.pop(dialog);
                  },
                  child: const Text('Download'),
                ),
              ],
      ),
    ),
  );
}
