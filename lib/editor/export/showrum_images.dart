import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../data/models/card_project.dart';
import '../../data/repositories/app_store.dart';
import '../../photo_fill/photo_decoder.dart';
import 'album_exporter.dart';

/// A picture of a card can not be made (too small, no photo, ...). [message] is for the person.
class ShowrumImageError implements Exception {
  ShowrumImageError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The pictures of the ShowRUm ZIP. The game reads png, webp and jpg of 512 x 256 up to 4096 px,
/// but a jpg is refused by the importer, so everything is written as png.
class ShowrumImages {
  ShowrumImages._();

  /// One car with its pictures can not be bigger than 20 MiB; the photo gets at most this much.
  static const maxPhotoBytes = 8 * 1024 * 1024;

  /// The whole card as the game draws it is 597 x 372; the picture is a proportional copy of twice the size.
  static const templateWidth = 1194;

  static Future<Uint8List> _png(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw ShowrumImageError('The picture could not be saved as png.');
    return data.buffer.asUint8List();
  }

  /// The original photo as png, scaled down until it is below the size limit (longest side 2048, 1600, 1280, 1024).
  static Future<Uint8List> photo(File? file) async {
    if (file == null || !file.existsSync()) throw ShowrumImageError('The card has no photo.');
    for (final side in const [2048, 1600, 1280, 1024]) {
      final image = await decodePhoto(file, maxSide: side);
      try {
        if (image.width < 512 || image.height < 256) {
          throw ShowrumImageError(
            'The photo is smaller than 512 x 256 pixels (${image.width} x ${image.height}).',
          );
        }
        final png = await _png(image);
        if (png.length <= maxPhotoBytes) return png;
      } finally {
        image.dispose();
      }
    }
    throw ShowrumImageError('The photo is too big even when it is scaled down.');
  }

  /// The logo as a square 512 x 512 png (the logo is scaled to fit, the rest is transparent).
  static Future<Uint8List?> logo(File? file) async {
    if (file == null || !file.existsSync()) return null;
    final image = await decodePhoto(file, maxSide: 1024);
    try {
      const size = 512.0;
      final scale = math.min(size / image.width, size / image.height);
      final w = image.width * scale, h = image.height * scale;
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH((size - w) / 2, (size - h) / 2, w, h),
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final out = await picture.toImage(size.toInt(), size.toInt());
      picture.dispose();
      try {
        return await _png(out);
      } finally {
        out.dispose();
      }
    } finally {
      image.dispose();
    }
  }

  /// The whole card (without the tags and the prize marker) drawn offscreen like the album export does.
  static Future<Uint8List> templatePicture(BuildContext context, AppStore store, CardProject project) {
    final width = store.templateFor(project).width;
    return AlbumExporter.renderCard(
      context,
      store,
      project,
      extras: false,
      pixelRatio: templateWidth / width,
    );
  }
}
