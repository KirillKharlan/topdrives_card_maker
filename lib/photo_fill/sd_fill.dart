import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:onnxruntime_v2/onnxruntime_v2.dart';

/// Stable Diffusion inpainting of the empty areas of a card. Runs in its own isolate.
/// The card is worked on at [_w] x [_h] in square tiles; the empty prompt needs no tokenizer.
const _w = 768, _h = 512, _tile = 384, _lat = _tile ~/ 8, _steps = 20;

/// [rgba] is the card (straight alpha, empty where nothing is). Returns the filled card.
Uint8List runSdFill(String dir, Uint8List rgba, int width, int height) {
  OrtEnv.instance.init();
  OrtSession open(String name) {
    final options = OrtSessionOptions()..setIntraOpNumThreads(4);
    return OrtSession.fromFile(File('$dir/$name.onnx'), options);
  }

  // The empty prompt: start token, then end tokens up to 77.
  final ids = [49406, ...List.filled(76, 49407)];
  final text = open('text_encoder');
  Float32List prompt;
  try {
    prompt = _run(text, {text.inputNames.first: _tensor(Int32List.fromList(ids), [1, 77])});
  } catch (_) {
    prompt = _run(text, {text.inputNames.first: _tensor(Int64List.fromList(ids), [1, 77])});
  }
  text.release();

  // The small working copy of the card: colours -1..1 and where it is empty.
  final work = Float32List(3 * _w * _h);
  final todo = Uint8List(_w * _h);
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      final p = ((y * height ~/ _h) * width + x * width ~/ _w) * 4;
      final empty = rgba[p + 3] < 250;
      todo[y * _w + x] = empty ? 1 : 0;
      for (var c = 0; c < 3; c++) {
        work[c * _w * _h + y * _w + x] = empty ? 0 : rgba[p + c] / 127.5 - 1;
      }
    }
  }

  final encoder = open('vae_encoder'), unet = open('unet'), decoder = open('vae_decoder');
  final alphas = Float64List(1000);
  var product = 1.0;
  for (var i = 0; i < 1000; i++) {
    final b = math.sqrt(0.00085) + (math.sqrt(0.012) - math.sqrt(0.00085)) * i / 999;
    product *= 1 - b * b;
    alphas[i] = product;
  }
  final random = math.Random();
  var floatTime = false;

  while (true) {
    // The tile that has something to fill and sees the most of what is already there.
    int? bx, by;
    var best = 0.0;
    for (final y in const [0, _h - _tile]) {
      for (final x in const [0, 192, _w - _tile]) {
        var holes = 0;
        for (var j = 0; j < _tile; j++) {
          for (var i = 0; i < _tile; i++) {
            holes += todo[(y + j) * _w + x + i];
          }
        }
        final known = 1 - holes / (_tile * _tile);
        final score = holes * (known * known + 0.001);
        if (holes > 0 && score > best) {
          best = score;
          bx = x;
          by = y;
        }
      }
    }
    if (bx == null || by == null) break;

    final masked = Float32List(3 * _tile * _tile);
    for (var c = 0; c < 3; c++) {
      for (var j = 0; j < _tile; j++) {
        for (var i = 0; i < _tile; i++) {
          final p = (by + j) * _w + bx + i;
          masked[c * _tile * _tile + j * _tile + i] = todo[p] == 1 ? 0 : work[c * _w * _h + p];
        }
      }
    }
    final mask = Float32List(_lat * _lat);
    for (var j = 0; j < _tile; j++) {
      for (var i = 0; i < _tile; i++) {
        if (todo[(by + j) * _w + bx + i] == 1) mask[(j ~/ 8) * _lat + i ~/ 8] = 1;
      }
    }
    const n = 4 * _lat * _lat;
    final encoded = _run(encoder, {encoder.inputNames.first: _tensor(masked, [1, 3, _tile, _tile])});
    final image = Float32List(n);
    for (var k = 0; k < n; k++) {
      image[k] = encoded[k] * 0.18215;
    }

    final latent = Float32List(n);
    for (var k = 0; k < n; k++) {
      latent[k] = math.sqrt(-2 * math.log(1 - random.nextDouble())) * math.cos(2 * math.pi * random.nextDouble());
    }
    final input = Float32List(9 * _lat * _lat);
    input.setAll(4 * _lat * _lat, mask);
    input.setAll(5 * _lat * _lat, image);
    for (var step = _steps - 1; step >= 0; step--) {
      final t = step * (1000 ~/ _steps) + 1;
      input.setAll(0, latent);
      Float32List noise() {
        final names = unet.inputNames;
        String name(String part, int index) =>
            names.firstWhere((e) => e.contains(part), orElse: () => names[index]);
        return _run(unet, {
          name('sample', 0): _tensor(input, [1, 9, _lat, _lat]),
          name('timestep', 1):
              floatTime ? _tensor(Float32List.fromList([t.toDouble()]), [1]) : _tensor(Int64List.fromList([t]), [1]),
          name('encoder', 2): _tensor(prompt, [1, 77, prompt.length ~/ 77]),
        });
      }

      Float32List eps;
      try {
        eps = noise();
      } catch (_) {
        if (floatTime) rethrow;
        floatTime = true;
        eps = noise();
      }
      // DDIM
      final a = alphas[t];
      final prev = t - 1000 ~/ _steps >= 0 ? alphas[t - 1000 ~/ _steps] : alphas[0];
      for (var k = 0; k < n; k++) {
        final clean = (latent[k] - math.sqrt(1 - a) * eps[k]) / math.sqrt(a);
        latent[k] = math.sqrt(prev) * clean + math.sqrt(1 - prev) * eps[k];
      }
    }
    for (var k = 0; k < n; k++) {
      latent[k] /= 0.18215;
    }
    final out = _run(decoder, {decoder.inputNames.first: _tensor(latent, [1, 4, _lat, _lat])});
    for (var j = 0; j < _tile; j++) {
      for (var i = 0; i < _tile; i++) {
        final p = (by + j) * _w + bx + i;
        if (todo[p] == 0) continue;
        for (var c = 0; c < 3; c++) {
          work[c * _w * _h + p] = out[c * _tile * _tile + j * _tile + i].clamp(-1.0, 1.0);
        }
        todo[p] = 0;
      }
    }
  }
  encoder.release();
  unet.release();
  decoder.release();

  // Back to card size: only the empty pixels are taken from the working copy.
  final result = Uint8List.fromList(rgba);
  for (var y = 0; y < height; y++) {
    final fy = math.max(0.0, math.min(_h - 1.001, (y + 0.5) * _h / height - 0.5));
    final y0 = fy.floor();
    for (var x = 0; x < width; x++) {
      final p = (y * width + x) * 4;
      final keep = rgba[p + 3] / 255;
      if (keep >= 1) continue;
      final fx = math.max(0.0, math.min(_w - 1.001, (x + 0.5) * _w / width - 0.5));
      final x0 = fx.floor();
      final tx = fx - x0, ty = fy - y0;
      for (var c = 0; c < 3; c++) {
        final q = c * _w * _h + y0 * _w + x0;
        final v = (work[q] * (1 - tx) + work[q + 1] * tx) * (1 - ty) +
            (work[q + _w] * (1 - tx) + work[q + _w + 1] * tx) * ty;
        result[p + c] = (rgba[p + c] * keep + (v + 1) * 127.5 * (1 - keep)).round().clamp(0, 255);
      }
      result[p + 3] = 255;
    }
  }
  return result;
}

OrtValueTensor _tensor(List data, List<int> shape) => OrtValueTensor.createTensorWithDataList(data, shape);

/// Runs the session and returns the first output flattened; frees the tensors.
Float32List _run(OrtSession session, Map<String, OrtValue> inputs) {
  final options = OrtRunOptions();
  try {
    final outputs = session.run(options, inputs);
    final flat = <double>[];
    void add(Object? v) {
      if (v is List) {
        for (final e in v) {
          add(e);
        }
      } else {
        flat.add((v as num).toDouble());
      }
    }

    add(outputs.first!.value);
    for (final o in outputs) {
      o?.release();
    }
    return Float32List.fromList(flat);
  } finally {
    for (final v in inputs.values) {
      v.release();
    }
    options.release();
  }
}
