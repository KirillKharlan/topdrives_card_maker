/// The few things ShowRUm wants that the card itself does not have, typed in by hand
/// (Physics, brand, year, ... come from the card). Kept as text, an empty field is not stored.
class ShowrumData {
  ShowrumData([Map<String, String>? values]) : values = values ?? <String, String>{};

  factory ShowrumData.fromJson(Map<String, dynamic>? json) {
    final out = ShowrumData();
    if (json == null) return out;
    for (final key in keys) {
      final v = json[key];
      if (v is String && v.isNotEmpty) out.values[key] = v;
    }
    return out;
  }

  static const keys = [
    'bodyStyle',
    'country',
    'tyres',
    'tier',
    'photoMode',
    'brakingSeconds',
    'lengthMm',
    'widthMm',
    'externalId',
  ];

  /// bodyStyleCode of the game -> name.
  static const bodyStyles = {
    '0': 'Sedan',
    '1': 'Hatchback',
    '2': 'Estate (wagon)',
    '3': 'Coupe',
    '4': 'Convertible',
    '5': 'Roadster',
    '7': 'SUV',
    '8': 'Minivan',
    '9': 'Pickup',
    '11': 'Van',
  };

  /// The countries the game accepts for now.
  static const countries = ['GB', 'DE', 'IT', 'FR', 'US', 'AU', 'JP', 'CH', 'CZ', 'ES', 'AT', 'SE', 'ZA'];

  /// The tyre types the game accepts for now (the app knows eight, see CarPhysics.tyreTypes).
  static const tyres = ['Tourism', 'HiPerformance', 'Slicks', 'Offroad'];

  static const tiers = {
    '1': '1 · Common',
    '2': '2 · Uncommon',
    '3': '3 · Rare',
    '4': '4 · Super Rare',
    '5': '5 · Legendary',
  };

  final Map<String, String> values;

  String operator [](String key) => values[key] ?? '';

  void set(String key, String value) {
    final text = value.trim();
    if (text.isEmpty) {
      values.remove(key);
    } else {
      values[key] = text;
    }
  }

  bool get isEmpty => values.isEmpty;

  bool get isNotEmpty => values.isNotEmpty;

  Map<String, dynamic> toJson() => Map<String, dynamic>.from(values);
}
