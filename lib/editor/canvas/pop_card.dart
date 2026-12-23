import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/models/card_project.dart';
import '../../photo_fill/cutout.dart';
import 'pop_layer.dart';

/// A card without tags (lists, album covers) with its 3D car, kept inside the card.
Widget popCard(Widget card, CardProject project, File? photo, double width, double height) {
  if (!project.pop3d || project.hasVideo || photo == null) return card;
  final cutout = cutoutFileFor(photo);
  if (!cutout.existsSync()) return card;
  return ClipRect(
    child: Stack(
      children: [
        card,
        Positioned(
          left: 0,
          top: -PopLayer.overflow,
          width: width,
          height: PopLayer.overflow + height,
          child: PopLayer(file: cutout, transform: project.photoTransform, card: Size(width, height)),
        ),
      ],
    ),
  );
}
