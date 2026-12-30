import 'package:flutter/material.dart';

import 'custom_tag_view.dart';

/// A tag with a coloured stripe on its left side and a thin border.
class StripeTagView extends StatelessWidget {
  const StripeTagView({super.key, required this.text, required this.colorValue, required this.height});

  final String text;
  final int colorValue;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = Color(colorValue);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height * 0.17),
      child: Container(
        height: height,
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: color.withValues(alpha: 0.55), width: height * 0.035),
          borderRadius: BorderRadius.circular(height * 0.17),
        ),
        color: CustomTagView.fillFor(colorValue),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: height * 0.16, height: height, color: color),
            Padding(
              padding: EdgeInsets.only(left: height * 0.36, right: height * 0.4),
              child: Text(
                text,
                maxLines: 1,
                softWrap: false,
                textScaler: TextScaler.noScaling,
                style: CustomTagView.labelStyle(height),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
