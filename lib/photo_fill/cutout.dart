import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Size;

import 'package:flutter/services.dart';
import 'package:onnxruntime_v2/onnxruntime_v2.dart';

import 'isnet_model.dart';

/// The car cut out of the photo with U2-Net (small), for the "3D" effect.
File cutoutFileFor(File photo) => File('${photo.path}.pop.png');

const _size = 320;

/// The size of the cut-out when it just covers [card] (read from the PNG header).
Size? coverSizeOf(File cutout, Size card) {
  if (!cutout.existsSync()) return null;
  final raf = cutout.openSync();
  final head = ByteData.sublistView(raf.readSync(24));
  raf.closeSync();
  if (head.lengthInBytes < 24) return null;
  final w = head.getUint32(16), h = head.getUint32(20);
  if (w == 0 || h == 0) return null;
  final k = card.width / w > card.height / h ? card.width / w : card.height / h;
  return Size(w * k, h * k);
}

Future<void> makeCutout(File photo) async {
  final codec = await ui.instantiateImageCodec(await photo.readAsBytes(), targetWidth: 2048, allowUpscaling: false);
  final image = (await codec.getNextFrame()).image;
  final w = image.width, h = image.height;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  image.dispose();
  codec.dispose();
  final rgba = data!.buffer.asUint8List();
  // IS-Net when it has been downloaded, else the small model inside the app.
  final better = (await IsnetModel.fileIfReady())?.path;
  final small = better != null
      ? null
      : (await rootBundle.load('assets/models/u2netp.onnx')).buffer.asUint8List();
  final cut = await Isolate.run(() => _cut(better, small, rgba, w, h));
  final buffer = await ui.ImmutableBuffer.fromUint8List(cut);
  final desc = ui.ImageDescriptor.raw(buffer, width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888);
  final outCodec = await desc.instantiateCodec();
  final out = (await outCodec.getNextFrame()).image;
  final png = await out.toByteData(format: ui.ImageByteFormat.png);
  out.dispose();
  outCodec.dispose();
  desc.dispose();
  buffer.dispose();
  await cutoutFileFor(photo).writeAsBytes(png!.buffer.asUint8List(), flush: true);
}

/// Returns premultiplied RGBA: the photo with everything but the car transparent.
Uint8List _cut(String? better, Uint8List? small, Uint8List rgba, int w, int h) {
  final size = better != null ? 1024 : _size;
  final mean = better != null ? const [0.5, 0.5, 0.5] : const [0.485, 0.456, 0.406];
  final dev = better != null ? const [1.0, 1.0, 1.0] : const [0.229, 0.224, 0.225];
  final input = Float32List(3 * size * size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final p = ((y * h ~/ size) * w + x * w ~/ size) * 4;
      for (var c = 0; c < 3; c++) {
        input[c * size * size + y * size + x] = (rgba[p + c] / 255 - mean[c]) / dev[c];
      }
    }
  }
  OrtEnv.instance.init();
  final options = OrtSessionOptions();
  final session = better != null
      ? OrtSession.fromFile(File(better), options)
      : OrtSession.fromBuffer(small!, options);
  final run = OrtRunOptions();
  final tensor = OrtValueTensor.createTensorWithDataList(input, [1, 3, size, size]);
  final outputs = session.run(run, {session.inputNames.first: tensor});
  final rows = ((outputs.first!.value as List)[0] as List)[0] as List;
  final mask = Float32List(size * size);
  var lo = double.infinity, hi = -double.infinity;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final v = ((rows[y] as List)[x] as num).toDouble();
      mask[y * size + x] = v;
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
  }
  tensor.release();
  for (final o in outputs) {
    o?.release();
  }
  run.release();
  session.release();
  options.release();

  final out = Uint8List(rgba.length);
  final range = hi - lo < 1e-6 ? 1.0 : hi - lo;
  for (var y = 0; y < h; y++) {
    final fy = (y * (size - 1) / (h > 1 ? h - 1 : 1));
    final y0 = fy.floor(), y1 = y0 + 1 < size ? y0 + 1 : y0;
    final ty = fy - y0;
    for (var x = 0; x < w; x++) {
      final fx = (x * (size - 1) / (w > 1 ? w - 1 : 1));
      final x0 = fx.floor(), x1 = x0 + 1 < size ? x0 + 1 : x0;
      final tx = fx - x0;
      final top = mask[y0 * size + x0] * (1 - tx) + mask[y0 * size + x1] * tx;
      final bottom = mask[y1 * size + x0] * (1 - tx) + mask[y1 * size + x1] * tx;
      final m = (top * (1 - ty) + bottom * ty - lo) / range;
      final a = ((m - 0.3) / 0.4).clamp(0.0, 1.0);
      final p = (y * w + x) * 4;
      final alpha = a * rgba[p + 3] / 255;
      for (var c = 0; c < 3; c++) {
        out[p + c] = (rgba[p + c] * alpha).round();
      }
      out[p + 3] = (alpha * 255).round();
    }
  }
  return out;
}
