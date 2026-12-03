import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show FileImage;

import '../models/custom_logo.dart';
import '../storage/json_file_store.dart';

/// The logos the person added to the brand catalog (custom_logos.json and the pictures in
/// custom_logos/). They live in the app's data folder, so they are part of the backup.
class CustomLogoRepository extends ChangeNotifier {
  late final Directory _dir;
  late final File _index;
  final List<CustomLogo> _items = [];

  List<CustomLogo> get items => List.unmodifiable(_items);

  Future<void> init(Directory root) async {
    _dir = Directory('${root.path}/custom_logos');
    await _dir.create(recursive: true);
    _index = File('${root.path}/custom_logos.json');
    final data = await readJsonFile(_index);
    if (data is Map<String, dynamic>) {
      final list = data['logos'];
      if (list is List) {
        for (final e in list) {
          if (e is! Map<String, dynamic>) continue;
          final logo = CustomLogo.fromJson(e);
          if (fileOf(logo).existsSync()) _items.add(logo); // a logo without its picture is dropped
        }
      }
    }
  }

  File fileOf(CustomLogo logo) => File('${_dir.path}/${logo.file}');

  Future<CustomLogo> add({
    required Uint8List bytes,
    required String slug,
    required String brandName,
    String ext = '.png',
    String country = '',
    int? founded,
    int? from,
    int? to,
    String note = '',
  }) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final cleanExt = RegExp(r'^\.[a-zA-Z0-9]{2,5}$').hasMatch(ext) ? ext.toLowerCase() : '.png';
    final logo = CustomLogo(
      id: id,
      slug: slug,
      brandName: brandName,
      file: '$id$cleanExt',
      country: country,
      founded: founded,
      from: from,
      to: to,
      note: note,
    );
    await fileOf(logo).writeAsBytes(bytes, flush: true);
    _items.add(logo);
    await _save();
    notifyListeners();
    return logo;
  }

  /// Saves the changed years / note of [logo] (it is changed in place), and its picture when [newBytes] is given.
  Future<void> update(CustomLogo logo, {Uint8List? newBytes}) async {
    if (!_items.contains(logo)) return;
    if (newBytes != null) {
      try {
        await FileImage(fileOf(logo)).evict(); // forget the old picture
      } catch (_) {}
      await fileOf(logo).writeAsBytes(newBytes, flush: true);
    }
    await _save();
    notifyListeners();
  }

  Future<void> delete(String id) async {
    final matches = _items.where((l) => l.id == id).toList();
    for (final logo in matches) {
      final file = fileOf(logo);
      if (await file.exists()) await file.delete();
      _items.remove(logo);
    }
    if (matches.isEmpty) return;
    await _save();
    notifyListeners();
  }

  Future<void> _save() => writeJsonFile(_index, {
        'logos': [for (final l in _items) l.toJson()],
      });
}
