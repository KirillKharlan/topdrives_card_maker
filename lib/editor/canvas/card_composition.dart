import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/models/card_project.dart';
import '../../templates/template_spec.dart';
import '../../photo_fill/cutout.dart';
import 'card_view.dart';
import 'pop_layer.dart';
import 'prize_strip.dart';
import 'tag_strip.dart';

/// Tag (top) + card + prize marker (bottom) on a dark backdrop, like a game
/// screenshot. [fullKey] captures everything, [cardKey] only the card
/// (transparent rounded corners).
class CardComposition extends StatelessWidget {
  const CardComposition({
    super.key,
    required this.project,
    required this.template,
    this.photoFile,
    this.logoFile,
    this.fillFile,
    this.videoLayer,
    this.liveVideo = false,
    this.photoMaxWidth = 2600,
    this.cardKey,
    this.fullKey,
  });

  final CardProject project;
  final TemplateSpec template;
  final File? photoFile;
  final File? logoFile;
  final File? fillFile;
  final Widget? videoLayer;
  final bool liveVideo;

  /// Width the photo is decoded at (a higher value only while a sharp export is made).
  final int photoMaxWidth;
  final GlobalKey? cardKey;
  final GlobalKey? fullKey;

  @override
  Widget build(BuildContext context) {
    final card = Size(template.width, template.height);
    final cutout = project.pop3d && !project.hasVideo && photoFile != null
        ? cutoutFileFor(photoFile!)
        : null;
    final cover = cutout == null ? null : coverSizeOf(cutout, card);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: RepaintBoundary(
        key: fullKey,
        child: SizedBox(
          width: template.width,
          child: ColoredBox(
            color: template.extras.backdrop,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (project.tags.isNotEmpty || project.showsWatermark)
                  TagStrip(project: project, template: template),
                if (cover != null && project.tags.isEmpty && !project.showsWatermark)
                  const SizedBox(height: PopLayer.overflow),
                RepaintBoundary(
                  key: cardKey,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CardView(
                        project: project,
                        template: template,
                        photoFile: photoFile,
                        logoFile: logoFile,
                        fillFile: fillFile,
                        videoLayer: videoLayer,
                        photoMaxWidth: photoMaxWidth,
                        liveVideo: liveVideo,
                      ),
                      if (cover != null)
                        Positioned(
                          left: 0,
                          top: -PopLayer.overflow,
                          width: card.width,
                          height: PopLayer.overflow + card.height,
                          child: PopLayer(
                            file: cutout!,
                            transform: project.photoTransform,
                            card: card,
                          ),
                        ),
                    ],
                  ),
                ),
                if (project.prize)
                  PrizeStrip(project: project, template: template),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
