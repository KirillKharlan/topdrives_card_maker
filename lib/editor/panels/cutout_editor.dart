import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../photo_fill/cutout.dart';

class _Stroke {
  _Stroke(this.add, this.width, Offset start) : points = [start];
  final bool add;
  final double width; // in photo pixels
  final List<Offset> points;
}

/// Touch up the 3D cut-out by hand: one finger paints, two fingers zoom and move.
class CutoutEditor extends StatefulWidget {
  const CutoutEditor({super.key, required this.photo});

  final File photo;

  @override
  State<CutoutEditor> createState() => _CutoutEditorState();
}

class _CutoutEditorState extends State<CutoutEditor> {
  ui.Image? _photo;
  ui.Image? _cut;
  final _strokes = <_Stroke>[];
  _Stroke? _current;
  bool _add = true;
  bool _saving = false;
  double _brush = 24; // on screen
  double? _scale;
  Offset _offset = Offset.zero;
  double _startScale = 1;
  Offset _anchor = Offset.zero; // photo point under the fingers

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<ui.Image> _decode(File file) async {
    final codec = await ui.instantiateImageCodec(await file.readAsBytes(),
        targetWidth: 2048, allowUpscaling: false);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }

  Future<void> _load() async {
    final photo = await _decode(widget.photo);
    final cut = await _decode(cutoutFileFor(widget.photo));
    if (!mounted) return;
    setState(() {
      _photo = photo;
      _cut = cut;
    });
  }

  @override
  void dispose() {
    _photo?.dispose();
    _cut?.dispose();
    super.dispose();
  }

  Offset _toPhoto(Offset p) => (p - _offset) / _scale!;

  Future<void> _save() async {
    setState(() => _saving = true);
    final photo = _photo!;
    final recorder = ui.PictureRecorder();
    _paintCut(Canvas(recorder), photo, _cut!, _strokes);
    final picture = recorder.endRecording();
    final image = await picture.toImage(photo.width, photo.height);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    final file = cutoutFileFor(widget.photo);
    await file.writeAsBytes(png!.buffer.asUint8List(), flush: true);
    await FileImage(file).evict();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo, cut = _cut;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cut-out'),
        actions: [
          IconButton(
            icon: const Icon(Icons.undo),
            onPressed: _strokes.isEmpty ? null : () => setState(_strokes.removeLast),
          ),
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: cut == null || _saving ? null : _save,
          ),
        ],
      ),
      body: photo == null || cut == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(child: LayoutBuilder(builder: (context, box) => _canvas(box.biggest, photo, cut))),
                SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: true, label: Text('Add')),
                          ButtonSegment(value: false, label: Text('Erase')),
                        ],
                        selected: {_add},
                        onSelectionChanged: (v) => setState(() => _add = v.first),
                      ),
                      Expanded(
                        child: Slider(
                          min: 4,
                          max: 80,
                          value: _brush,
                          onChanged: (v) => setState(() => _brush = v),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _canvas(Size size, ui.Image photo, ui.Image cut) {
    if (_scale == null) {
      final fit = math.min(size.width / photo.width, size.height / photo.height);
      _scale = fit;
      _offset = Offset((size.width - photo.width * fit) / 2, (size.height - photo.height * fit) / 2);
    }
    return GestureDetector(
      onScaleStart: (d) {
        _startScale = _scale!;
        _anchor = _toPhoto(d.localFocalPoint);
        if (d.pointerCount == 1) {
          _current = _Stroke(_add, _brush / _scale!, _anchor);
          setState(() => _strokes.add(_current!));
        }
      },
      onScaleUpdate: (d) {
        setState(() {
          if (d.pointerCount == 1) {
            _current?.points.add(_toPhoto(d.localFocalPoint));
            return;
          }
          // A second finger: it was a zoom, not a short stroke.
          if (_current != null && _current!.points.length < 8) _strokes.remove(_current);
          _current = null;
          _scale = (_startScale * d.scale).clamp(0.05, 12.0);
          _offset = d.localFocalPoint - _anchor * _scale!;
        });
      },
      onScaleEnd: (_) => _current = null,
      child: ClipRect(
        child: CustomPaint(size: size, painter: _EditorPainter(photo, cut, _strokes, _scale!, _offset)),
      ),
    );
  }
}

/// The cut-out with the strokes applied, in photo pixels.
void _paintCut(Canvas canvas, ui.Image photo, ui.Image cut, List<_Stroke> strokes) {
  final bounds = Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble());
  canvas.saveLayer(bounds, Paint());
  canvas.clipRect(bounds);
  canvas.drawImageRect(cut, Rect.fromLTWH(0, 0, cut.width.toDouble(), cut.height.toDouble()), bounds, Paint());
  final shader = ImageShader(photo, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage);
  for (final s in strokes) {
    final paint = Paint()
      ..strokeWidth = s.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (s.add) {
      paint.shader = shader;
    } else {
      paint.blendMode = BlendMode.clear;
    }
    final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
    for (final p in s.points) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
  }
  canvas.restore();
}

class _EditorPainter extends CustomPainter {
  _EditorPainter(this.photo, this.cut, this.strokes, this.scale, this.offset);

  final ui.Image photo;
  final ui.Image cut;
  final List<_Stroke> strokes;
  final double scale;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    canvas.drawImage(photo, Offset.zero, Paint()..color = const Color(0x55000000));
    _paintCut(canvas, photo, cut, strokes);
  }

  @override
  bool shouldRepaint(_EditorPainter old) => true;
}
