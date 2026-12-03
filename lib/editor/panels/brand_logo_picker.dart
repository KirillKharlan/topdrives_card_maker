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
/// search by name or country, one compact row per brand. Tapping a brand opens its folder: all its logos
/// with the years they were in use (and a tile to add a logo of your own to that brand).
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

/// One tile of a brand's folder: the logo on a white plate and the years it was in use below it,
/// like the history table of 1000logos. A logo you added has a small menu (edit / delete).
class _VersionTile extends StatelessWidget {
  const _VersionTile({required this.version, required this.onTap, this.onEdit, this.onDelete});

  final BrandVersion version;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(8),
                    child: Image(
                      image: ResizeImage.resizeIfNeeded(360, null, version.image),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      excludeFromSemantics: true,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.directions_car_outlined, color: Colors.black38),
                    ),
                  ),
                ),
                if (version.isCustom)
                  const Positioned(
                    top: 4,
                    left: 4,
                    child: Icon(Icons.person, size: 14, color: Colors.black38),
                  ),
                if (version.isCustom)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      icon: const Icon(Icons.more_vert, color: Colors.black54),
                      onSelected: (v) => v == 'edit' ? onEdit?.call() : onDelete?.call(),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Container(
            color: const Color(0xFF8A8A8A),
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  version.years,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
                if (version.note.isNotEmpty)
                  Text(
                    version.note,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The folder of a brand: every logo of it, oldest first, each with the years it was in use. Tap one to
/// use it; the last tile adds a logo of your own to this brand.
class _BrandFolderSheet extends StatelessWidget {
  const _BrandFolderSheet({required this.store, required this.base, required this.slug});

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
        final theme = Theme.of(context);
        return SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
                child: Row(
                  children: [
                    const Icon(Icons.folder_open_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(brand.name, style: theme.textTheme.titleMedium),
                          if (brand.info.isNotEmpty) Text(brand.info, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text('Tap a logo to use it.', style: theme.textTheme.bodySmall),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.72,
                  ),
                  itemCount: brand.versions.length + 1,
                  itemBuilder: (_, i) {
                    if (i == brand.versions.length) {
                      return InkWell(
                        onTap: () => showCustomLogoEditor(context, store, brand: brand),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.colorScheme.outline),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_photo_alternate_outlined, size: 32),
                              SizedBox(height: 6),
                              Text('Add a logo', textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      );
                    }
                    final v = brand.versions[i];
                    return _VersionTile(
                      version: v,
                      onTap: () => Navigator.pop(context, v),
                      onEdit: () {
                        final logo = _logoOf(v);
                        if (logo != null) {
                          showCustomLogoEditor(context, store, brand: brand, existing: logo);
                        }
                      },
                      onDelete: () async {
                        final logo = _logoOf(v);
                        if (logo == null) return;
                        final ok = await confirmDialog(
                          context,
                          title: 'Delete this logo?',
                          message: 'Your logo of ${brand.name} (${v.years}) will be removed from the catalog. '
                              'Cards that already use it keep their copy.',
                        );
                        if (ok) await store.customLogos.delete(logo.id);
                      },
                    );
                  },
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

  /// Opens the folder of the brand and, when a logo was tapped, closes the picker with it.
  Future<void> _openFolder(BrandCatalog base, CatalogBrand brand) async {
    final version = await showModalBottomSheet<BrandVersion>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BrandFolderSheet(store: store, base: base, slug: brand.slug),
    );
    if (version == null || !mounted) return;
    final fresh = _merged(base).bySlug(brand.slug) ?? brand;
    Navigator.pop(context, BrandLogoChoice(fresh, version));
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
                          'Tap a brand to open its folder with all its logos and the years they were used.',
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
                                  onTap: () => _openFolder(base, b),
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
                                        Text(
                                          b.versions.length == 1 ? '1 logo' : '${b.versions.length} logos',
                                          style: Theme.of(context).textTheme.bodySmall,
                                        ),
                                        const Icon(Icons.chevron_right),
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
