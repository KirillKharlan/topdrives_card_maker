import 'package:flutter/material.dart';

import '../../data/models/card_project.dart';
import '../../data/tag_images.dart';
import '../../templates/template_spec.dart';
import 'custom_tag_view.dart';
import 'watermark_badge.dart';
import '../../templates/tag_styles.dart';
import 'stripe_tag_view.dart';

/// Tags above the card, side by side (wrapping to a new line if they do not
/// fit the card width).
class TagStrip extends StatelessWidget {
  const TagStrip({super.key, required this.project, required this.template});

  final CardProject project;
  final TemplateSpec template;

  @override
  Widget build(BuildContext context) {
    final ex = template.extras;
    return SizedBox(
      width: template.width,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          ex.tagPaddingLeft,
          ex.tagPaddingTop,
          ex.tagPaddingLeft,
          ex.tagPaddingBottom,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
          spacing: ex.tagGap,
          runSpacing: ex.tagGap,
          children: [
            for (final tag in project.tags)
              if (project.stripeTags && !tag.isImage && (tag.isCustom || tagStyles.containsKey(tag.asset)))
                StripeTagView(
                  text: tag.isCustom ? tag.text ?? '' : tagStyles[tag.asset]!.$1,
                  colorValue: tag.isCustom ? tag.colorValue ?? 0xFFF2C21B : tagStyles[tag.asset]!.$2,
                  height: ex.tagHeight * project.tagScale,
                )
              else if (tag.isCustom)
                CustomTagView(
                  text: tag.text ?? '',
                  colorValue: tag.colorValue ?? 0xFFF2C21B,
                  height: ex.tagHeight * project.tagScale,
                )
              else if (tag.isImage)
                Image.file(
                  TagImages.fileOf(tag.image!)!,
                  height: ex.tagHeight * project.tagScale,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                )
              else
                Image.asset(
                  tag.asset!,
                  height: ex.tagHeight * project.tagScale,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
          ],
        ),
            ),
            if (project.showsWatermark) ...[
              SizedBox(width: ex.tagGap),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: template.width * 0.42),
                child: WatermarkBadge(
                  nick: project.watermark.trim(),
                  logo: project.watermarkLogo,
                  height: ex.tagHeight * project.tagScale,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
