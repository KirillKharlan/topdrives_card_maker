import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:onnxruntime_v2/onnxruntime_v2.dart';

import 'lama_fill.dart';

/// Fills the empty areas of the card with LaMa. Heavy: run it in a background isolate,
/// `Isolate.run(() => runLamaFill(job))`. Returns the card (opaque RGBA, [LamaJob.fullWidth]
/// x [LamaJob.fullHeight]). Everything of the model is released before it returns.
///
/// Pass 1 runs the model once on the whole card squeezed into 512 x 512 (the overall picture).
/// Pass 2 (when the job has a detail picture) runs it on 512 px windows of the card at (nearly)
/// its own size, only in a band next to the photo, so the new part is as sharp as the photo.
/// If pass 2 fails for any reason the result of pass 1 is used.
Future<Uint8List> runLamaFill(LamaJob job) async {
  final inputs = lamaPrepareInputs(job.workRgba, job.workWidth, job.workHeight);
  final model = _LamaModel(job.modelPath);
  try {
    model.open();
    final out = await model.infer(inputs.image, inputs.mask);
    var rgb = lamaCropOutput(out, job.workWidth, job.workHeight);
    var width = job.workWidth, height = job.workHeight;
    final detail = job.detailRgba;
    if (detail != null && job.detailWidth > 0 && job.detailHeight > 0) {
      width = job.detailWidth;
      height = job.detailHeight;
      final coarse = lamaResize(rgb, job.workWidth, job.workHeight, width, height);
      try {
        rgb = await _refine(model, detail, width, height, coarse);
      } catch (_) {
        rgb = coarse;
      }
    }
    return lamaCompose(
      lamaRgb: rgb,
      workWidth: width,
      workHeight: height,
      fullRgba: job.fullRgba,
      fullWidth: job.fullWidth,
      fullHeight: job.fullHeight,
    );
  } finally {
    await model.close();
  }
}

/// Pass 2: [coarse] (RGB, w x h) is the result of pass 1 brought up to the detail size.
Future<Uint8List> _refine(_LamaModel model, Uint8List rgba, int w, int h, Uint8List coarse) async {
  final n = w * h;
  final hole = Uint8List(n);
  final known = Uint8List(3 * n); // the photo, and the coarse fill where the model must not work
  for (var p = 0; p < n; p++) {
    final isHole = rgba[4 * p + 3] < 250;
    if (isHole) hole[p] = 1;
    for (var c = 0; c < 3; c++) {
      known[3 * p + c] = isHole ? coarse[3 * p + c] : rgba[4 * p + c];
    }
  }
  final dist = lamaDistance(hole, w, h);
  final band = Uint8List(n);
  for (var p = 0; p < n; p++) {
    if (hole[p] == 1 && dist[p] <= lamaBandPx) band[p] = 1;
  }
  final mask = lamaDilate(band, w, h, 2); // the soft edge of the photo is built again too
  final windows = lamaPickWindows(mask, w, h);
  if (windows.isEmpty) return coarse;

  final acc = Float32List(3 * n);
  final weight = Float32List(n);
  for (final win in windows) {
    final inputs = lamaWindowInputs(known, mask, w, h, win);
    final out = await model.infer(inputs.image, inputs.mask);
    lamaAccumulate(out: out, acc: acc, weight: weight, w: w, h: h, win: win);
  }
  final planes = lamaMerge(knownRgb: known, band: band, acc: acc, weight: weight, w: w, h: h);
  lamaSeamFix(planes, hole, dist, known, w, h);
  return lamaPlanesToRgb(planes, n);
}

/// The model file opened once; [infer] can be called many times.
class _LamaModel {
  _LamaModel(this.path);

  final String path;
  OrtSessionOptions? _options;
  OrtSession? _session;
  OrtRunOptions? _runOptions;
  String _imageName = 'image', _maskName = 'mask';

  void open() {
    OrtEnv.instance.init();
    _options = OrtSessionOptions()
      ..setIntraOpNumThreads(math.max(1, math.min(4, Platform.numberOfProcessors)));
    _session = OrtSession.fromFile(File(path), _options!);
    _runOptions = OrtRunOptions();
    final names = _session!.inputNames;
    _imageName = names.contains('image') ? 'image' : names.first;
    _maskName = names.contains('mask') ? 'mask' : names.last;
  }

  /// The model's output as a flat list of 3 * 512 * 512 numbers (0..255).
  Future<Float32List> infer(Float32List imageData, Float32List maskData) async {
    const s = lamaSize;
    OrtValueTensor? image;
    OrtValueTensor? mask;
    List<OrtValue?>? outputs;
    try {
      image = OrtValueTensor.createTensorWithDataList(imageData, [1, 3, s, s]);
      mask = OrtValueTensor.createTensorWithDataList(maskData, [1, 1, s, s]);
      outputs = _session!.run(_runOptions!, {_imageName: image, _maskName: mask});
      final value = outputs.isEmpty ? null : outputs.first?.value;
      final flat = Float32List(3 * s * s);
      final count = _flatten(value, flat, 0);
      if (count != flat.length) {
        throw StateError('the model gave $count numbers, expected ${flat.length}');
      }
      return flat;
    } finally {
      _quietly(() => image?.release());
      _quietly(() => mask?.release());
      for (final o in outputs ?? const <OrtValue?>[]) {
        _quietly(() => o?.release());
      }
    }
  }

  Future<void> close() async {
    _quietly(() => _runOptions?.release());
    try {
      await _session?.release();
    } catch (_) {}
    _quietly(() => _options?.release());
    _quietly(() => OrtEnv.instance.release());
  }

  static void _quietly(void Function() f) {
    try {
      f();
    } catch (_) {}
  }
}

/// Copies the nested lists the plugin returns ([1][3][512][512]) into [out]; returns how many numbers it found.
int _flatten(dynamic value, Float32List out, int at) {
  if (value is num) {
    if (at < out.length) out[at] = value.toDouble();
    return at + 1;
  }
  if (value is List) {
    var pos = at;
    for (final item in value) {
      pos = _flatten(item, out, pos);
    }
    return pos;
  }
  return at;
}
