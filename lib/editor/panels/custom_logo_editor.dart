import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/brand_catalog.dart';
import '../../data/iso_countries.dart';
import '../../data/models/custom_logo.dart';
import '../../data/models/media_item.dart';
import '../../data/repositories/app_store.dart';
import '../../ui/library/library_screen.dart';

/// Add a logo of your own to the brand catalog (or edit one you added). Give it a picture, the
/// brand (a brand of the catalog, or a new one) and the years it was in use (both optional).
/// Pass [brand] to add a version to that brand, and [existing] (with [brand]) to edit it.
Future<void> showCustomLogoEditor(
  BuildContext context,
  AppStore store, {
  CatalogBrand? brand,
  CustomLogo? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CustomLogoEditor(store: store, brand: brand, existing: existing),
  );
}

class _CustomLogoEditor extends StatefulWidget {
  const _CustomLogoEditor({required this.store, this.brand, this.existing});

  final AppStore store;
  final CatalogBrand? brand;
  final CustomLogo? existing;

  @override
  State<_CustomLogoEditor> createState() => _CustomLogoEditorState();
}

class _CustomLogoEditorState extends State<_CustomLogoEditor> {
  final _name = TextEditingController();
  final _country = TextEditingController();
  final _founded = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _note = TextEditingController();
  Uint8List? _bytes;
  String _ext = '.png';
  String? _error;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final logo = widget.existing;
    if (logo != null) {
      _from.text = logo.from?.toString() ?? '';
      _to.text = logo.to?.toString() ?? '';
      _note.text = logo.note;
    }
    final brand = widget.brand;
    if (brand != null) _name.text = brand.name;
  }

  @override
  void dispose() {
    for (final c in [_name, _country, _founded, _from, _to, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _extOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return '.png';
    final ext = path.substring(dot);
    return ext.contains('/') || ext.contains('\\') ? '.png' : ext;
  }

  Future<void> _fromGallery() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _ext = _extOf(file.path);
      _error = null;
    });
  }

  Future<void> _fromLibrary() async {
    final item = await Navigator.push<MediaItem>(
      context,
      MaterialPageRoute(builder: (_) => LibraryScreen.logos(widget.store, pickMode: true)),
    );
    if (item == null) return;
    final file = widget.store.logos.fileOf(item.id);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _ext = _extOf(file.path);
      _error = null;
    });
  }

  static int? _year(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    final v = int.tryParse(t);
    if (v == null || v < 1800 || v > 2100) {
      throw const FormatException('A year must be a number between 1800 and 2100.');
    }
    return v;
  }

  Future<void> _save() async {
    setState(() => _error = null);
    try {
      final from = _year(_from.text), to = _year(_to.text);
      if (from != null && to != null && from > to) {
        throw const FormatException('"From" can not be after "To".');
      }
      if (!_editing && _bytes == null) throw const FormatException('Pick a picture first.');
      final repo = widget.store.customLogos;
      final note = _note.text.trim();
      final logo = widget.existing;
      if (logo != null) {
        logo
          ..from = from
          ..to = to
          ..note = note;
        await repo.update(logo, newBytes: _bytes);
      } else {
        String slug, name;
        var country = '';
        int? founded;
        final fixed = widget.brand;
        if (fixed != null) {
          slug = fixed.slug;
          name = fixed.name;
        } else {
          final typed = _name.text.trim();
          if (typed.isEmpty) throw const FormatException('Type the name of the brand.');
          final known = (await BrandCatalog.load()).byName(typed);
          if (known != null) {
            slug = known.slug;
            name = known.name;
          } else {
            slug = BrandCatalog.customSlug(typed);
            name = typed;
            final mine = repo.items.where((l) => l.slug == slug).toList();
            if (mine.isNotEmpty) {
              // one more logo of a brand that was already made up: it keeps its name, country and year
              name = mine.first.brandName;
              country = mine.first.country;
              founded = mine.first.founded;
            } else {
              country = _country.text.trim().toUpperCase();
              if (country.isNotEmpty && !IsoCountries.has(country)) {
                throw const FormatException('Unknown country code (use two letters, for example DE).');
              }
              founded = _year(_founded.text);
            }
          }
        }
        await repo.add(
          bytes: _bytes!,
          ext: _ext,
          slug: slug,
          brandName: name,
          country: country,
          founded: founded,
          from: from,
          to: to,
          note: note,
        );
      }
      if (mounted) Navigator.pop(context);
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final theme = Theme.of(context);
    final existing = widget.existing;
    final brand = widget.brand;
    final Widget preview;
    if (_bytes != null) {
      preview = Image.memory(_bytes!, fit: BoxFit.contain);
    } else if (existing != null) {
      preview = Image.file(widget.store.customLogos.fileOf(existing), fit: BoxFit.contain);
    } else {
      preview = const Icon(Icons.image_outlined, color: Colors.black38, size: 40);
    }
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _editing
                  ? 'Edit my logo'
                  : brand != null
                      ? 'Add a logo version'
                      : 'Add my logo',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                  child: Center(child: preview),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _fromGallery,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('From gallery'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _fromLibrary,
                        icon: const Icon(Icons.shield_outlined),
                        label: const Text('From my logos'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (brand != null)
              Text('Brand: ${brand.name}', style: theme.textTheme.titleSmall)
            else ...[
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Brand',
                  helperText: 'A brand of the catalog gets this as one more version; any other name makes a new brand.',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _country,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 2,
                      decoration: const InputDecoration(
                        labelText: 'Country (new brand)',
                        helperText: 'Two letters, e.g. DE',
                        counterText: '',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _founded,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Founded (new brand)',
                        helperText: 'Year, optional',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _from,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Used from (year)',
                      helperText: 'When it was introduced',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _to,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Until (year)',
                      helperText: 'When it was replaced; empty = still used',
                      helperMaxLines: 2,
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton(onPressed: _save, child: Text(_editing ? 'Save' : 'Add')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
