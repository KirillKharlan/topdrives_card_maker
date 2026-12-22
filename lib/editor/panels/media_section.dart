import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/iso_countries.dart';
import '../../data/models/card_project.dart';
import '../../data/models/media_item.dart';
import '../../data/models/photo_fill.dart';
import '../../data/models/photo_transform.dart';
import '../../logo_editor/logo_editor_screen.dart';
import '../../logo_editor/logo_trimmer.dart';
import '../../ui/library/library_screen.dart';
import '../../video/video_frames.dart';
import '../canvas/logo_tile.dart';
import '../editor_controller.dart';
import '../photo_move_mode.dart';
import 'brand_logo_picker.dart';
import 'fill_engine_row.dart';
import 'pop3d_row.dart';
import 'section_card.dart';

/// Car photo or video (library, gallery, remove, zoom, clip) and brand logo.
class MediaSection extends StatelessWidget {
  const MediaSection({super.key, required this.controller});

  final EditorController controller;

  /// One press of an arrow button moves the photo by this fraction of the card.
  static const double _nudgeStep = 0.001;

  /// A position slider (the photo centre from the card centre, in card sizes) with
  /// two arrow buttons for single steps. Near the middle the slider snaps to 0.
  Widget _shiftRow({
    required IconData icon,
    required double value,
    required ValueChanged<double> onChanged,
    required IconData backIcon,
    required String backTooltip,
    required VoidCallback onBack,
    required IconData forwardIcon,
    required String forwardTooltip,
    required VoidCallback onForward,
  }) {
    return Row(
      children: [
        Icon(icon),
        Expanded(
          child: Slider(
            value: value.clamp(-PhotoTransform.maxShift, PhotoTransform.maxShift).toDouble(),
            min: -PhotoTransform.maxShift,
            max: PhotoTransform.maxShift,
            onChanged: onChanged,
          ),
        ),
        IconButton(tooltip: backTooltip, icon: Icon(backIcon), onPressed: onBack),
        IconButton(tooltip: forwardTooltip, icon: Icon(forwardIcon), onPressed: onForward),
      ],
    );
  }

  Future<void> _photoFromLibrary(BuildContext context) async {
    final item = await Navigator.push<MediaItem>(
      context,
      MaterialPageRoute(
        builder: (_) => LibraryScreen.photos(controller.store, pickMode: true),
      ),
    );
    if (item != null) controller.setPhoto(item.id);
  }

  Future<void> _photoFromGallery() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final item = await controller.store.photos.addFromPath(file.path);
    controller.setPhoto(item.id);
  }

  /// Picks a video: it is copied into the app, a still frame (the first one) is
  /// saved next to it and stands in for the photo everywhere except the live
  /// preview.
  Future<void> _videoFromGallery(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (picked == null) return;
    final videos = controller.store.videos;
    MediaItem? item;
    try {
      item = await videos.addFromPath(picked.path, defaultExt: '.mp4');
      final file = videos.fileOf(item.id)!;
      await VideoFrames.extract(
        video: file,
        timeMs: 0,
        out: videos.sideFile(item.id, '.poster-0.jpg')!,
      );
      final durationMs = await VideoFrames.durationMs(file);
      if (durationMs <= 0) throw StateError('the video has no length');
      controller.setVideo(item.id, durationMs: durationMs);
    } catch (e) {
      if (item != null) await videos.delete(item.id);
      messenger.showSnackBar(SnackBar(content: Text('Could not use this video: $e')));
    }
  }

  static String _seconds(int ms) => (ms / 1000).toStringAsFixed(1);

  Future<void> _logoFromLibrary(BuildContext context) async {
    final item = await Navigator.push<MediaItem>(
      context,
      MaterialPageRoute(
        builder: (_) => LibraryScreen.logos(controller.store, pickMode: true),
      ),
    );
    if (item != null) controller.setLogo(item.id);
  }

  /// A logo of the built-in brand catalog. It is copied into the logo library like any other
  /// logo; the Brand text is set to the brand of the folder the logo came from.
  Future<void> _logoFromCatalog(BuildContext context) async {
    final choice = await showBrandLogoPicker(context, controller.store);
    if (choice == null) return;
    final item = await controller.store.logos.addFromBytes(await choice.version.readBytes());
    controller.setLogo(item.id);
    // The Brand text follows the folder the logo came from. If it already says that brand (only the
    // capitals or accents differ) the person's spelling is kept.
    final current = controller.project.brand;
    if (IsoCountries.fold(current.trim()) != IsoCountries.fold(choice.brand.name.trim())) {
      controller.update((x) => x.brand = choice.brand.name);
    }
  }

  Future<void> _logoFromGallery() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final item = await controller.store.logos.addFromPath(file.path);
    controller.setLogo(item.id);
  }

  /// Opens the background remover; the result is saved as a NEW logo in the
  /// library (the original stays untouched) and selected for this card.
  Future<void> _removeLogoBackground(BuildContext context) async {
    final file = controller.logoFile;
    if (file == null) return;
    final png = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(builder: (_) => LogoEditorScreen(file: file)),
    );
    if (png == null) return;
    final item = await controller.store.logos.addFromBytes(png);
    controller.setLogo(item.id);
  }

  /// Cuts the empty margins off the logo picture (so the logo itself sits in the
  /// middle of its slot). The result is saved as a new logo; the original stays.
  Future<void> _autoCenterLogo(BuildContext context) async {
    final file = controller.logoFile;
    if (file == null) return;
    final png = await trimLogoMargins(file);
    if (!context.mounted) return;
    if (png == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The logo has no extra margins to trim.')),
      );
      return;
    }
    final item = await controller.store.logos.addFromBytes(png);
    controller.setLogo(item.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = controller.project;
    final hasPhoto = p.hasMedia;
    final hasLogo = p.logoId != null;
    final logoFile = controller.logoFile;
    final logoSlot = controller.template.logo;

    return Column(
      children: [
        SectionCard(
          title: 'Car photo or video',
          children: [
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _photoFromLibrary(context),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(hasPhoto ? 'Replace (library)' : 'Library'),
                ),
                OutlinedButton.icon(
                  onPressed: _photoFromGallery,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('From gallery'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _videoFromGallery(context),
                  icon: const Icon(Icons.video_library_outlined),
                  label: Text(p.hasVideo ? 'Replace video' : 'Video'),
                ),
                if (hasPhoto)
                  OutlinedButton.icon(
                    onPressed: () => controller.setPhoto(null),
                    icon: const Icon(Icons.hide_image_outlined),
                    label: const Text('Remove'),
                  ),
              ],
            ),
            if (p.hasVideo) ...[
              const SizedBox(height: 8),
              Text(
                'Video clip: ${_seconds(p.videoStartMs)} to '
                '${_seconds(p.videoStartMs + p.videoLengthMs)} s '
                'of ${_seconds(p.videoDurationMs)} s. It plays in a loop in the preview.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Row(
                children: [
                  const SizedBox(width: 64, child: Text('Start')),
                  Expanded(
                    child: Slider(
                      value: p.videoStartMs.toDouble(),
                      min: 0,
                      max: (p.videoDurationMs - p.videoLengthMs).clamp(1, 1 << 30).toDouble(),
                      onChanged: p.videoDurationMs - p.videoLengthMs <= 0
                          ? null
                          : (v) => controller.setVideoClip(startMs: v.round()),
                      onChangeEnd: (_) => controller.refreshVideoPoster(),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 64, child: Text('Length')),
                  Expanded(
                    child: Slider(
                      value: p.videoLengthMs.toDouble(),
                      min: math.min(CardProject.minVideoLengthMs, p.videoDurationMs).toDouble(),
                      max: math.min(CardProject.maxVideoLengthMs, p.videoDurationMs).toDouble(),
                      onChanged: math.min(CardProject.maxVideoLengthMs, p.videoDurationMs) <=
                              math.min(CardProject.minVideoLengthMs, p.videoDurationMs)
                          ? null
                          : (v) => controller.setVideoClip(lengthMs: v.round()),
                      onChangeEnd: (_) => controller.refreshVideoPoster(),
                    ),
                  ),
                ],
              ),
            ],
            if (hasPhoto) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.zoom_in),
                  Expanded(
                    child: Slider(
                      value: p.photoTransform.scale
                          .clamp(PhotoTransform.minScale, PhotoTransform.maxScale)
                          .toDouble(),
                      min: PhotoTransform.minScale,
                      max: PhotoTransform.maxScale,
                      onChanged: controller.setPhotoScale,
                    ),
                  ),
                  TextButton(
                    onPressed: controller.resetPhotoTransform,
                    child: const Text('Reset'),
                  ),
                ],
              ),
              Row(
                children: [
                  const Icon(Icons.rotate_right),
                  Expanded(
                    child: Slider(
                      value: radiansToDegrees(p.photoTransform.rotation)
                          .clamp(-180.0, 180.0)
                          .toDouble(),
                      min: -180,
                      max: 180,
                      onChanged: (v) => controller.setPhotoRotation(degreesToRadians(v)),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Rotate left 90°',
                    icon: const Icon(Icons.rotate_90_degrees_ccw),
                    onPressed: () => controller.rotatePhotoBy(degreesToRadians(-90)),
                  ),
                  IconButton(
                    tooltip: 'Rotate right 90°',
                    icon: const Icon(Icons.rotate_90_degrees_cw),
                    onPressed: () => controller.rotatePhotoBy(degreesToRadians(90)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Drag the photo:', style: Theme.of(context).textTheme.bodySmall),
              Wrap(
                spacing: 8,
                children: [
                  for (final mode in PhotoMoveMode.values)
                    ChoiceChip(
                      label: Text(mode.label),
                      selected: controller.moveMode == mode,
                      onSelected: (_) => controller.setMoveMode(mode),
                    ),
                ],
              ),
              _shiftRow(
                icon: Icons.swap_horiz,
                value: p.photoTransform.dx,
                onChanged: (v) => controller.setPhotoShift(dx: v),
                backIcon: Icons.arrow_left,
                backTooltip: 'Nudge left',
                onBack: () => controller.nudgePhoto(dx: -_nudgeStep),
                forwardIcon: Icons.arrow_right,
                forwardTooltip: 'Nudge right',
                onForward: () => controller.nudgePhoto(dx: _nudgeStep),
              ),
              _shiftRow(
                icon: Icons.swap_vert,
                value: p.photoTransform.dy,
                onChanged: (v) => controller.setPhotoShift(dy: v),
                backIcon: Icons.arrow_drop_up,
                backTooltip: 'Nudge up',
                onBack: () => controller.nudgePhoto(dy: -_nudgeStep),
                forwardIcon: Icons.arrow_drop_down,
                forwardTooltip: 'Nudge down',
                onForward: () => controller.nudgePhoto(dy: _nudgeStep),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: (p.photoTransform.dx == 0 && p.photoTransform.dy == 0)
                      ? null
                      : controller.resetPhotoPosition,
                  icon: const Icon(Icons.center_focus_strong),
                  label: const Text('Reset position'),
                ),
              ),
              const SizedBox(height: 4),
              Text('Empty areas (photo does not reach the card edges):',
                  style: Theme.of(context).textTheme.bodySmall),
              Wrap(
                spacing: 8,
                children: [
                  // The generated fill cannot follow a moving picture.
                  for (final fill in PhotoFill.values)
                    if (!(p.hasVideo && fill == PhotoFill.smart))
                      ChoiceChip(
                      label: Text(fill.label),
                      selected: p.photoFill == fill,
                      onSelected: (_) => controller.setPhotoFill(fill),
                    ),
                ],
              ),
              if (p.photoFill == PhotoFill.smart && !p.hasVideo) ...[
                const SizedBox(height: 4),
                FillEngineRow(settings: controller.store.settings),
                Pop3dRow(controller: controller),
                const SizedBox(height: 4),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: controller.generatingFill
                          ? null
                          : () async {
                              final message = await controller.generateSmartFill();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(message)));
                              }
                            },
                      icon: controller.generatingFill
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome),
                      label: Text(controller.generatingFill ? 'Filling…' : 'Generate fill'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        controller.fillIsCurrent
                            ? 'Fill is up to date.'
                            : controller.hasGeneratedFill
                                ? 'The framing changed: generate the fill again (until then the mirror mode is shown).'
                                : 'Set the framing first, then press Generate fill (takes a few seconds).',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Text(
                'Drag, pinch and twist (two fingers) on the card to frame the photo or video. '
                'Where the photo ends before the card edge, the gap is filled automatically.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
        SectionCard(
          title: 'Brand logo',
          children: [
            if (hasLogo && logoFile != null) ...[
              // Same size ratio as the logo slot on the card, so what you see
              // here is what ends up on the card.
              Center(
                child: GestureDetector(
                  // Drag the logo inside its slot.
                  onPanUpdate: (d) {
                    final factor = 220 / logoSlot.w;
                    controller.moveLogoBy(
                      d.delta.dx / factor / logoSlot.w,
                      d.delta.dy / factor / logoSlot.h,
                    );
                  },
                  child: SizedBox(
                  width: 220,
                  child: FittedBox(
                    child: SizedBox(
                      width: logoSlot.w,
                      height: logoSlot.h,
                      child: ColoredBox(
                        color: const Color(0xFF4B4339),
                        child: LogoTile(
                          file: logoFile,
                          scale: p.logoScale,
                          padding: logoSlot.padding,
                          dx: p.logoDx,
                          dy: p.logoDy,
                        ),
                      ),
                    ),
                  ),
                ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Drag the logo to centre it, use the slider for its size.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.photo_size_select_large),
                  Expanded(
                    child: Slider(
                      value: p.logoScale.clamp(0.3, 2.5).toDouble(),
                      min: 0.3,
                      max: 2.5,
                      onChanged: controller.setLogoScale,
                    ),
                  ),
                  TextButton(
                    onPressed: controller.resetLogoFraming,
                    child: const Text('Reset'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _logoFromLibrary(context),
                  icon: const Icon(Icons.shield_outlined),
                  label: Text(hasLogo ? 'Replace (library)' : 'Library'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _logoFromCatalog(context),
                  icon: const Icon(Icons.directions_car_outlined),
                  label: const Text('Brand catalog'),
                ),
                OutlinedButton.icon(
                  onPressed: _logoFromGallery,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('From gallery'),
                ),
                if (hasLogo)
                  OutlinedButton.icon(
                    onPressed: () => _removeLogoBackground(context),
                    icon: const Icon(Icons.auto_fix_high),
                    label: const Text('Remove background'),
                  ),
                if (hasLogo)
                  OutlinedButton.icon(
                    onPressed: () => _autoCenterLogo(context),
                    icon: const Icon(Icons.center_focus_strong_outlined),
                    label: const Text('Trim margins'),
                  ),
                if (hasLogo)
                  OutlinedButton.icon(
                    onPressed: () => controller.setLogo(null),
                    icon: const Icon(Icons.hide_image_outlined),
                    label: const Text('Remove'),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
