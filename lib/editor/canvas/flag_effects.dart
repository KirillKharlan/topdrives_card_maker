import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../data/country_flags.dart';
import '../../data/iso_countries.dart';
import '../../templates/template_spec.dart';

/// The country flag with its optional looks: waving like cloth and darkened.
class FlagEffects extends StatefulWidget {
  const FlagEffects({super.key, required this.code, required this.spec, required this.wavy, required this.darken});

  final String code;
  final FlagSpec spec;
  final bool wavy;
  final double darken; // 0 = as it is, 1 = black

  @override
  State<FlagEffects> createState() => _FlagEffectsState();
}

class _FlagEffectsState extends State<FlagEffects> {
  ui.Image? _image;
  ImageInfo? _info;
  ImageStream? _stream;
  String? _code;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    if (!mounted) return info.dispose();
    setState(() {
      _info?.dispose();
      _info = info;
      _image = info.image;
    });
  }, onError: (e, _) => debugPrint('Flag ${widget.code}: $e'));

  void _load() {
    if (_code == widget.code) return;
    _code = widget.code;
    _stream?.removeListener(_listener);
    _stream = null;
    _info?.dispose();
    _info = null;
    _image = null;
    if (!CountryFlags.hasPainted(widget.code) && IsoCountries.has(widget.code)) {
      _stream = AssetImage(IsoCountries.assetPath(widget.code))
          .resolve(createLocalImageConfiguration(context))
        ..addListener(_listener);
    } else {
      // A flag painted by code: keep a picture of it, so it can be bent.
      final recorder = ui.PictureRecorder();
      CountryFlags.paint(Canvas(recorder), const Rect.fromLTWH(0, 0, 300, 196), widget.code);
      final picture = recorder.endRecording();
      _image = picture.toImageSync(300, 196);
      picture.dispose();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(FlagEffects old) {
    super.didUpdateWidget(old);
    _load();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.expand();
    return IgnorePointer(
      child: CustomPaint(size: Size.infinite, painter: _Cloth(image, widget.spec, widget.wavy, widget.darken)),
    );
  }
}

class _Cloth extends CustomPainter {
  _Cloth(this.image, this.spec, this.wavy, this.darken);

  final ui.Image image;
  final FlagSpec spec;
  final bool wavy;
  final double darken;

  static const _cols = 48, _rows = 18;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = Path()..addPolygon(spec.points, true);
    final bounds = shape.getBounds();
    final amp = wavy ? bounds.height * 0.06 : 0.0;
    // A little bigger than the block, so the waves leave no gaps at its edges.
    final area = Rect.fromLTRB(bounds.left, bounds.top - amp, bounds.right, bounds.bottom + amp);
    final points = <Offset>[], texture = <Offset>[];
    final colors = <Color>[], shine = <Color>[];
    for (var j = 0; j <= _rows; j++) {
      for (var i = 0; i <= _cols; i++) {
        final u = i / _cols, v = j / _rows;
        // Soft diagonal folds, and finer ones across them like on silk.
        final phase = 2 * math.pi * (1.35 * u + 0.55 * v);
        final fine = 2 * math.pi * (2.9 * u - 1.1 * v) + 1.7;
        points.add(Offset(area.left + u * area.width, area.top + v * area.height + amp * math.sin(phase)));
        texture.add(Offset(u * image.width, v * image.height));
        // Folds: lighter on the side facing the light, darker on the other.
        final light =
            (wavy ? 0.86 + 0.12 * math.cos(phase) + 0.05 * math.cos(fine) : 1.0) * (1 - darken);
        final glint = 0.14 * math.pow(math.max(0.0, math.cos(phase - 0.55)), 6) +
            0.06 * math.pow(math.max(0.0, math.cos(fine)), 8);
        shine.add(Color.fromARGB((glint * (1 - darken) * 255).round(), 255, 255, 255));
        final g = (light.clamp(0.0, 1.0) * 255).round();
        colors.add(Color.fromARGB(255, g, g, g));
      }
    }
    final indices = <int>[];
    for (var j = 0; j < _rows; j++) {
      for (var i = 0; i < _cols; i++) {
        final a = j * (_cols + 1) + i, b = a + _cols + 1;
        indices.addAll([a, a + 1, b, a + 1, b + 1, b]);
      }
    }
    canvas.save();
    canvas.clipPath(shape);
    canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(255, 255, 255, spec.opacity));
    canvas.drawVertices(
      ui.Vertices(VertexMode.triangles, points, textureCoordinates: texture, colors: colors, indices: indices),
      BlendMode.modulate,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..shader = ImageShader(image, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage),
    );
    if (wavy) {
      // Highlights on the crests of the folds.
      canvas.drawVertices(
        ui.Vertices(VertexMode.triangles, points, colors: shine, indices: indices),
        BlendMode.dst,
        Paint(),
      );
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Cloth old) =>
      old.image != image || old.spec != spec || old.wavy != wavy || old.darken != darken;
}
