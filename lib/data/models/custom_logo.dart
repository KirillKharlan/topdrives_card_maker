/// A logo the person added to the brand catalog: the picture, which brand it belongs to and the
/// years it was in use (when known). Stored in custom_logos.json, the picture in custom_logos/.
class CustomLogo {
  CustomLogo({
    required this.id,
    required this.slug,
    required this.brandName,
    required this.file,
    this.country = '',
    this.founded,
    this.from,
    this.to,
    this.note = '',
  });

  factory CustomLogo.fromJson(Map<String, dynamic> j) => CustomLogo(
        id: j['id'] as String,
        slug: j['slug'] as String,
        brandName: (j['brandName'] as String?) ?? '',
        file: j['file'] as String,
        country: (j['country'] as String?) ?? '',
        founded: j['founded'] as int?,
        from: j['from'] as int?,
        to: j['to'] as int?,
        note: (j['note'] as String?) ?? '',
      );

  final String id;

  /// The slug of a brand of the catalog, or one made for a brand of the person's own ("my-...").
  final String slug;

  /// The name of the brand. Only used for a brand that is not in the catalog.
  final String brandName;

  /// File name inside custom_logos/.
  final String file;

  /// For a brand that is not in the catalog: ISO alpha-2 country code and founding year (both optional).
  String country;
  int? founded;

  /// The year the logo was introduced / the year it was replaced (both optional).
  int? from;
  int? to;
  String note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'brandName': brandName,
        'file': file,
        if (country.isNotEmpty) 'country': country,
        if (founded != null) 'founded': founded,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        if (note.isNotEmpty) 'note': note,
      };
}
