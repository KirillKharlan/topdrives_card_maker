import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../templates/template_registry.dart';
import '../../templates/template_spec.dart';
import '../models/card_project.dart';
import '../models/photo_fill.dart';
import '../tag_images.dart';
import 'album_repository.dart';
import 'custom_logo_repository.dart';
import 'fill_store.dart';
import 'media_library.dart';
import 'project_repository.dart';
import 'settings_repository.dart';

/// Single entry point to everything stored on the device.
class AppStore {
  AppStore._();

  final photos = MediaLibrary('photos');
  final logos = MediaLibrary('logos');
  final videos = MediaLibrary('videos');
  final fills = FillStore();
  final projects = ProjectRepository();
  final albums = AlbumRepository();
  final customLogos = CustomLogoRepository();
  final settings = SettingsRepository();
  final Map<String, TemplateSpec> templates = {};

  /// [onStep] reports what is being loaded, so a stuck start-up can be located.
  static Future<AppStore> open({void Function(String step)? onStep}) async {
    void step(String text) => onStep?.call(text);

    final store = AppStore._();
    step('Opening app storage…');
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory('${docs.path}/card_maker');
    await root.create(recursive: true);
    step('Loading car photos…');
    await store.photos.init(root);
    step('Loading logos…');
    await store.logos.init(root);
    step('Loading videos…');
    await store.videos.init(root);
    await TagImages.init(root);
    await store.fills.init(root);
    step('Loading cards…');
    await store.projects.init(root);
    step('Loading albums…');
    await store.albums.init(root);
    step('Loading brand logos…');
    await store.customLogos.init(root);
    step('Loading settings…');
    await store.settings.init(root);
    step('Loading templates…');
    store.templates.addAll(await TemplateRegistry.loadAll());
    return store;
  }

  TemplateSpec templateFor(CardProject project) =>
      templates[project.templateId] ?? templates['standard'] ?? templates.values.first;

  /// The generated content-aware fill for [project], if it exists and still
  /// matches the current framing.
  File? smartFillFor(CardProject project) {
    final name = project.fillFileName;
    if (project.photoFill != PhotoFill.smart || name == null) return null;
    if (project.fillSignature != project.fillSignatureNow) return null;
    final file = fills.fileOf(name);
    return file.existsSync() ? file : null;
  }

  /// The picture that stands in for the car photo: the photo itself, or for a
  /// video card the still frame of the video.
  File? photoFileFor(CardProject project) {
    if (project.photoId != null) return photos.fileOf(project.photoId);
    final id = project.videoId;
    if (id == null) return null;
    final poster = videos.sideFile(id, '.poster-${project.videoPosterMs}.jpg');
    return (poster != null && poster.existsSync()) ? poster : null;
  }

  /// Deletes a video from the library once no card uses it any more.
  Future<void> releaseVideo(String? id) async {
    if (id == null || projects.countUsingVideo(id) > 0) return;
    await videos.delete(id);
  }

  Future<void> deleteProject(CardProject project) async {
    await fills.delete(project.fillFileName);
    await projects.delete(project.id);
    await albums.removeCardEverywhere(project.id);
    await releaseVideo(project.videoId);
  }

  /// A copy of the card; it stays in the same albums as the original.
  Future<CardProject> duplicateProject(CardProject source) async {
    final copy = await projects.duplicate(source);
    await albums.addCopyOf(source.id, copy.id);
    return copy;
  }

  Future<void> deletePhoto(String id) async {
    await projects.detachPhoto(id);
    await photos.delete(id);
  }

  Future<void> deleteLogo(String id) async {
    await projects.detachLogo(id);
    await logos.delete(id);
  }
}
