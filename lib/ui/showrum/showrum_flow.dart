import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models/card_project.dart';
import '../../data/repositories/app_store.dart';
import '../../data/showrum_card.dart';
import '../../editor/export/showrum_images.dart';
import '../common/dialogs.dart';

/// Makes the ShowRUm ZIP of [cards]: gives every car its permanent id, checks the cars, shows what is wrong
/// (a car with a problem is left out, the rest is exported), builds the pictures and shares the ZIP.
/// With [checkOnly] it only shows the check.
Future<void> exportForShowrum(
  BuildContext context,
  AppStore store,
  List<CardProject> cards, {
  String name = 'cars',
  bool checkOnly = false,
}) async {
  if (cards.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No cars to export.')));
    return;
  }
  await _assignIds(store, cards);

  List<ShowrumCard> build(String source) => [
        for (final p in cards)
          ShowrumBuilder.build(
            p,
            source: source,
            externalId: p.showrum['externalId'],
            betaTemplate: store.templateFor(p).id == 'beta',
            hasLogo: store.logos.fileOf(p.logoId)?.existsSync() ?? false,
          ),
      ];

  final ready = await showDialog<List<ShowrumCard>>(
    context: context,
    builder: (_) => _ReviewDialog(store: store, build: build, checkOnly: checkOnly),
  );
  if (ready == null || ready.isEmpty || !context.mounted) return;
  await _export(context, store, ready, name);
}

/// A car keeps the same id for ever (that is how the game knows a later import is the same car).
/// It is made from brand, model and year the first time and saved with the card.
Future<void> _assignIds(AppStore store, List<CardProject> cards) async {
  final selected = {for (final c in cards) c.id};
  final used = <String>{
    for (final p in store.projects.items)
      if (!selected.contains(p.id) && p.showrum['externalId'].isNotEmpty) p.showrum['externalId'],
  };
  for (final p in cards) {
    var id = p.showrum['externalId'];
    if (!ShowrumBuilder.validExternalId(id) || used.contains(id)) {
      id = ShowrumBuilder.makeExternalId(p, used);
      p.showrum.set('externalId', id);
      await store.projects.save(p, notify: false); // the change date stays
    }
    used.add(id);
  }
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog({required this.store, required this.build, required this.checkOnly});

  final AppStore store;
  final List<ShowrumCard> Function(String source) build;
  final bool checkOnly;

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  late List<ShowrumCard> _cards = widget.build(widget.store.settings.showrumSource);

  Future<void> _changeSource() async {
    final text = await promptNameDialog(
      context,
      title: 'Source code of this app',
      hint: 'friend-app',
      initial: widget.store.settings.showrumSource,
      action: 'Save',
    );
    if (text == null) return;
    if (!ShowrumBuilder.validSource(text.trim())) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Only a-z, 0-9, _ and -, up to 40 characters, starting with a letter or digit.')),
        );
      }
      return;
    }
    await widget.store.settings.setShowrumSource(text.trim());
    if (mounted) setState(() => _cards = widget.build(widget.store.settings.showrumSource));
  }

  @override
  Widget build(BuildContext context) {
    final ready = [for (final c in _cards) if (c.ready) c];
    final problems = ShowrumBuilder.packProblems(ready);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.checkOnly ? 'ShowRUm check' : 'Export for ShowRUm'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Source: ${widget.store.settings.showrumSource}', style: theme.textTheme.bodySmall),
                ),
                TextButton(onPressed: _changeSource, child: const Text('Change')),
              ],
            ),
            Text(
              ready.length == _cards.length
                  ? (_cards.length == 1 ? 'The car is ready.' : 'All ${_cards.length} cars are ready.')
                  : '${ready.length} of ${_cards.length} cars are ready; the others are left out until fixed.',
              style: theme.textTheme.bodyMedium,
            ),
            for (final p in problems)
              Text(p, style: TextStyle(color: theme.colorScheme.error)),
            const SizedBox(height: 8),
            for (final c in _cards) _CardResult(card: c),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.checkOnly ? 'Close' : 'Cancel'),
        ),
        if (!widget.checkOnly)
          FilledButton(
            onPressed: ready.isEmpty || problems.isNotEmpty ? null : () => Navigator.pop(context, ready),
            child: Text(ready.length == 1 ? 'Export 1 car' : 'Export ${ready.length} cars'),
          ),
      ],
    );
  }
}

class _CardResult extends StatelessWidget {
  const _CardResult({required this.card});

  final ShowrumCard card;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errors = [for (final i in card.issues) if (i.blocking) i.message];
    final warnings = [for (final i in card.issues) if (!i.blocking) i.message];
    final icon = !card.ready
        ? Icon(Icons.error, color: theme.colorScheme.error)
        : warnings.isEmpty
            ? const Icon(Icons.check_circle, color: Colors.green)
            : const Icon(Icons.warning_amber, color: Colors.amber);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: icon,
      title: Text(card.title),
      subtitle: errors.isEmpty && warnings.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in errors) Text(e, style: TextStyle(color: theme.colorScheme.error)),
                for (final w in warnings) Text(w, style: const TextStyle(color: Colors.amber)),
              ],
            ),
    );
  }
}

Future<void> _export(BuildContext context, AppStore store, List<ShowrumCard> ready, String name) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final progress = ValueNotifier<int>(0);
  var cancelled = false;
  var dialogOpen = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: const Text('Making the ZIP'),
      content: ValueListenableBuilder<int>(
        valueListenable: progress,
        builder: (_, done, __) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: done / ready.length),
            const SizedBox(height: 12),
            Text('$done / ${ready.length}'),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => cancelled = true, child: const Text('Cancel'))],
    ),
  ).whenComplete(() => dialogOpen = false);

  void closeDialog() {
    if (dialogOpen) navigator.pop();
  }

  final failures = <String>[];
  try {
    final folders = ShowrumBuilder.folderNames([for (final c in ready) c.externalId]);
    final files = <ShowrumFiles>[];
    for (var i = 0; i < ready.length; i++) {
      if (cancelled) break;
      if (!context.mounted) throw StateError('the screen was closed');
      final c = ready[i];
      try {
        final photo = c.photoMode == ShowrumPhotoMode.template
            ? await ShowrumImages.templatePicture(context, store, c.project)
            : await ShowrumImages.photo(store.photoFileFor(c.project));
        final logo = c.hasLogo ? await ShowrumImages.logo(store.logos.fileOf(c.project.logoId)) : null;
        final json = Map<String, dynamic>.from(c.json);
        final assets = Map<String, dynamic>.from(json['assets'] as Map);
        if (logo == null) assets.remove('logo');
        json['assets'] = assets;
        final one = ShowrumFiles(folder: folders[i], json: json, photo: photo, logo: logo);
        if (one.bytes > ShowrumBuilder.maxCardBytes) {
          throw ShowrumImageError('The files of this car are bigger than 20 MiB.');
        }
        files.add(one);
      } on ShowrumImageError catch (e) {
        failures.add('${c.title}: ${e.message}');
      } catch (e) {
        failures.add('${c.title}: $e');
      }
      progress.value = i + 1;
    }
    closeDialog();
    if (cancelled) {
      messenger.showSnackBar(const SnackBar(content: Text('Cancelled.')));
      return;
    }
    if (files.isNotEmpty) {
      final unpacked = files.fold<int>(0, (sum, f) => sum + f.bytes);
      final bytes = unpacked > ShowrumBuilder.maxUnpackedBytes ? const <int>[] : ShowrumBuilder.zip(files);
      if (unpacked > ShowrumBuilder.maxUnpackedBytes || bytes.length > ShowrumBuilder.maxZipBytes) {
        failures.add('The ZIP would be too big (100 MiB packed, 200 MiB unpacked). Export fewer cars at once.');
      } else {
        final dir = await getTemporaryDirectory();
        final stamp = DateTime.now().toIso8601String().substring(0, 10);
        final safe = name.replaceAll(RegExp(r'[^\w\-]+'), '_');
        final file = File('${dir.path}/showrum_${safe}_$stamp.zip');
        await file.writeAsBytes(bytes, flush: true);
        await Share.shareXFiles([XFile(file.path)]);
      }
    }
  } catch (e) {
    closeDialog();
    messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    return;
  }
  if (failures.isNotEmpty && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Left out of the ZIP'),
        content: SingleChildScrollView(child: Text(failures.join('\n\n'))),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('OK'))],
      ),
    );
  }
}
