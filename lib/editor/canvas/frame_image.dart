import 'package:flutter/material.dart';

/// Where a word printed on the frame is, and a clean row of the frame to cover it with.
typedef FramePatch = ({Rect area, double cleanRow});

const speedPatch = (area: Rect.fromLTRB(1075, 212, 1332, 262), cleanRow: 268.0);
const accelPatch = (area: Rect.fromLTRB(1075, 394, 1332, 444), cleanRow: 450.0);
const handlingPatch = (area: Rect.fromLTRB(1075, 576, 1332, 627), cleanRow: 632.0);
const driveValuePatch = (area: Rect.fromLTRB(1075, 670, 1332, 754), cleanRow: 664.0);
const drivePatch = (area: Rect.fromLTRB(1075, 757, 1332, 812), cleanRow: 754.0);
const tyresPatch = (area: Rect.fromLTRB(944, 760, 1058, 818), cleanRow: 752.0);

/// The frame picture, with the printed words under [patches] painted over.
class FrameImage extends StatelessWidget {
  const FrameImage({super.key, required this.asset, required this.patches, this.cacheWidth});

  final String asset;
  final List<FramePatch> patches;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      asset,
      cacheWidth: cacheWidth,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
    );
    if (patches.isEmpty) return image;
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipPath(clipper: _Holes(patches), child: image),
        // A two-unit row of the frame stretched over the word keeps the panel's look.
        for (final p in patches)
          ClipRect(
            clipper: _Area(p.area),
            child: Transform(
              transform: Matrix4(1, 0, 0, 0, 0, p.area.height / 2, 0, 0, 0, 0, 1, 0, 0,
                  p.area.top - p.cleanRow * p.area.height / 2, 0, 1),
              child: image,
            ),
          ),
      ],
    );
  }
}

class _Holes extends CustomClipper<Path> {
  const _Holes(this.patches);
  final List<FramePatch> patches;

  @override
  Path getClip(Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    for (final p in patches) {
      path.addRect(p.area);
    }
    return path;
  }

  @override
  bool shouldReclip(_Holes old) => true;
}

class _Area extends CustomClipper<Rect> {
  const _Area(this.area);
  final Rect area;

  @override
  Rect getClip(Size size) => area;

  @override
  bool shouldReclip(_Area old) => old.area != area;
}
