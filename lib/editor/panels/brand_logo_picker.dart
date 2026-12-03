import 'package:flutter/material.dart';

import '../../data/brand_catalog.dart';
import '../../data/models/custom_logo.dart';
import '../../data/repositories/app_store.dart';
import '../../ui/common/dialogs.dart';
import '../../ui/common/search_field.dart';
import 'custom_logo_editor.dart';

/// What was picked: a brand and one of its logo versions.
class BrandLogoChoice {
  const BrandLogoChoice(this.brand, this.version);

  final CatalogBrand brand;
  final BrandVersion version;
}

/// Bottom sheet with the brand catalog (the shipped brands and the logos the person added):
/// search by name or country, one compact row per brand. Tap a brand to use its logo (a brand with
/// older logos asks which version, with the years it was in use); long-press a brand to see all of
/// its versions and to add one of your own.
Future<BrandLogoChoice?> showBrandLogoPicker(BuildContext context, AppStore store) {
  return showModalBottomSheet<BrandLogoChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _BrandPickerSheet(store: store),
  );
}

/// A logo on a light plate (many logos are dark and would vanish on the dark app).
class _LogoThumb extends StatelessWidget {
  const _LogoThumb({required this.version, this.size = 44});

  final BrandVersion version;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Image(
        image: ResizeImage.resizeIfNeeded((size * 3).round(), null, version.image),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => const Icon(Icons.directions_car_outlined, color: Colors.black38),
      ),
    );
  }
}

/// All versions of one brand, newest first. The ones the person added can be edited or deleted.
class _VersionsSheet extends StatelessWidget {
  const _VersionsSheet({required this.store, required this.base, required this.slug});

  final AppStore store;
  final BrandCatalog base;
  final String slug;

  CustomLogo? _logoOf(BrandVersion v) {
    for (final l in store.customLogos.items) {
      if (l.id == v.customId) return l;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store.customLogos,
      builder: (context, _) {
        final merged = base.withCustom(store.customLogos.items, (l) => store.customLogos.fileOf(l).path);
        final brand = merged.bySlug(slug);
        if (brand == null) {
          // the last logo of a brand the person made up was deleted
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.pop(context);
          });
          return const SizedBox(height: 80);
        }
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(brand.name, style: Theme.of(context).textTheme.titleMedium),
                    ),
                    TextButton.icon(
                      onPressed: () => showCustomLogoEditor(context, store, brand: brand),
                      icon: const Icon(Icons.add),
                      label: const Text('Add a version'),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final v in brand.versions.reversed)
                      ListTile(
                        leading: _LogoThumb(version: v, size: 56),
                        title: Text(v.years),
                        subtitle: Text([
                          if (v.isCustom) 'My logo',
                          if (v.note.isNotEmpty) v.note,
                        ].join(' · ')),
                        trailing: v.isCustom
                            ? PopupMenuButton<String>(
                                onSelected: (value) async {
                                  final logo = _logoOf(v);
                                  if (logo == null) return;
                                  if (value == 'edit') {
                                    await showCustomLogoEditor(context, store, brand: brand, existing: logo);
                                  } else {
                                    final ok = await confirmDialog(
                                      context,
                                      title: 'Delete this logo?',
                                      message: 'Your logo of ${brand.name} (${v.years}) will be removed from the catalog. '
                                          'Cards that already use it keep their copy.',
                                    );
                                    if (ok) await store.customLogos.delete(logo.id);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                                ],
                              )
                            : null,
                        onTap: () => Navigator.pop(context, v),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BrandPickerSheet extends StatefulWidget {
  const _BrandPickerSheet({required this.store});

  final AppStore store;

  @override
  State<_BrandPickerSheet> createState() => _BrandPickerSheetState();
}

class _BrandPickerSheetState extends State<_BrandPickerSheet> {
  final _controller = TextEditingController();
  String _query = '';

  AppStore get store => widget.store;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  BrandCatalog _merged(BrandCatalog base) =>
      base.withCustom(store.customLogos.items, (l) => store.customLogos.fileOf(l).path);

  /// Shows every version of the brand; returns the one that was tapped (or null).
  Future<BrandLogoChoice?> _askVersion(BrandCatalog base, CatalogBrand brand) async {
    final version = await showModalBottomSheet<BrandVersion>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _VersionsSheet(store: store, base: base, slug: brand.slug),
    );
    if (version == null) return null;
    final fresh = _merged(base).bySlug(brand.slug) ?? brand;
    return BrandLogoChoice(fresh, version);
  }

  Future<void> _pick(BrandCatalog base, CatalogBrand brand) async {
    if (!brand.hasHistory) {
      Navigator.pop(context, BrandLogoChoice(brand, brand.versions.last));
      return;
    }
    final choice = await _askVersion(base, brand);
    if (choice != null && mounted) Navigator.pop(context, choice);
  }

  Future<void> _showVersions(BrandCatalog base, CatalogBrand brand) async {
    final choice = await _askVersion(base, brand);
    if (choice != null && mounted) Navigator.pop(context, choice);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.75,
        child: FutureBuilder<BrandCatalog>(
          future: BrandCatalog.load(),
          builder: (context, snapshot) {
            final base = snapshot.data;
            if (snapshot.hasError) {
              return Center(child: Text('Could not load the brand catalog: ${snapshot.error}'));
            }
            if (base == null) return const Center(child: CircularProgressIndicator());
            return ListenableBuilder(
              listenable: store.customLogos,
              builder: (context, _) {
                final catalog = _merged(base);
                final brands = catalog.search(_query);
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('Brand logos', style: Theme.of(context).textTheme.titleMedium),
                          ),
                          Text('${brands.length}', style: Theme.of(context).textTheme.bodySmall),
                          IconButton(
                            icon: const Icon(Icons.add_photo_alternate_outlined),
                            tooltip: 'Add my logo',
                            onPressed: () => showCustomLogoEditor(context, store),
                          ),
                        ],
                      ),
                    ),
                    SearchField(
                      controller: _controller,
                      hint: 'Search by brand or country',
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Tap a brand to use its logo. Long-press it to see all versions or add your own.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    Expanded(
                      child: brands.isEmpty
                          ? const Center(child: Text('Nothing found.'))
                          : ListView.builder(
                              itemExtent: 60,
                              itemCount: brands.length,
                              itemBuilder: (_, i) {
                                final b = brands[i];
                                return InkWell(
                                  onTap: () => _pick(base, b),
                                  onLongPress: () => _showVersions(base, b),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                    child: Row(
                                      children: [
                                        _LogoThumb(version: b.versions.last),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                                              if (b.info.isNotEmpty)
                                                Text(
                                                  b.info,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: Theme.of(context).textTheme.bodySmall,
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (b.hasHistory)
                                          Text('${b.versions.length} versions',
                                              style: Theme.of(context).textTheme.bodySmall),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
