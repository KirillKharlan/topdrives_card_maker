import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'iso_countries.dart';
import 'models/card_project.dart';
import 'models/showrum_data.dart';

/// A problem found while making the ShowRUm file of a card. A blocking one keeps the card out of the ZIP.
class ShowrumIssue {
  const ShowrumIssue(this.message, {this.blocking = true});

  final String message;
  final bool blocking;
}

/// Which picture goes into the ZIP: the whole card as the app draws it (the game cuts the photo out of it, so
/// the framing, zoom and filled background carry over) or the original photo.
enum ShowrumPhotoMode { template, photo }

/// The ShowRUm manifest (card.json) of one card, made from the card, its Physics block and its ShowRUm block,
/// and everything that is wrong with it.
class ShowrumCard {
  ShowrumCard({
    required this.project,
    required this.externalId,
    required this.json,
    required this.issues,
    required this.photoMode,
    required this.hasLogo,
  });

  final CardProject project;
  final String externalId;
  final Map<String, dynamic> json;
  final List<ShowrumIssue> issues;
  final ShowrumPhotoMode photoMode;
  final bool hasLogo;

  bool get ready => !issues.any((i) => i.blocking);

  String get title {
    final text = '${project.brand} ${project.model}'.trim();
    return text.isEmpty ? project.name : text;
  }
}

/// What goes into one folder of the pack.
class ShowrumFiles {
  ShowrumFiles({required this.folder, required this.json, required this.photo, this.logo});

  final String folder;
  final Map<String, dynamic> json;
  final Uint8List photo;
  final Uint8List? logo;

  int get bytes => photo.length + (logo?.length ?? 0) + jsonUtf8().length;

  List<int> jsonUtf8() => utf8.encode(ShowrumBuilder.encodeJson(json));
}

/// Turns a card into the ShowRUm format (see "ShowRUm ZIP card manifest v1") and checks the same rules
/// as the schema of the game.
class ShowrumBuilder {
  ShowrumBuilder._();

  static const defaultSource = 'friend-app';
  static const maxCards = 50;
  static const maxZipBytes = 100 * 1024 * 1024;
  static const maxCardBytes = 20 * 1024 * 1024;
  static const maxUnpackedBytes = 200 * 1024 * 1024;

  /// The tyre types the app knows but the game does not accept yet.
  static const unsupportedTyres = {'Drag', 'Formula', 'StockCar', 'Truck'};

  static final _sourcePattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,39}$');
  static final _idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{0,95}$');

  static bool validSource(String text) => _sourcePattern.hasMatch(text);
  static bool validExternalId(String text) => _idPattern.hasMatch(text);

  static const _encoder = JsonEncoder.withIndent('  ');

  static String encodeJson(Map<String, dynamic> json) => _encoder.convert(json);

  // ---- ids and names

  /// Lower case letters and digits separated by single dashes.
  static String slug(String text) => IsoCountries.fold(text.trim())
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  static int? parseYear(String text) {
    final t = text.trim();
    final v = int.tryParse(t);
    if (v == null) return null;
    final year = t.length <= 2 ? (v <= 27 ? 2000 + v : 1900 + v) : v;
    return year >= 1886 && year <= 2100 ? year : null;
  }

  /// A new id for a car: brand, model and year, and a number when that is taken ([taken] = ids in use).
  static String makeExternalId(CardProject p, Set<String> taken) {
    final year = parseYear(p.year);
    var base = [slug(p.brand), slug(p.model), if (year != null) '$year'].where((s) => s.isNotEmpty).join('-');
    if (base.isEmpty) base = 'card';
    if (base.length > 90) base = base.substring(0, 90).replaceAll(RegExp(r'-+$'), '');
    var id = base;
    var n = 2;
    while (taken.contains(id)) {
      id = '$base-${n++}';
    }
    return id;
  }

  /// Folder names of the cards in the pack ("cards/<name>/"): the external ids, with dots turned into dashes.
  static List<String> folderNames(List<String> externalIds) {
    final used = <String>{};
    final out = <String>[];
    for (final id in externalIds) {
      var base = id.replaceAll('.', '-');
      if (base.length > 60) base = base.substring(0, 60);
      var name = base;
      var n = 2;
      while (used.contains(name)) {
        name = '$base-${n++}';
      }
      used.add(name);
      out.add(name);
    }
    return out;
  }

  // ---- numbers

  static double? number(String text) {
    final t = text.trim().replaceAll(',', '.');
    if (t.isEmpty) return null;
    final v = double.tryParse(t);
    return v == null || v.isNaN || v.isInfinite ? null : v;
  }

  /// 1380.0 -> 1380, 6.4 stays 6.4.
  static num tidy(double v) =>
      v == v.roundToDouble() && v.abs() < 1e15 ? v.toInt() : double.parse(v.toStringAsFixed(3));

  static const _tierOfClass = {'D': 1, 'C': 2, 'B': 3, 'A': 4, 'S': 5};

  // ---- the manifest

  static ShowrumCard build(
    CardProject p, {
    required String source,
    required String externalId,
    required bool betaTemplate,
    required bool hasLogo,
  }) {
    final issues = <ShowrumIssue>[];
    void error(String message) => issues.add(ShowrumIssue(message));
    void warn(String message) => issues.add(ShowrumIssue(message, blocking: false));
    final phys = p.physics;
    final sr = p.showrum;

    if (!validSource(source)) error('The source code "$source" is not allowed (a-z, 0-9, _ and -, up to 40 characters).');
    if (!validExternalId(externalId)) error('The external id "$externalId" is not allowed.');

    final manufacturer = p.brand.trim();
    final model = p.model.trim();
    if (manufacturer.isEmpty) error('Brand is empty.');
    if (model.isEmpty) error('Model is empty.');
    if (manufacturer.length > 100) error('Brand is longer than 100 characters.');
    if (model.length > 100) error('Model is longer than 100 characters.');

    final year = parseYear(p.year);
    if (year == null) error('Year must be a number from 1886 to 2100 (two digits are read as 19xx or 20xx).');

    final country = (sr['country'].isNotEmpty ? sr['country'] : p.country).trim().toUpperCase();
    if (!ShowrumData.countries.contains(country)) {
      error(country.isEmpty
          ? 'Country is empty.'
          : 'Country "$country" is not accepted by ShowRUm yet (${ShowrumData.countries.join(', ')}). '
              'Pick one in the ShowRUm block.');
    }

    final body = int.tryParse(sr['bodyStyle']);
    if (body == null || !ShowrumData.bodyStyles.containsKey('$body')) error('Choose the body style in the ShowRUm block.');

    final drive = switch (p.drive.trim().toUpperCase()) {
      'FWD' => 'FWD',
      'RWD' => 'RWD',
      'AWD' || '4WD' => 'AWD',
      _ => '',
    };
    if (drive.isEmpty) error('Drive must be FWD, RWD or 4WD (it is "${p.drive}").');

    final tyreChoice = sr['tyres'].isNotEmpty ? sr['tyres'] : phys['tyreType'];
    if (tyreChoice.isEmpty) {
      error('Choose the tyres (ShowRUm block, or Physics > Tyre type).');
    } else if (unsupportedTyres.contains(tyreChoice)) {
      error('The tyre type $tyreChoice is not accepted by the game yet. Pick one of ${ShowrumData.tyres.join(', ')} '
          'in the ShowRUm block, or leave this car out of the ZIP.');
    } else if (!ShowrumData.tyres.contains(tyreChoice)) {
      error('Unknown tyre type "$tyreChoice".');
    }

    int? tier = sr['tier'].isNotEmpty ? int.tryParse(sr['tier']) : _tierOfClass[p.carClass.trim().toUpperCase()];
    if (tier == null) {
      error(sr['tier'].isNotEmpty
          ? 'Tier must be 1 to 5.'
          : 'Class "${p.carClass}" has no tier (S, A, B, C, D = 5 ... 1). Choose the tier in the ShowRUm block.');
    }

    final rq = int.tryParse(p.rq.trim());
    if (rq == null || rq < 1 || rq > 99) error('RQ must be a whole number from 1 to 99.');

    // ---- stats
    final stats = <String, dynamic>{};
    final topSpeed = number(p.topSpeed);
    if (topSpeed == null || topSpeed <= 60) {
      error('Top speed (mph) must be a number above 60.');
    } else {
      stats['topSpeedMph'] = tidy(topSpeed);
    }

    // acceleration: the point 1 of Physics when it is filled in, else the 0-60 of the card
    final accel = <String, dynamic>{};
    double? primarySpeed, primarySeconds;
    final p1Speed = number(phys['m_accelPoint1Speed']);
    final p1Time = number(phys['m_accelPoint1Time']);
    if (p1Speed != null || p1Time != null) {
      if (p1Speed == null || p1Time == null) {
        error('Accel point 1 (Physics) needs both the speed and the time.');
      } else if (p1Speed != 60 && p1Speed != 62) {
        error('Accel point 1 speed must be 60 or 62 mph (it is ${tidy(p1Speed)}).');
      } else {
        primarySpeed = p1Speed;
        primarySeconds = p1Time;
      }
    } else {
      final zeroTo60 = number(p.accel);
      if (zeroTo60 == null) {
        error('Fill in 0-60 on the card (or Accel point 1 in Physics).');
      } else {
        primarySpeed = 60;
        primarySeconds = zeroTo60;
      }
    }
    if (primarySpeed != null && primarySeconds != null) {
      if (primarySeconds <= 0 || primarySeconds >= 120) {
        error('The acceleration time must be above 0 and below 120 seconds.');
      } else {
        accel['primary'] = {'speedMph': tidy(primarySpeed), 'seconds': tidy(primarySeconds)};
      }
    }
    final p2Speed = number(phys['m_accelPoint2Speed']);
    final p2Time = number(phys['m_accelPoint2Time']);
    double? lastPointSeconds = primarySeconds;
    if (p2Speed != null || p2Time != null) {
      if (p2Speed == null || p2Time == null) {
        error('Accel point 2 (Physics) needs both the speed and the time.');
      } else if (p2Speed != 70 && p2Speed != 100) {
        error('Accel point 2 speed must be 70 or 100 mph (it is ${tidy(p2Speed)}).');
      } else if (primarySpeed != null && p2Speed <= primarySpeed) {
        error('Accel point 2 must be at a higher speed than point 1.');
      } else if (topSpeed != null && p2Speed > topSpeed) {
        error('Accel point 2 speed is above the top speed.');
      } else if (primarySeconds != null && p2Time <= primarySeconds) {
        error('Accel point 2 must take longer than point 1.');
      } else if (p2Time >= 120) {
        error('The acceleration time must be below 120 seconds.');
      } else {
        accel['secondary'] = {'speedMph': tidy(p2Speed), 'seconds': tidy(p2Time)};
        lastPointSeconds = p2Time;
      }
    }
    stats['acceleration'] = accel;

    double? positive(String label, double? v, {String? where}) {
      if (v == null || v <= 0) {
        error('$label must be a number above 0${where == null ? '' : ' ($where)'}.');
        return null;
      }
      return v;
    }

    final hp = positive('Engine power', number(phys['m_horsepower']), where: 'Physics');
    if (hp != null) stats['powerHp'] = tidy(hp);
    final torque = positive('Torque', number(phys['m_torque']), where: 'Physics');
    if (torque != null) stats['torqueNm'] = tidy(torque);

    final physMass = number(phys['m_mass']);
    final mass = positive('Mass', physMass ?? number(p.weight), where: 'Physics, or the weight of the card');
    if (mass != null) stats['massKg'] = tidy(mass);

    var handling = number(phys['m_handling']);
    if (handling == null) {
      handling = number(p.handling);
      if (handling != null) warn("Handling is taken from the card's Grip (Physics > Handling is empty).");
    }
    if (handling == null || handling < 1 || handling > 100) {
      error('Handling must be a number from 1 to 100 (Physics > Handling).');
    } else {
      stats['handling'] = tidy(handling);
    }

    final braking = positive('Braking 60 to 0 mph (seconds)', number(sr['brakingSeconds']), where: 'ShowRUm block');
    if (braking != null) stats['braking60to0Seconds'] = tidy(braking);

    final toTop = number(phys['m_timeToTopSpeed']);
    if (phys['m_timeToTopSpeed'].isNotEmpty) {
      if (toTop == null || toTop <= 0) {
        error('Time to top speed must be a number above 0.');
      } else if (lastPointSeconds != null && toTop < lastPointSeconds) {
        error('Time to top speed can not be shorter than the last acceleration point.');
      } else {
        stats['timeToTopSpeedSeconds'] = tidy(toTop);
      }
    }

    switch (phys['m_groundClearance'].toLowerCase()) {
      case 'low' || 'medium' || 'high':
        stats['clearanceLevel'] = phys['m_groundClearance'].toLowerCase();
      case '':
        break;
      default:
        error('Ground clearance must be Low, Medium or High.');
    }

    void size(String key, String label, double max) {
      final text = sr[key];
      if (text.isEmpty) return;
      final v = number(text);
      if (v == null || v < 1 || v > max) {
        error('$label must be a number from 1 to ${max.toInt()}.');
      } else {
        stats[key] = tidy(v);
      }
    }

    size('lengthMm', 'Length (mm)', 20000);
    size('widthMm', 'Width (mm)', 5000);
    if (sr['lengthMm'].isEmpty && sr['widthMm'].isEmpty) {
      warn('Length and width are empty (ShowRUm block): the game uses them for the size requirements of the career.');
    }

    // ---- the picture
    final mode = sr['photoMode'] == 'photo'
        ? ShowrumPhotoMode.photo
        : sr['photoMode'] == 'template'
            ? ShowrumPhotoMode.template
            : (betaTemplate ? ShowrumPhotoMode.template : ShowrumPhotoMode.photo);
    if (mode == ShowrumPhotoMode.template && !betaTemplate) {
      warn('The card picture is only made for the beta template: the game cuts the photo out of the layout of the '
          'original game card. With this template choose "Original photo" in the ShowRUm block.');
    }

    final json = <String, dynamic>{
      'schemaVersion': 1,
      'source': source,
      'externalId': externalId,
      'manufacturer': manufacturer,
      'model': model,
      'year': year ?? 0,
      'countryCode': country,
      'bodyStyleCode': body ?? 0,
      'drive': drive,
      'tyres': tyreChoice,
      'tier': tier ?? 0,
      'rq': rq ?? 0,
      'stats': stats,
      'assets': {
        'photo': 'media/car.png',
        'photoType': mode == ShowrumPhotoMode.template ? 'card-template' : 'photo',
        if (hasLogo) 'logo': 'media/logo.png',
      },
    };
    return ShowrumCard(
      project: p,
      externalId: externalId,
      json: json,
      issues: issues,
      photoMode: mode,
      hasLogo: hasLogo,
    );
  }

  /// Things that are wrong with the whole selection (not with one card). Empty when it is fine.
  static List<String> packProblems(List<ShowrumCard> cards) {
    final problems = <String>[];
    if (cards.length > maxCards) {
      problems.add('A ZIP holds at most $maxCards cars; ${cards.length} are ready. Export them in parts.');
    }
    final seen = <String>{};
    for (final c in cards) {
      if (!seen.add('${c.json['source']}/${c.externalId}')) {
        problems.add('Two cars have the id ${c.externalId}.');
      }
    }
    return problems;
  }

  // ---- the ZIP

  /// pack.json and cards/<folder>/card.json + media/car.png (+ media/logo.png) for every car.
  static List<int> zip(List<ShowrumFiles> cards) {
    final archive = Archive();
    void add(String name, List<int> bytes) => archive.addFile(ArchiveFile(name, bytes.length, bytes));
    final pack = {
      'schemaVersion': 1,
      'cards': [for (final c in cards) 'cards/${c.folder}/card.json'],
    };
    add('pack.json', utf8.encode(encodeJson(pack)));
    for (final c in cards) {
      add('cards/${c.folder}/card.json', c.jsonUtf8());
      add('cards/${c.folder}/media/car.png', c.photo);
      final logo = c.logo;
      if (logo != null) add('cards/${c.folder}/media/logo.png', logo);
    }
    final bytes = ZipEncoder().encode(archive);
    if (bytes == null) throw StateError('could not pack the zip');
    return bytes;
  }
}
