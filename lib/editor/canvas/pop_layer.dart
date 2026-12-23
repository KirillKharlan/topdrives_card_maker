import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../data/models/photo_transform.dart';

/// The cut-out car painted over the whole card (all but the class / RQ plate)
/// and [overflow] card units above it.
class PopLayer extends StatefulWidget {
  const PopLayer({super.key, required this.file, required this.transform, required this.card});

  static const overflow = 160.0;

  final File file;
  final PhotoTransform transform;
  final Size card;

  @override
  State<PopLayer> createState() => _PopLayerState();
}

class _PopLayerState extends State<PopLayer> {
  ImageStream? _stream;
  ImageInfo? _info;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    if (!mounted) return info.dispose();
    setState(() {
      _info?.dispose();
      _info = info;
    });
  }, onError: (e, _) => debugPrint('3D cut-out: $e'));

  void _resolve() {
    final next = FileImage(widget.file).resolve(createLocalImageConfiguration(context));
    if (next.completer == _stream?.completer) return;
    _stream?.removeListener(_listener);
    _stream = next..addListener(_listener);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(PopLayer old) {
    super.didUpdateWidget(old);
    _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _info?.image;
    if (image == null) return const SizedBox.expand();
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PopPainter(image, widget.transform, widget.card),
      ),
    );
  }
}

class _PopPainter extends CustomPainter {
  const _PopPainter(this.image, this.transform, this.card);

  final ui.Image image;
  final PhotoTransform transform;
  final Size card;

  @override
  void paint(Canvas canvas, Size size) {
    final t = transform.clamped();
    canvas.save();
    canvas.translate(0, PopLayer.overflow);

    // Everything on the card and above it except the class / RQ plate (bottom left).
    final area = Path()
      ..addRRect(RRect.fromLTRBAndCorners(0, -PopLayer.overflow, card.width, card.height,
          bottomLeft: const Radius.circular(30), bottomRight: const Radius.circular(30)));
    final plate = Path()
      ..moveTo(0, 446)
      ..lineTo(141, 471)
      ..lineTo(141, card.height)
      ..lineTo(0, card.height)
      ..close();
    canvas.clipPath(Path.combine(PathOperation.difference, area, plate));

    // Same placement as paintPhoto.
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final k = math.max(card.width / iw, card.height / ih) * t.scale;
    canvas.translate(card.width * (0.5 + t.dx), card.height * (0.5 + t.dy));
    canvas.rotate(t.rotation);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, iw, ih),
      Rect.fromCenter(center: Offset.zero, width: iw * k, height: ih * k),
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PopPainter old) =>
      old.image != image || old.transform != transform || old.card != card;
}
