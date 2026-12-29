import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/card_project.dart';
import '../../data/tag_images.dart';
import 'custom_tag_view.dart';

/// The author's mark at the top right: a dark red tag with the nick and a round "TD" badge.
class WatermarkBadge extends StatelessWidget {
  const WatermarkBadge({super.key, required this.nick, required this.height, this.logo = ''});

  final String nick;
  final double height;
  final String logo; // see CardProject.watermarkLogo

  static const _border = Color(0xFF7E1214);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: EdgeInsets.only(
          left: height * 0.33, right: height * (logo == CardProject.noWatermarkLogo ? 0.33 : 0.17)),
      decoration: BoxDecoration(
        color: CustomTagView.fillFor(_border.toARGB32()),
        border: Border.all(color: _border, width: height * 0.08),
        borderRadius: BorderRadius.circular(height * 0.38),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              nick,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: TextScaler.noScaling,
              style: CustomTagView.labelStyle(height),
            ),
          ),
          if (logo != CardProject.noWatermarkLogo) ...[
            SizedBox(width: height * 0.12),
            _icon(),
          ],
        ],
      ),
    );
  }

  Widget _icon() {
    final file = logo.isEmpty ? null : TagImages.fileOf(logo);
    if (file == null) return _drawn();
    return ClipOval(
      child: Image.file(
        file,
        width: height * 0.68,
        height: height * 0.68,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => _drawn(),
      ),
    );
  }

  Widget _drawn() => CustomPaint(
            size: Size.square(height * 0.68),
            painter: _Ring(),
            child: SizedBox.square(
              dimension: height * 0.68,
              child: Center(
                child: Text(
                  'TD',
                  textScaler: TextScaler.noScaling,
                  style: CustomTagView.labelStyle(height)
                      .copyWith(fontSize: height * 0.27, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          );
}

/// A red ring open on the right, like a "C" around the letters.
class _Ring extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.14;
    canvas.drawArc(
      (Offset.zero & size).deflate(stroke / 2),
      math.pi * 0.22,
      math.pi * 1.56,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = const Color(0xFFC8202A),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}
