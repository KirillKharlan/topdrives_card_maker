import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/photo_transform.dart';

/// The cut-out car drawn again over the card's header and above the card.
class PopLayer extends StatelessWidget {
  const PopLayer({super.key, required this.file, required this.transform, required this.card, required this.header, required this.coverSize});

  static const overflow = 160.0;
  static const _right = 1062 / 1338; // the year / country box stays on top

  final File file;
  final PhotoTransform transform;
  final Size card;
  final double header;

  /// The photo's size when it just covers the card.
  final Size? coverSize;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ClipRect(
          clipper: _Area(card.width * _right, overflow + header),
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
              frameBuilder: (_, child, __, ___) => child,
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

class _Area extends CustomClipper<Rect> {
  const _Area(this.width, this.height);
  final double width;
  final double height;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, width, height);

  @override
  bool shouldReclip(_Area old) => old.width != width || old.height != height;
}
