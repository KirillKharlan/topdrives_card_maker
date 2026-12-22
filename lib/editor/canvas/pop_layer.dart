import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/photo_transform.dart';

/// The cut-out car drawn again over the whole card (all but the class / RQ plate) and above it.
class PopLayer extends StatelessWidget {
  const PopLayer({super.key, required this.file, required this.transform, required this.card, required this.coverSize});

  static const overflow = 160.0;

  final File file;
  final PhotoTransform transform;
  final Size card;

  /// The photo's size when it just covers the card.
  final Size? coverSize;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ClipPath(
          clipper: const _AroundPlate(),
          child: Transform.translate(
            offset: const Offset(0, overflow),
            child: Align(
              alignment: Alignment.topLeft,
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: card.width,
                maxWidth: card.width,
                minHeight: card.height,
                maxHeight: card.height,
                child: _moved(),
              ),
            ),
          ),
        ),
      );

  // Same placement as paintPhoto: cover, then zoom and turn about the centre, then shift.
  Widget _moved() {
    final t = transform.clamped();
    return Transform.translate(
      offset: Offset(t.dx * card.width, t.dy * card.height),
      child: Transform.rotate(
        angle: t.rotation,
        child: Transform.scale(
          scale: math.max(t.scale, 0.01),
          child: OverflowBox(
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: Image(
              image: FileImage(file),
              gaplessPlayback: true,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              // A tight box of the card with BoxFit.cover would cut the car off.
              width: coverSize?.width,
              height: coverSize?.height,
              fit: BoxFit.fill,
            ),
          ),
        ),
      ),
    );
  }
}

/// Everything on the card and above it except the class / RQ plate (bottom left),
/// in the card units of the standard template.
class _AroundPlate extends CustomClipper<Path> {
  const _AroundPlate();

  @override
  Path getClip(Size size) {
    const top = PopLayer.overflow;
    final card = Path()
      ..addRRect(RRect.fromRectAndCorners(Offset.zero & size,
          bottomLeft: const Radius.circular(30), bottomRight: const Radius.circular(30)));
    final plate = Path()
      ..moveTo(0, top + 446)
      ..lineTo(141, top + 471)
      ..lineTo(141, size.height)
      ..lineTo(0, size.height)
      ..close();
    return Path.combine(PathOperation.difference, card, plate);
  }

  @override
  bool shouldReclip(_AroundPlate old) => false;
}
