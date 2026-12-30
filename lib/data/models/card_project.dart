import 'card_style.dart';
import 'card_tag.dart';
import 'photo_fill.dart';
import 'photo_transform.dart';

/// One fan-made card. Photos/logos are referenced by library id, so a project
/// survives when its photo is replaced, removed or deleted from the library.
class CardProject {
  CardProject({
    required this.id,
    this.name = 'New card',
    this.templateId = '', // empty: nothing chosen yet, the card is drawn with the standard template
    this.photoId,
    this.photoTransform = PhotoTransform.identity,
    this.photoFill = PhotoFill.smart,
    this.videoId,
    this.videoStartMs = 0,
    this.videoLengthMs = defaultVideoLengthMs,
    this.videoDurationMs = 0,
    this.videoPosterMs = 0,
    this.fillFileName,
    this.fillSignature,
    this.logoId,
    this.logoScale = 1.0,
    this.logoDx = 0.0,
    this.logoDy = 0.0,
    this.brandScale = 1.0,
    this.modelScale = 1.0,
    this.cardStyle = CardStyle.fan,
    this.showFlag = false,
    this.yearScale = 1.0,
    this.tagScale = 1.0,
    this.brand = '', // the fields of the editor show "Brand" / "Model" as a hint while empty
    this.model = '',
    this.year = '',
    this.country = '',
    this.topSpeed = '',
    this.accel = '',
    this.handling = '',
    this.weight = '',
    this.drive = '',
    this.tyre = '',
    this.carClass = '', // empty: nothing chosen yet, the card is drawn without the class badge
    this.rq = '',
    this.prize = false,
    this.pop3d = false,
    this.watermarkOn = false,
    this.flagWavy = false,
    this.flagDarken = 0,
    this.statsBlurFull = false,
    this.stripeTags = false,
    this.watermark = '',
    this.watermarkLogo = '',
    this.speedLabel = speedLabelDefault,
    this.accelLabel = accelLabelDefault,
    this.handlingLabel = handlingLabelDefault,
    this.bottomText = bottomTextDefault,
    this.driveLabel = driveLabelDefault,
    this.driveValue = '',
    this.favorite = false,
    this.prizeText = defaultPrizeText,
    List<CardTag>? tags,
    DateTime? updatedAt,
  })  : tags = tags ?? <CardTag>[],
        updatedAt = updatedAt ?? DateTime.now();

  /// Longest clip of a video card and the one chosen for a new video.
  static const maxVideoLengthMs = 10000;
  static const defaultVideoLengthMs = 6000;
  static const minVideoLengthMs = 1000;

  static const defaultPrizeText = 'This car is only available by winning certain events.';

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  factory CardProject.create() => CardProject(id: newId());

  String id;
  String name;
  String templateId;
  String? photoId;
  PhotoTransform photoTransform;
  PhotoFill photoFill;

  /// A video card: the video takes the place of the photo ([photoId] is then
  /// null) and is framed with the same [photoTransform]. [videoStartMs] and
  /// [videoLengthMs] are the clip, [videoDurationMs] the whole video, and
  /// [videoPosterMs] the time of the still frame that stands in for the photo
  /// (previews, the home grid, exported pictures).
  String? videoId;
  int videoStartMs;
  int videoLengthMs;
  int videoDurationMs;
  int videoPosterMs;

  bool get hasVideo => videoId != null;

  /// A photo or a video is chosen.
  bool get hasMedia => photoId != null || videoId != null;

  /// The generated content-aware fill and the framing it was made for.
  String? fillFileName;
  String? fillSignature;
  String? logoId;

  /// Logo size inside its slot on the card (1.0 = fit the slot).
  double logoScale;

  /// Logo shift inside its slot, as a fraction of the slot size.
  double logoDx;
  double logoDy;

  /// Per-card size multipliers (1.0 = the template's size). [brandScale] is the
  /// exact brand size; [modelScale] is the largest size the model may have, a long
  /// model is shrunk (or wrapped, in the game style) to fit.
  double brandScale;
  double modelScale;
  double yearScale;
  double tagScale;

  /// Fan-made or official (game) look of the title.
  CardStyle cardStyle;

  /// The flag of [country] behind the country code (if the code has a flag).
  bool showFlag;
  String brand;
  String model;
  String year;
  String country;
  String topSpeed;
  String accel;
  String handling;
  String weight; // only the beta template has a place for it
  String drive;
  String tyre;
  String carClass;
  String rq;

  /// Marked with the star; the Favorites album lists these cards.
  bool favorite;
  bool prize;
  bool pop3d;

  /// The author's mark at the top right.
  bool watermarkOn;

  /// Looks of the country flag.
  bool flagWavy;
  double flagDarken;

  /// Blur the whole stats column, not only behind its panels.
  bool statsBlurFull;

  /// Tags drawn with a side stripe instead of the pill shape.
  bool stripeTags;
  String watermark;

  /// '' is the drawn TD badge, [noWatermarkLogo] none, else a picture in [TagImages].
  String watermarkLogo;
  static const noWatermarkLogo = '-';

  bool get showsWatermark => watermarkOn && watermark.trim().isNotEmpty;

  // The names a new card starts with; the frames have no words of their own.
  static const speedLabelDefault = 'TOP SPEED';
  static const accelLabelDefault = '0-60MPH';
  static const handlingLabelDefault = 'HANDLING';
  static const bottomTextDefault = 'Tyres';
  static const driveLabelDefault = 'DRIVE';

  /// Stat names and the word after the tyre; all editable.
  String speedLabel;
  String accelLabel;
  String handlingLabel;
  String bottomText;
  String driveLabel;

  /// Own big value instead of RWD / FWD / 4WD.
  String driveValue;

  String prizeText;
  /// Tags shown above the card, left to right (ready-made or custom).
  List<CardTag> tags;
  DateTime updatedAt;

  /// A car whose top speed is below 60 mph never reaches 60 mph, the game
  /// then shows N/A instead of the acceleration time.
  /// Identifies the framing a content-aware fill belongs to; a fill is only
  /// used while this still matches.
  String get fillSignatureNow {
    String r(double v) => v.toStringAsFixed(4);
    final t = photoTransform;
    return '$photoId|${r(t.scale)}|${r(t.dx)}|${r(t.dy)}|${r(t.rotation)}';
  }

  bool get accelIsNotApplicable {
    if (speedLabel != speedLabelDefault || accelLabel != accelLabelDefault) return false; // other stats
    final speed = double.tryParse(topSpeed.trim().replaceAll(',', '.'));
    return speed != null && speed < 60;
  }

  String get accelDisplay => accelIsNotApplicable ? 'N/A' : accel;

  /// Takes every editable value from [o] (undo in the editor).
  void restore(CardProject o) {
    name = o.name;
    templateId = o.templateId;
    photoId = o.photoId;
    photoTransform = o.photoTransform;
    photoFill = o.photoFill;
    videoId = o.videoId;
    videoStartMs = o.videoStartMs;
    videoLengthMs = o.videoLengthMs;
    videoDurationMs = o.videoDurationMs;
    videoPosterMs = o.videoPosterMs;
    fillFileName = o.fillFileName;
    fillSignature = o.fillSignature;
    logoId = o.logoId;
    logoScale = o.logoScale;
    logoDx = o.logoDx;
    logoDy = o.logoDy;
    brandScale = o.brandScale;
    modelScale = o.modelScale;
    yearScale = o.yearScale;
    tagScale = o.tagScale;
    cardStyle = o.cardStyle;
    showFlag = o.showFlag;
    brand = o.brand;
    model = o.model;
    year = o.year;
    country = o.country;
    topSpeed = o.topSpeed;
    accel = o.accel;
    handling = o.handling;
    weight = o.weight;
    drive = o.drive;
    tyre = o.tyre;
    carClass = o.carClass;
    rq = o.rq;
    favorite = o.favorite;
    prize = o.prize;
    pop3d = o.pop3d;
    watermarkOn = o.watermarkOn;
    flagWavy = o.flagWavy;
    flagDarken = o.flagDarken;
    statsBlurFull = o.statsBlurFull;
    stripeTags = o.stripeTags;
    watermark = o.watermark;
    watermarkLogo = o.watermarkLogo;
    speedLabel = o.speedLabel;
    accelLabel = o.accelLabel;
    handlingLabel = o.handlingLabel;
    bottomText = o.bottomText;
    driveLabel = o.driveLabel;
    driveValue = o.driveValue;
    prizeText = o.prizeText;
    tags = o.tags;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'templateId': templateId,
        'photoId': photoId,
        'photoTransform': photoTransform.toJson(),
        'photoFill': photoFill.name,
        'videoId': videoId,
        'videoStartMs': videoStartMs,
        'videoLengthMs': videoLengthMs,
        'videoDurationMs': videoDurationMs,
        'videoPosterMs': videoPosterMs,
        'fillFileName': fillFileName,
        'fillSignature': fillSignature,
        'logoId': logoId,
        'logoScale': logoScale,
        'logoDx': logoDx,
        'logoDy': logoDy,
        'brandScale': brandScale,
        'modelScale': modelScale,
        'cardStyle': cardStyle.name,
        'showFlag': showFlag,
        'yearScale': yearScale,
        'tagScale': tagScale,
        'brand': brand,
        'model': model,
        'year': year,
        'country': country,
        'topSpeed': topSpeed,
        'accel': accel,
        'handling': handling,
        'weight': weight,
        'drive': drive,
        'tyre': tyre,
        'carClass': carClass,
        'rq': rq,
        'favorite': favorite,
        'prize': prize,
        'pop3d': pop3d,
        'watermarkOn': watermarkOn,
        'flagWavy': flagWavy,
        'flagDarken': flagDarken,
        'statsBlurFull': statsBlurFull,
        'stripeTags': stripeTags,
        'watermark': watermark,
        'watermarkLogo': watermarkLogo,
        'speedLabel': speedLabel, // written when empty too: cleared is not default
        'accelLabel': accelLabel, // written when empty too: cleared is not default
        'handlingLabel': handlingLabel, // written when empty too: cleared is not default
        'bottomText': bottomText, // written when empty too: cleared is not default
        'driveLabel': driveLabel, // written when empty too: cleared is not default
        if (driveValue.isNotEmpty) 'driveValue': driveValue,
        'prizeText': prizeText,
        'tags': tags.map((t) => t.toJson()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory CardProject.fromJson(Map<String, dynamic> j) {
    String s(String key, String fallback) => (j[key] as String?) ?? fallback;
    final tags = <CardTag>[];
    final rawTags = j['tags'];
    final legacyList = j['tagAssets']; // saved by older versions
    if (rawTags is List) {
      for (final e in rawTags) {
        if (e is Map<String, dynamic>) tags.add(CardTag.fromJson(e));
      }
    } else if (legacyList is List) {
      tags.addAll(legacyList.whereType<String>().map((p) => CardTag(asset: p)));
    } else if (j['tagAsset'] is String) {
      tags.add(CardTag(asset: j['tagAsset'] as String));
    }
    final legacyTitleScale = (j['titleScale'] as num?)?.toDouble() ?? 1.0;
    return CardProject(
      id: j['id'] as String,
      name: s('name', 'New card'),
      templateId: s('templateId', 'standard'),
      photoId: j['photoId'] as String?,
      photoTransform: PhotoTransform.fromJson(j['photoTransform'] as Map<String, dynamic>?),
      photoFill: parsePhotoFill(j['photoFill'] as String?),
      videoId: j['videoId'] as String?,
      videoStartMs: (j['videoStartMs'] as num?)?.toInt() ?? 0,
      videoLengthMs: (j['videoLengthMs'] as num?)?.toInt() ?? defaultVideoLengthMs,
      videoDurationMs: (j['videoDurationMs'] as num?)?.toInt() ?? 0,
      videoPosterMs: (j['videoPosterMs'] as num?)?.toInt() ?? 0,
      fillFileName: j['fillFileName'] as String?,
      fillSignature: j['fillSignature'] as String?,
      logoId: j['logoId'] as String?,
      logoScale: (j['logoScale'] as num?)?.toDouble() ?? 1.0,
      logoDx: (j['logoDx'] as num?)?.toDouble() ?? 0.0,
      logoDy: (j['logoDy'] as num?)?.toDouble() ?? 0.0,
      // Cards saved before brand and model were split have one `titleScale`.
      brandScale: (j['brandScale'] as num?)?.toDouble() ?? legacyTitleScale,
      modelScale: (j['modelScale'] as num?)?.toDouble() ?? legacyTitleScale,
      cardStyle: parseCardStyle(j['cardStyle'] as String?),
      showFlag: j['showFlag'] as bool? ?? false,
      yearScale: (j['yearScale'] as num?)?.toDouble() ?? 1.0,
      tagScale: (j['tagScale'] as num?)?.toDouble() ?? 1.0,
      brand: s('brand', ''),
      model: s('model', ''),
      year: s('year', ''),
      country: s('country', ''),
      topSpeed: s('topSpeed', ''),
      accel: s('accel', ''),
      handling: s('handling', ''),
      weight: s('weight', ''),
      drive: s('drive', 'RWD'),
      tyre: s('tyre', 'Standard'),
      carClass: s('carClass', 'B'),
      rq: s('rq', ''),
      favorite: j['favorite'] as bool? ?? false,
      prize: (j['prize'] as bool?) ?? false,
      pop3d: (j['pop3d'] as bool?) ?? false,
      watermarkOn: (j['watermarkOn'] as bool?) ?? false,
      flagWavy: (j['flagWavy'] as bool?) ?? false,
      flagDarken: (j['flagDarken'] as num?)?.toDouble() ?? 0,
      statsBlurFull: (j['statsBlurFull'] as bool?) ?? false,
      stripeTags: (j['stripeTags'] as bool?) ?? false,
      watermark: (j['watermark'] as String?) ?? '',
      watermarkLogo: (j['watermarkLogo'] as String?) ?? '',
      speedLabel: (j['speedLabel'] as String?) ?? speedLabelDefault,
      accelLabel: (j['accelLabel'] as String?) ?? accelLabelDefault,
      handlingLabel: (j['handlingLabel'] as String?) ?? handlingLabelDefault,
      bottomText: (j['bottomText'] as String?) ?? bottomTextDefault,
      driveLabel: (j['driveLabel'] as String?) ?? driveLabelDefault,
      driveValue: (j['driveValue'] as String?) ?? '',
      prizeText: s('prizeText', defaultPrizeText),
      tags: tags,
      updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? ''),
    );
  }
}
