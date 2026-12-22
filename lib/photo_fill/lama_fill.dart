import 'dart:math' as math;
import 'dart:typed_data';

/// LaMa (big-lama, Apache-2.0) works on 512 x 512 pictures only.
const lamaSize = 512;

/// Long side of the picture the detail pass works on (the model is run on 512 px windows of it,
/// so the new part is about twice as sharp as when the whole card is squeezed into one window).
const lamaDetailLongSide = 1024;

/// How far from the photo (pixels of the detail picture) the detail pass builds the empty area;
/// further out the first, coarse result stays.
const lamaBandPx = 160;

/// The most windows the detail pass runs (each one takes as long as the first pass).
const lamaMaxWindows = 6;

/// What the background job needs: the model, the card with the photo placed on it at a
/// small size (long side [lamaSize]) and at the card's own size. Straight RGBA, an alpha
/// below 250 means "no photo here" (the same convention as the PatchMatch fill).
/// [detailRgba] is the same card at the size of the detail pass ([detailWidth] x [detailHeight],
/// long side [lamaDetailLongSide] or the card's own size if that is smaller); without it only
/// the first, coarse pass runs.
class LamaJob {
  const LamaJob({
    required this.modelPath,
    required this.workWidth,
    required this.workHeight,
    required this.workRgba,
    required this.fullWidth,
    required this.fullHeight,
    required this.fullRgba,
    this.detailWidth = 0,
    this.detailHeight = 0,
    this.detailRgba,
  });

  final String modelPath;
  final int workWidth, workHeight;
  final Uint8List workRgba;
  final int fullWidth, fullHeight;
  final Uint8List fullRgba;
  final int detailWidth, detailHeight;
  final Uint8List? detailRgba;
}

/// The two tensors of the model: image (CHW, 0..1, the empty areas are black) and
/// mask (1 = fill this, 0 = keep). [offsetX] / [offsetY] tell where the card sits in the square.
class LamaInputs {
  const LamaInputs({
    required this.image,
    required this.mask,
    required this.offsetX,
    required this.offsetY,
  });

  final Float32List image;
  final Float32List mask;
  final int offsetX, offsetY;
}

int _clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

int _toByte(double v) => _clampInt(v.round(), 0, 255);

/// Mirror-like index: 0 1 2 .. n-1 n-1 .. 1 0 0 1 ... (also for negative [i]).
int reflectIndex(int i, int n) {
  final period = 2 * n;
  var m = i % period;
  if (m < 0) m += period;
  return m >= n ? period - 1 - m : m;
}

/// Grows the 1s of [m] by [r] pixels in every direction (a square window).
Uint8List _dilate(Uint8List m, int w, int h, int r) {
  final horizontal = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (m[y * w + x] == 0) continue;
      final from = math.max(0, x - r), to = math.min(w - 1, x + r);
      for (var i = from; i <= to; i++) {
        horizontal[y * w + i] = 1;
      }
    }
  }
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (horizontal[y * w + x] == 0) continue;
      final from = math.max(0, y - r), to = math.min(h - 1, y + r);
      for (var j = from; j <= to; j++) {
        out[j * w + x] = 1;
      }
    }
  }
  return out;
}

/// Puts the card in the middle of a 512 x 512 square and fills the rest of the square by
/// mirroring the card, so the model never sees a flat grey border. The empty areas are
/// grown by 2 pixels so the soft edge of the photo is built again too.
LamaInputs lamaPrepareInputs(Uint8List rgba, int w, int h) {
  const s = lamaSize;
  if (w < 1 || h < 1 || w > s || h > s) {
    throw ArgumentError('the card must fit into $s x $s (got $w x $h)');
  }
  final ox = (s - w) ~/ 2, oy = (s - h) ~/ 2;
  final xs = List<int>.generate(s, (x) => reflectIndex(x - ox, w));
  final ys = List<int>.generate(s, (y) => reflectIndex(y - oy, h));

  var hole = Uint8List(s * s);
  for (var y = 0; y < s; y++) {
    for (var x = 0; x < s; x++) {
      final src = ys[y] * w + xs[x];
      if (rgba[4 * src + 3] < 250) hole[y * s + x] = 1;
    }
  }
  hole = _dilate(hole, s, s, 2);

  final image = Float32List(3 * s * s);
  final mask = Float32List(s * s);
  for (var y = 0; y < s; y++) {
    for (var x = 0; x < s; x++) {
      final p = y * s + x;
      if (hole[p] == 1) {
        mask[p] = 1;
        continue;
      }
      final src = 4 * (ys[y] * w + xs[x]);
      image[p] = rgba[src] / 255;
      image[s * s + p] = rgba[src + 1] / 255;
      image[2 * s * s + p] = rgba[src + 2] / 255;
    }
  }
  return LamaInputs(image: image, mask: mask, offsetX: ox, offsetY: oy);
}

/// The card's part of the model's output (CHW, 0..255) as RGB bytes, [w] x [h].
Uint8List lamaCropOutput(Float32List out, int w, int h) {
  const s = lamaSize;
  final ox = (s - w) ~/ 2, oy = (s - h) ~/ 2;
  final rgb = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = (y + oy) * s + (x + ox);
      final o = 3 * (y * w + x);
      for (var c = 0; c < 3; c++) {
        final v = out[c * s * s + p];
        rgb[o + c] = v.isNaN ? 0 : _toByte(v);
      }
    }
  }
  return rgb;
}

/// Bilinear resize of RGB bytes.
Uint8List _resizeRgb(Uint8List src, int sw, int sh, int dw, int dh) {
  final dst = Uint8List(dw * dh * 3);
  final xScale = sw / dw, yScale = sh / dh;
  for (var y = 0; y < dh; y++) {
    final fy = math.max(0.0, math.min(sh - 1.0, (y + 0.5) * yScale - 0.5));
    final y0 = fy.floor(), y1 = math.min(sh - 1, y0 + 1);
    final wy = fy - y0;
    for (var x = 0; x < dw; x++) {
      final fx = math.max(0.0, math.min(sw - 1.0, (x + 0.5) * xScale - 0.5));
      final x0 = fx.floor(), x1 = math.min(sw - 1, x0 + 1);
      final wx = fx - x0;
      final o = 3 * (y * dw + x);
      for (var c = 0; c < 3; c++) {
        final a = src[3 * (y0 * sw + x0) + c] * (1 - wx) + src[3 * (y0 * sw + x1) + c] * wx;
        final b = src[3 * (y1 * sw + x0) + c] * (1 - wx) + src[3 * (y1 * sw + x1) + c] * wx;
        dst[o + c] = _clampInt((a * (1 - wy) + b * wy + 0.5).floor(), 0, 255);
      }
    }
  }
  return dst;
}

/// Bilinear resize of RGB bytes (public for the detail pass).
Uint8List lamaResize(Uint8List src, int sw, int sh, int dw, int dh) => _resizeRgb(src, sw, sh, dw, dh);

/// [lamaDilate] grows the 1s of a mask by [r] pixels.
Uint8List lamaDilate(Uint8List m, int w, int h, int r) => _dilate(m, w, h, r);

/// Average of the 1s in a (2r+1) x (2r+1) window (the picture edge counts as more of the same).
Float32List _boxBlur(Float32List src, int w, int h, int r) {
  final k = 2 * r + 1;
  final tmp = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    final row = y * w;
    var sum = 0.0;
    for (var d = -r; d <= r; d++) {
      sum += src[row + _clampInt(d, 0, w - 1)];
    }
    for (var x = 0; x < w; x++) {
      tmp[row + x] = sum / k;
      sum += src[row + math.min(x + r + 1, w - 1)] - src[row + math.max(x - r, 0)];
    }
  }
  final out = Float32List(w * h);
  for (var x = 0; x < w; x++) {
    var sum = 0.0;
    for (var d = -r; d <= r; d++) {
      sum += tmp[_clampInt(d, 0, h - 1) * w + x];
    }
    for (var y = 0; y < h; y++) {
      out[y * w + x] = sum / k;
      sum += tmp[math.min(y + r + 1, h - 1) * w + x] - tmp[math.max(y - r, 0) * w + x];
    }
  }
  return out;
}

/// The card at its own resolution: the photo exactly as it is, the empty areas from the
/// model (brought up from 512 px). Over the first few pixels of the photo next to the
/// seam the two are mixed, so the seam does not show. Returns opaque straight RGBA.
Uint8List lamaCompose({
  required Uint8List lamaRgb,
  required int workWidth,
  required int workHeight,
  required Uint8List fullRgba,
  required int fullWidth,
  required int fullHeight,
}) {
  final up = _resizeRgb(lamaRgb, workWidth, workHeight, fullWidth, fullHeight);
  final n = fullWidth * fullHeight;
  final hole = Float32List(n);
  for (var p = 0; p < n; p++) {
    if (fullRgba[4 * p + 3] < 250) hole[p] = 1;
  }
  final blurred = _boxBlur(hole, fullWidth, fullHeight, 4);
  final out = Uint8List(n * 4);
  for (var p = 0; p < n; p++) {
    var w = 0.0; // how much of the real photo: 0 in the empty area, 1 away from the seam
    if (hole[p] == 0) w = math.max(0.0, math.min(1.0, 1 - 2 * blurred[p]));
    for (var c = 0; c < 3; c++) {
      final v = up[3 * p + c] * (1 - w) + fullRgba[4 * p + c] * w;
      out[4 * p + c] = _clampInt((v + 0.5).floor(), 0, 255);
    }
    out[4 * p + 3] = 255;
  }
  return out;
}

// ---------------------------------------------------------------------------------------------
// Detail pass: the model is run on 512 px windows of the card at (nearly) its own size, so the
// empty area next to the photo is built with the photo's own sharpness instead of being blown up
// from one 512 px copy of the whole card.
// ---------------------------------------------------------------------------------------------

/// For every pixel marked 1 in [hole] the distance in pixels to the nearest 0 (3-4 chamfer, close
/// to the real distance); 0 for the pixels that are not marked.
Float32List lamaDistance(Uint8List hole, int w, int h) {
  const straight = 1.0, diagonal = 4.0 / 3.0;
  final d = Float32List(w * h);
  for (var p = 0; p < d.length; p++) {
    d[p] = hole[p] == 1 ? 1e9 : 0;
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = y * w + x;
      var v = d[p];
      if (v == 0) continue;
      if (x > 0) v = math.min(v, d[p - 1] + straight);
      if (y > 0) {
        v = math.min(v, d[p - w] + straight);
        if (x > 0) v = math.min(v, d[p - w - 1] + diagonal);
        if (x < w - 1) v = math.min(v, d[p - w + 1] + diagonal);
      }
      d[p] = v;
    }
  }
  for (var y = h - 1; y >= 0; y--) {
    for (var x = w - 1; x >= 0; x--) {
      final p = y * w + x;
      var v = d[p];
      if (v == 0) continue;
      if (x < w - 1) v = math.min(v, d[p + 1] + straight);
      if (y < h - 1) {
        v = math.min(v, d[p + w] + straight);
        if (x < w - 1) v = math.min(v, d[p + w + 1] + diagonal);
        if (x > 0) v = math.min(v, d[p + w - 1] + diagonal);
      }
      d[p] = v;
    }
  }
  return d;
}

/// Where a 512 x 512 window sits on the card (its top left corner; may be negative, the part
/// outside the card is filled by mirroring).
class LamaWindow {
  const LamaWindow(this.x, this.y);

  final int x, y;

  @override
  bool operator ==(Object other) => other is LamaWindow && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'LamaWindow($x, $y)';
}

List<int> _windowStarts(int n) {
  const s = lamaSize;
  if (n <= s) return [(n - s) ~/ 2]; // one window, the card in the middle
  final out = <int>{};
  for (var v = 0; v < n - s; v += 384) {
    out.add(v);
  }
  out.add(n - s);
  return out.toList()..sort();
}

/// How many pixels marked in [todo] lie in the "core" of [win] (not within 32 px of a window edge,
/// unless that edge is the edge of the card); with [clear] they are unmarked.
int _coreCount(Uint8List todo, int w, int h, LamaWindow win, bool clear) {
  const s = lamaSize, margin = 32;
  final top = win.y <= 0 ? 0 : margin;
  final bottom = win.y + s >= h ? 0 : margin;
  final left = win.x <= 0 ? 0 : margin;
  final right = win.x + s >= w ? 0 : margin;
  var count = 0;
  for (var ly = top; ly < s - bottom; ly++) {
    final y = win.y + ly;
    if (y < 0 || y >= h) continue;
    for (var lx = left; lx < s - right; lx++) {
      final x = win.x + lx;
      if (x < 0 || x >= w) continue;
      final p = y * w + x;
      if (todo[p] == 1) {
        count++;
        if (clear) todo[p] = 0;
      }
    }
  }
  return count;
}

/// The windows that cover the pixels marked in [need], fewest first (greedy: always the window that
/// brings in the most new pixels). A window that would bring in fewer than [minPixels] is not run.
List<LamaWindow> lamaPickWindows(
  Uint8List need,
  int w,
  int h, {
  int minPixels = 1500,
  int maxWindows = lamaMaxWindows,
}) {
  final todo = Uint8List.fromList(need);
  final candidates = <LamaWindow>[
    for (final y in _windowStarts(h))
      for (final x in _windowStarts(w)) LamaWindow(x, y),
  ];
  final chosen = <LamaWindow>[];
  while (chosen.length < maxWindows) {
    LamaWindow? best;
    var bestCount = 0;
    for (final c in candidates) {
      if (chosen.contains(c)) continue;
      final n = _coreCount(todo, w, h, c, false);
      if (n > bestCount) {
        best = c;
        bestCount = n;
      }
    }
    if (best == null || bestCount < minPixels) break;
    chosen.add(best);
    _coreCount(todo, w, h, best, true);
  }
  return chosen;
}

/// The model's inputs for one window: [knownRgb] (w x h x 3 bytes, the photo plus the coarse fill
/// far from it) where [mask] is 0, black and masked where it is 1. Outside the card the card is mirrored.
LamaInputs lamaWindowInputs(Uint8List knownRgb, Uint8List mask, int w, int h, LamaWindow win) {
  const s = lamaSize;
  final xs = List<int>.generate(s, (i) => reflectIndex(win.x + i, w));
  final ys = List<int>.generate(s, (i) => reflectIndex(win.y + i, h));
  final image = Float32List(3 * s * s);
  final m = Float32List(s * s);
  for (var y = 0; y < s; y++) {
    for (var x = 0; x < s; x++) {
      final src = ys[y] * w + xs[x];
      final p = y * s + x;
      if (mask[src] == 1) {
        m[p] = 1;
        continue;
      }
      image[p] = knownRgb[3 * src] / 255;
      image[s * s + p] = knownRgb[3 * src + 1] / 255;
      image[2 * s * s + p] = knownRgb[3 * src + 2] / 255;
    }
  }
  return LamaInputs(image: image, mask: m, offsetX: win.x, offsetY: win.y);
}

/// Adds the model's output for [win] (CHW, 0..255) to the running sums [acc] (3 planes of w x h) and
/// [weight] (w x h). The weight falls off towards the window edge, so neighbouring windows blend.
void lamaAccumulate({
  required Float32List out,
  required Float32List acc,
  required Float32List weight,
  required int w,
  required int h,
  required LamaWindow win,
}) {
  const s = lamaSize;
  final n = w * h;
  for (var ly = 0; ly < s; ly++) {
    final y = win.y + ly;
    if (y < 0 || y >= h) continue;
    final ey = math.min(ly, s - 1 - ly);
    for (var lx = 0; lx < s; lx++) {
      final x = win.x + lx;
      if (x < 0 || x >= w) continue;
      final e = math.min(ey, math.min(lx, s - 1 - lx));
      final wt = math.min(1.0, (e + 1) / 64);
      final p = y * w + x;
      for (var c = 0; c < 3; c++) {
        final v = out[c * s * s + ly * s + lx];
        acc[c * n + p] += (v.isNaN ? 0.0 : v) * wt;
      }
      weight[p] += wt;
    }
  }
}

/// The picture after the detail pass as 3 planes (0..255): [knownRgb] everywhere, except in the pixels
/// marked in [band] that a window reached, which get the weighted average of the windows.
Float32List lamaMerge({
  required Uint8List knownRgb,
  required Uint8List band,
  required Float32List acc,
  required Float32List weight,
  required int w,
  required int h,
}) {
  final n = w * h;
  final res = Float32List(3 * n);
  for (var p = 0; p < n; p++) {
    final fromWindows = band[p] == 1 && weight[p] > 1e-3;
    for (var c = 0; c < 3; c++) {
      res[c * n + p] = fromWindows ? acc[c * n + p] / weight[p] : knownRgb[3 * p + c].toDouble();
    }
  }
  return res;
}

/// Pulls the colour of the empty area next to the photo to the colour of the photo. The difference
/// is measured along the seam, smoothed, and fades out over [reach] pixels. [res] is changed in
/// place (3 planes, 0..255); [photoRgb] is w x h x 3 bytes, [dist] is [lamaDistance] of [hole].
void lamaSeamFix(
  Float32List res,
  Uint8List hole,
  Float32List dist,
  Uint8List photoRgb,
  int w,
  int h, {
  double reach = 28,
}) {
  final n = w * h;
  final photo = Float32List(n), seed = Float32List(n);
  for (var p = 0; p < n; p++) {
    if (hole[p] == 0) photo[p] = 1;
    if (hole[p] == 1 && dist[p] <= 1.5) seed[p] = 1;
  }
  final photoShare = _boxBlur(photo, w, h, 3);
  final seedShare = _boxBlur(_boxBlur(seed, w, h, 10), w, h, 10);
  for (var c = 0; c < 3; c++) {
    final masked = Float32List(n);
    for (var p = 0; p < n; p++) {
      if (hole[p] == 0) masked[p] = photoRgb[3 * p + c].toDouble();
    }
    final photoMean = _boxBlur(masked, w, h, 3);
    final diff = Float32List(n);
    for (var p = 0; p < n; p++) {
      if (seed[p] == 1) diff[p] = photoMean[p] / math.max(photoShare[p], 1e-6) - res[c * n + p];
    }
    final smooth = _boxBlur(_boxBlur(diff, w, h, 10), w, h, 10);
    for (var p = 0; p < n; p++) {
      if (hole[p] == 0 || seedShare[p] <= 1e-4) continue;
      final f = math.max(0.0, 1 - dist[p] / reach);
      res[c * n + p] += smooth[p] / seedShare[p] * f * math.sqrt(f);
    }
  }
}

/// 3 planes (0..255) to w x h x 3 bytes.
Uint8List lamaPlanesToRgb(Float32List planes, int n) {
  final rgb = Uint8List(3 * n);
  for (var p = 0; p < n; p++) {
    for (var c = 0; c < 3; c++) {
      rgb[3 * p + c] = _toByte(planes[c * n + p]);
    }
  }
  return rgb;
}
