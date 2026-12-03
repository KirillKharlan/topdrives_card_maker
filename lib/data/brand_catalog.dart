import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'iso_countries.dart';
import 'models/custom_logo.dart';

/// One picture of a brand's logo and the years it was in use (when they are known). It is either
/// shipped with the app (assets/brand_logos) or one the person added ([customId] / [filePath]).
class BrandVersion {
  const BrandVersion({
    required this.file,
    this.from,
    this.to,
    this.note = '',
    this.customId,
    this.filePath,
  });

  factory BrandVersion.fromJson(Map<String, dynamic> json) => BrandVersion(
        file: json['file'] as String,
        from: json['from'] as int?,
        to: json['to'] as int?,
        note: (json['note'] as String?) ?? '',
      );

  /// The picture in assets/brand_logos (for a custom logo: its file name in custom_logos/).
  final String file;

  /// The year the logo was introduced / the year it was replaced. Null when not known;
  /// a null [to] with a known [from] means it is still in use.
  final int? from;
  final int? to;
  final String note;

  /// Set for a logo the person added: its id, and where the picture is on the phone.
  final String? customId;
  final String? filePath;

  bool get isCustom => customId != null;

  String get assetPath => 'assets/brand_logos/$file';

  ImageProvider get image => filePath != null ? FileImage(File(filePath!)) : AssetImage(assetPath);

  Future<Uint8List> readBytes() async {
    final path = filePath;
    if (path != null) return File(path).readAsBytes();
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List();
  }

  /// "1963 – 1997", "2020 – now", "until 1997", or "Current logo" when no year is known.
  String get years {
    final f = from, t = to;
    if (f != null && t != null) return '$f – $t';
    if (f != null) return '$f – now';
    if (t != null) return 'until $t';
    return 'Current logo';
  }
}

/// Dated versions first, oldest to newest; versions without any year last (the shipped logo
/// before the ones the person added).
int compareVersions(BrandVersion a, BrandVersion b) {
  int rank(BrandVersion v) => (v.from ?? v.to) == null ? 1 : 0;
  int year(BrandVersion v) => v.from ?? ((v.to ?? 0) - 1);
  final byRank = rank(a) - rank(b);
  if (byRank != 0) return byRank;
  if (rank(a) == 0 && year(a) != year(b)) return year(a) - year(b);
  if (a.isCustom != b.isCustom) return a.isCustom ? 1 : -1;
  return a.file.compareTo(b.file);
}

/// A car brand with every logo version we have.
class CatalogBrand {
  const CatalogBrand({
    required this.slug,
    required this.name,
    required this.country,
    required this.founded,
    required this.versions,
    this.isCustom = false,
  });

  factory CatalogBrand.fromJson(Map<String, dynamic> json) => CatalogBrand(
        slug: json['slug'] as String,
        name: json['name'] as String,
        country: (json['country'] as String?) ?? '',
        founded: json['founded'] as int?,
        versions: [
          for (final v in (json['versions'] as List? ?? const []))
            BrandVersion.fromJson(v as Map<String, dynamic>),
        ],
      );

  final String slug;
  final String name;

  /// ISO 3166-1 alpha-2 code, empty when not known.
  final String country;
  final int? founded;

  /// Oldest first; the logo in use now is the last one.
  final List<BrandVersion> versions;

  /// A brand the person made up (it is not in the shipped catalog).
  final bool isCustom;

  bool get hasHistory => versions.length > 1;

  /// "Germany · founded 1916" (whatever is known).
  String get info {
    final parts = [
      if (isCustom) 'My brand',
      if (country.isNotEmpty) IsoCountries.nameOf(country) ?? country,
      if (founded != null) 'founded $founded',
    ];
    return parts.join(' · ');
  }
}

/// The brand logos that come with the app (assets/brand_logos/catalog.json, made by
/// tool/make_logo_catalog.py), optionally together with the logos the person added.
class BrandCatalog {
  BrandCatalog(this.brands)
      : _text = {
          for (final b in brands)
            b.slug: IsoCountries.fold('${b.name} ${b.slug} ${b.country} ${IsoCountries.nameOf(b.country) ?? ''}'),
        },
        _nameKey = {for (final b in brands) b.slug: IsoCountries.fold(b.name)};

  final List<CatalogBrand> brands;
  final Map<String, String> _text;
  final Map<String, String> _nameKey;

  static Future<BrandCatalog>? _cached;

  /// The shipped catalog (read once).
  static Future<BrandCatalog> load() =>
      _cached ??= rootBundle.loadString('assets/brand_logos/catalog.json').then(parse);

  static BrandCatalog parse(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    return BrandCatalog([
      for (final b in (json['brands'] as List)) CatalogBrand.fromJson(b as Map<String, dynamic>),
    ]);
  }

  CatalogBrand? bySlug(String slug) {
    for (final b in brands) {
      if (b.slug == slug) return b;
    }
    return null;
  }

  /// The brand whose name or slug is [name] (accents and case ignored), or null.
  CatalogBrand? byName(String name) {
    final key = IsoCountries.fold(name.trim());
    if (key.isEmpty) return null;
    for (final b in brands) {
      if (_nameKey[b.slug] == key || b.slug == key) return b;
    }
    return null;
  }

  /// The slug for a brand the person makes up: "my-" and the name with letters and digits only.
  static String customSlug(String name) {
    final core = IsoCountries.fold(name.trim()).replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return 'my-${core.isEmpty ? 'brand' : core}';
  }

  /// This catalog plus the logos the person added: a logo of a brand that is in the catalog becomes one more
  /// version of it (sorted by its years); a logo of any other brand makes a brand of its own.
  /// [pathOf] gives where the picture of a custom logo is.
  BrandCatalog withCustom(List<CustomLogo> custom, String Function(CustomLogo) pathOf) {
    if (custom.isEmpty) return this;
    final known = {for (final b in brands) b.slug: b};
    final extra = <String, List<BrandVersion>>{};
    final made = <String, CustomLogo>{}; // the first logo of each brand that is not in the catalog
    for (final c in custom) {
      extra.putIfAbsent(c.slug, () => []).add(BrandVersion(
            file: c.file,
            from: c.from,
            to: c.to,
            note: c.note,
            customId: c.id,
            filePath: pathOf(c),
          ));
      if (!known.containsKey(c.slug)) made.putIfAbsent(c.slug, () => c);
    }
    CatalogBrand merged(CatalogBrand b) {
      final more = extra[b.slug];
      if (more == null) return b;
      return CatalogBrand(
        slug: b.slug,
        name: b.name,
        country: b.country,
        founded: b.founded,
        versions: [...b.versions, ...more]..sort(compareVersions),
        isCustom: b.isCustom,
      );
    }

    return BrandCatalog([
      for (final b in brands) merged(b),
      for (final c in made.values)
        CatalogBrand(
          slug: c.slug,
          name: c.brandName,
          country: c.country,
          founded: c.founded,
          versions: [...extra[c.slug]!]..sort(compareVersions),
          isCustom: true,
        ),
    ]..sort((a, b) => IsoCountries.fold(a.name).compareTo(IsoCountries.fold(b.name))));
  }

  /// Brands that contain every word of [query] in their name, slug or country. The ones whose
  /// name starts with the text come first.
  List<CatalogBrand> search(String query) {
    final words = IsoCountries.fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return brands;
    final hits = <MapEntry<int, CatalogBrand>>[];
    for (final b in brands) {
      final text = _text[b.slug]!;
      if (!words.every(text.contains)) continue;
      final name = _nameKey[b.slug]!;
      hits.add(MapEntry(name.startsWith(words.first) ? 0 : 1, b));
    }
    hits.sort((a, b) {
      final d = a.key - b.key;
      return d != 0 ? d : _nameKey[a.value.slug]!.compareTo(_nameKey[b.value.slug]!);
    });
    return [for (final h in hits) h.value];
  }
}
