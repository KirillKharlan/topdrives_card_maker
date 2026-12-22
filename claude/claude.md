# Card Maker (Top Drives fan cards) — project notes for Claude

Offline Flutter app (Android, built as APK by GitHub Actions) for making fan-made cards in the style
of the mobile game Top Drives (Hutch Games). The user writes Russian; answer in Russian. Code,
identifiers and UI strings are English.

## Working rules that proved necessary
- The assistant's sandbox has **no Flutter/Dart**. Nothing can be compiled or run here. After every
  change: check bracket balance, check that named arguments of every call match the declaration
  (a mismatched `file:` vs `photo:` once broke the CI build), and say clearly that the code was not run.
- Algorithms are prototyped in Python/C first (PatchMatch fill, crop maths), then ported to Dart.
- The user replaces the **whole project** from the zip. Partial replacement caused a crash once
  (new Dart code + old `assets/templates/standard.json`). The template parser has defaults for new keys.
- Measure, don't guess: compare the user's screenshots with the game's card in the same scale
  (normalise both to card units 1338x828, then measure text bounding boxes). Reference images the
  user supplied: the game card, and a Photoshop fan card that players consider good.
- UI text and defaults the user explicitly chose: no WISHLIST / "TAP TO FLIP"; stat fields start empty
  except Brand/Model placeholders; 0-60 shows `N/A` when top speed < 60; tags may be several, custom
  tags are saved to a library and sorted alphabetically with the ready-made ones.

## Layout of the repository
```
lib/
  main.dart, bootstrap.dart      start-up screen with step names / error text (diagnostics)
  app.dart
  core/                          constants, theme, layout_tweaks (global tyre-name offset)
  data/models/                   CardProject, CardTag, MediaItem, PhotoTransform, PhotoFill
  data/repositories/             AppStore (entry point), MediaLibrary (photos, logos), ProjectRepository,
                                 SettingsRepository (countries, custom tags, tyre offset), FillStore
  templates/                     TemplateSpec (parsed from assets/templates/standard.json), registry, tag catalog
  editor/                        EditorScreen, EditorController (autosave, gestures)
    canvas/                      CardView, CardComposition, PhotoLayer/PhotoPainter, FieldText, LogoTile,
                                 TagStrip, CustomTagView, PrizeStrip, PreviewPane
    panels/                      media, text, sizes, options, extras (tags + prize), tag picker, tag editor
    export/                      CardExporter (PNG, cropped photo), export sheet
  logo_editor/                   background removal (flood fill), margin trimming, RgbaImage
  photo_fill/                    content-aware fill (PatchMatch), FillService, photo decoder
  update/                        update check against GitHub Releases, about/fine-tune dialog
  ui/                            home grid, library screen, dialogs
assets/ templates/standard.json, frames/, overlays/prize_car.png, tags/ (76 PNG), fonts/ (Roboto Condensed)
tool/patch_android.py            CI: manifest permissions + app name
.github/workflows/build-apk.yml  CI build, sign, release
claude/claude.md                 this file
```

## Rendering model
- A card is drawn at **1338 x 828 "card units"** (template size). Everything is positioned in these units
  and scaled by `FittedBox` on screen. Export captures a `RepaintBoundary` at pixelRatio 1.
- Layers, bottom to top: background colour, photo (`PhotoLayer`), frosted-glass `BackdropFilter`
  regions (`blurRegions`, `blurSigma` in the JSON), class frame PNG, logo, text fields.
  Tag strip is above the card, prize marker below it, both on a black backdrop (`CardComposition`).
- All card text ignores the phone's font scale (`TextScaler.noScaling`) and is multiplied by the template's
  `textScale` (0.9, an empirical calibration). Per-card multipliers: `titleScale`, `yearScale`, `tagScale`.
- Title (brand + model) is NOT a `FieldRect`: `TitleText` (title_text.dart) draws brand (bold, fixed size) and model
  (regular, fits the rest of the line) on one baseline with `TextPainter`. Two looks per card (`CardProject.cardStyle`):
  `fan` and `game`. A look changes ONLY text sizes and the prize-marker position (user's explicit definition); wrapping of a
  long model is the same in both: shrink on one line down to `twoLineScale`, then wrap to 2 lines (brand centred between).
  Brand and model are centred by cap height on one line (not baseline-aligned), also when the brand is scaled.
  Numbers in `standard.json` `titleStyles` / `prizeStyles.game`, measured from screenshots (fan 64.5, game brand 44 / model 46
  card units, baselines 68 / 62; game prize: trophy circle left 70, diameter 74, text left 173, two lines pitch 42.4).
  Fan two-line size (`twoLineScale` 0.7) is an estimate, there is no fan reference with two lines. Fan prize = `extras.prize*`.
  Per-card `brandScale` / `modelScale` (modelScale = maximum size). Old `titleScale` is read as both on load.
- Text fields: `FieldRect` (x, y, w, h, size, align). Text is vertically centred and shrinks to fit
  (`FittedBox.scaleDown`). Optional `baseline` anchors text on an exact baseline (used for the tyre name).
- Font: Roboto Condensed Regular/Bold only. "Medium" looks are faked by drawing text twice (fill +
  thin outline via `foreground` paint): prize text and custom tags.
- Frames: rarity frames (`common` ... `ultra_rare`, 2400x1494) mapped to class letters in the JSON
  (S legendary, A epic, B ultra_rare, C super_rare, D rare, E uncommon, F common). Old `S..F.png` are
  kept untouched and unused. The word "Tyres" is part of the frames; the tyre NAME is drawn before it,
  right-aligned, baseline 800.3 and cap height matched to the baked letter T. A user slider in the ⓘ dialog
  (`LayoutTweaks.tyreNameOffset`) nudges it by eye.
- Drive: frames contain only "WD"; the app draws the first character (R / F / 4).

## Beta template (assets/templates/beta.json)
- Size 1280x797 (the beta game cards), frames `assets/frames/beta/{S,A,B,C,D,none}.png` at 2400x1494, made by `tool/make_beta_frames.py` (redraws the
  geometry measured on the 597x372 pictures the user sent; only the wrench icon is copied from one of them). Class colours: S yellow, A purple, B blue,
  C green, D grey (my guess at the letters, only the JSON keys decide). `none` = neutral dark badge (no class colour).
- Template features added for it: `TemplateSpec.hasField(key)`, `.classes` (frame keys without `none`, in S..F order), `.classColors` (tint of the class chips),
  `.fieldLabels` (editor name of a field, e.g. handling -> "Grip"). New `CardProject.weight` (`fields.weight` in the JSON; the editor shows the Weight field only
  when the template has it). `fields.tyre` is absent in beta: card_view skips it and options_section hides the Tyres card. Fields use exact `baseline`s.
- Export "High" is `2400 / template.width` (export_sheet.dart), not a fixed 2400/1338. Registered in `TemplateRegistry._ids` and `pubspec.yaml` (assets/frames/beta/).
- The bars above the RQ block of the game card (how far the car is upgraded) are NOT drawn: not wanted.

## New card defaults
- `CardProject` defaults: templateId, carClass, country, drive, tyre, brand, model are all `''` (the name stays "New card"). Empty template -> `AppStore.templateFor`
  falls back to `standard`; empty class -> `card_view.dart` draws `frames['none']` (the frame WITHOUT the class badge, generated by `tool/make_noclass_frames.py`
  from the B frame; registered as key `none` in both template JSONs); empty brand/model draw nothing (the form fields show their label as a hint).
  Template and class chips deselect on a second tap. `fromJson` keeps old fallbacks only for keys missing in old files.

## Tags from photo / save tags to the phone
- `CardTag` has three kinds: `asset` (bundled PNG), `image` (+ `text` = its name; file name in `<docs>/card_maker/tag_images`, see `lib/data/tag_images.dart`),
  and text tags (`isCustom`). `TagStrip` draws image tags with `Image.file`. My tags (settings.json `customTags`) can hold image tags too.
- `lib/editor/panels/tag_tools.dart`: `createTagFromPhoto` (image_picker -> name dialog -> optional LogoEditorScreen background removal, else
  `trimLogoMargins`/decode -> PNG in tag_images) and `saveTagToPhone` (asset: rootBundle bytes, image: file bytes, text tag: drawn in a dialog and
  captured with `captureVerified`, then `CardExporter.saveToGallery`). The picker (`tag_picker_sheet.dart`) has the button, the menu items and long-press.
- Text tags: font is Roboto Medium (`TagRoboto`, bundled `assets/fonts/Roboto-Medium.ttf`), size 0.505 x tag height, no letter spacing (calibrated against the
  game's tag PNGs: width matches within 3 px at 2400). v24 used Roboto Condensed drawn twice with an outline: wrong font, removed.
  `CustomTagView.renderPng` draws a text tag straight to a PNG (no widget capture); v24's capture-in-a-dialog "Save to phone" failed silently and its snack bar
  hid behind the picker sheet, so `saveTagToPhone` now returns a message that the picker shows in a status line under the tabs.
- Deleting a tag from My tags does NOT delete its picture file (cards may still use it). Not compiled.

## Custom drive / tyres / km/h
- A NEW card starts with templateId/country/drive/tyre = '' (carClass stays 'B'). `AppStore.templateFor` falls back to the 'standard' template for an
  empty/unknown id; chips are `selected: value == project.value` so none is lit, and tapping the lit chip sets '' again. Saved cards keep their values
  (`fromJson` only uses the old defaults when a key is missing).
- `SettingsRepository.customDrives/customTyres` (+ addDrive/addTyre/removeDrive/removeTyre, saved in settings.json). The Drive and Tyres
  cards in `options_section.dart` use `_customChips` (built-in chips, user's chips with long-press remove, a Custom ActionChip).
  The card draws only `drive[0]` before the frame's "WD"; tyre name is upper-cased before the frame's "Tyres".
- Top speed field = `_TopSpeedField` in text_section.dart: a plain field (mph, what the card shows) with a button under it. "km/h -> mph" converts the
  number in the field in place (x 0.621371, rounded) and calls onChanged; right after that the button is "Undo (old km/h text)" until the field is edited.
  `project.topSpeed` is always mph (the N/A acceleration rule depends on it). Not compiled.

## Random GPU glitch in captures (garbage block / broken frames)
- Seen in saved pictures and in about every 2nd-3rd frame of video exports. Random: the same state captured twice differs.
  `CardExporter.captureVerifiedRgba` captures until two captures are byte-identical (any two, not only consecutive ones) and
  returns that one; stills (`captureVerified`, PNG) and every video frame (`VideoExporter._renderClip`, up to 14 tries, 30 ms settle)
  use it. Cost: a video export takes at least twice as long. Memory: up to 14 captures kept per frame (4 MB each at 1338x828).
  Never write a plain `captureRgba` into an export path.

## Photo pipeline
- Axis-exact moving: `PhotoMoveMode` (lib/editor/photo_move_mode.dart: free / auto / horizontal / vertical) lives in `EditorController.moveMode`
  (not saved with the card). `gestureUpdate` passes the finger delta through `_allowedMovement`; `auto` collects movement until
  `axisLockDistance` (12 screen px), then locks the dominant axis until `gestureStart` resets it. `setPhotoShift` (sliders, snaps |v|<0.01 to 0)
  and `nudgePhoto` (step 0.001, rounded to 4 decimals) set dx/dy exactly; `resetPhotoPosition` zeroes dx/dy only (scale and rotation kept). Axes are card axes, independent of photo rotation. Not compiled.
- `PhotoTransform`: scale 0.4..6, dx/dy (fraction of card, +-1), rotation (radians). Original files are never
  modified; originals live in the photo library.
- `paintPhoto()` (photo_painter.dart) is the single drawing routine used by the preview, the card export,
  the cropped-photo export and the fill generator.
- Empty areas (photo smaller than card): `PhotoFill.smart` (content-aware, needs a generated picture),
  `mirror` (mirrored tiles + blur), `blur`, `none`. `smart` falls back to `mirror` until generated or when the
  framing changed (`CardProject.fillSignatureNow` must equal the stored signature).
- Content-aware fill = multi-scale PatchMatch in pure Dart (`photo_fill/patch_match_fill.dart`), run with
  `Isolate.run`, working size 400 px long side, then upsampled with detail transfer through the NNF.
  It continues background texture; it is NOT generative AI and mishandles cars cut by the photo edge.
  Possible upgrade: an ONNX inpainting model (e.g. MI-GAN) bundled by the user; not done.
- Each generation writes a new file name (`fills/<projectId>_<time>.png`) so the image cache never serves a
  stale picture.

## Tags
- `CardTag`: ready-made (asset path) or custom (text + ARGB border colour).
- Custom tag proportions were measured on the bundled tags (relative to height H): border 0.08H, corner radius
  0.38H, text size 0.53H, horizontal padding 0.25H + border, fill = border colour / 4.55 per channel.
  Reference tag height on cards: about 55 units, gap 25.

## Storage (app documents / `card_maker/`)
`photos/`, `logos/` (+ index.json each), `projects/<id>.json`, `fills/`, `settings.json`
(custom countries, custom tags, tyre offset).

## Build, release, updates
- `flutter create` runs in CI (android/ and ios/ are git-ignored); `tool/patch_android.py` adds INTERNET,
  legacy storage permission and the app label.
  It also switches Android lint off for release builds (`lint { checkReleaseBuilds = false }`): lintVitalAnalyzeRelease crashed
  inside lint (NoSuchMethodError in JavaDocParser, StopShip check) and failed the whole APK build. Not compiled here; confirm in CI.
- Workflow triggers: push to main/master (version `major.minor` from pubspec + run number), tags `vX.Y.Z`,
  manual run. `versionCode = X*1_000_000 + Y*1_000 + Z` (must only grow).
- APK is re-signed with `apksigner` using repository secrets `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`,
  `KEY_ALIAS` (`cardmaker`), `KEY_PASSWORD`. Never change `APP_ORG` (package name) or the key: updates
  over an installed app would stop working.
- Artifacts (30 days) and GitHub Releases (permanent) both get the APK. The app checks the latest Release
  at start-up (public repository required) and offers the download.
- In-app update (not compiled here): `UpdateDownloader` (lib/update/update_downloader.dart) streams the release APK into
  `<cache>/updates/`, `ApkInstaller` (apk_installer.dart) calls the Kotlin channel `card_maker/update` -> system installer via
  `UpdateFileProvider` (authority `<applicationId>.updates`, `res/xml/update_file_paths.xml`, `REQUEST_INSTALL_PACKAGES`); all of that
  Kotlin/XML is written by `tool/patch_android.py`. `_DownloadDialog` in update_prompt.dart: progress, "allow installing" step,
  fallback to the browser. Release-asset URL must end in `.apk` (`UpdateInfo.isDirectApk`), otherwise the old browser path is used.

## Albums (not compiled)
- Home app bar -> `AlbumsScreen` (lib/ui/albums/): tab "By brand" = built-in albums computed by `groupByBrand` (lib/data/brand_groups.dart; key = brand
  trimmed + lower-case, empty brand = "No brand" last, cards sorted by model, nothing stored), tab "My albums" = `Album` (id, name, cardIds) in
  `AlbumRepository` (`AppStore.albums`, file `card_maker/albums.json`). `AlbumScreen.brand/custom`, `PickCardsScreen` (multi-select, saved on Done via `setCards`),
  `showAddToAlbumSheet` (checkbox per album + New album), reached from the card's long-press menu in `ProjectTile`
  (`ProjectTile` got `onTap`, `selected`, `onRemoveFromAlbum`). `AppStore.deleteProject` calls `albums.removeCardEverywhere`.
  Search (not compiled): `SearchField` (ui/common) + `cardMatches`/`textMatches` (data/card_search.dart, all words must occur, case-insensitive) on the home grid\n  (brand+model+name), on the By brand tab (brand name only) and on My albums (album name).\n  Card ids that no longer exist are ignored when an album is shown. Tests: test/albums_test.dart.

## Countries (not compiled)
- `lib/data/iso_countries.dart`: `IsoCountries.all` = ISO alpha-2 + English name only (249 ISO + XK), `search` (folded, aliases, exact code first), `byName`, `assetPath`.
  Flag pictures: `assets/flags/xx.png` 240x160 (country-flag-icons 3x2, MIT, rendered with sharp, palette PNG), declared in pubspec.
- `CountryFlags.hasPainted` = flag drawn by code (the old 20); `CountryFlags.has` = painted OR in IsoCountries. `FlagBadge` draws pictures
  with Positioned.fromRect(bounds) > ClipPath(polygon) > Opacity > Image.asset(BoxFit.fill); the flag block is ~149x97.5 units (3:2) so fill barely distorts.
- UI: Country card in options_section = ListTile (CountryFlagThumb + code + name, clear, search) + one horizontal chip row; `showCountryPicker` (bottom sheet,
  `SearchField`, itemExtent 44 rows). Non-ISO typed code is offered as custom code. Tests: test/iso_countries_test.dart.

## Collections, favorites, export, backup (not compiled)
- `lib/ui/collection/`: `CollectionController` (query, `CardSort`, class/country/favorites filters, multi-select; `apply()` does search+filter+sort),
  `CardCollection` (search + `_FilterBar` chips + 2-column grid of `ProjectTile`; used by HomeScreen, AlbumScreen and the Favorites tab; passes
  albumId for Remove from album / Set as cover, `onStartSelect` for the tile menu), `selectionAppBar` (star, add to album, export, delete / remove from album).
- `CardProject.favorite` (json `favorite`); `ProjectRepository.setFavorite(ids, value)` keeps updatedAt; `ProjectRepository.duplicate` returns the copy and
  `AppStore.duplicateProject` also calls `AlbumRepository.addCopyOf`. `Album.coverId` (kept valid by removeCard/setCards/removeCardEverywhere), `addCards`, `setCover`.
- `groupByCountry` in data/brand_groups.dart (same `BrandGroup` class). AlbumsScreen has 4 tabs (brand, country, favorites, my albums); `AlbumScreen.brand/country/custom`.
- Album export: `AlbumExporter.renderCard` builds `CardComposition` in a root Overlay entry at left = -(width+400) (Positioned width/height + Align topLeft so the
  composition keeps its own height), precaches `ResizeImage(FileImage(photo), width: 2600)`, waits 250 ms, then `CardExporter.captureVerified`. `collage()` lays out
  3 columns, decodes one card at a time, scales so no side exceeds 8192. UI: `showAlbumExportSheet` (progress dialog, Cancel).
- Backup: `BackupService.create/restore` (archive ^3.6.1 `ZipFileEncoder.zipDirectory`, `extractFileToDisk`, both wrapped in `Future.sync` inside `Isolate.run` so a sync or async
  API both work), restore extracts to card_maker_restore, renames old root to card_maker_before_restore, deletes it after success, then the UI calls `exit(0)`.
  `file_selector ^1.0.3` (+ `file_selector_android ^0.5.0`) picks the zip and the file is copied to a temp file first (file_picker 8.x failed the CI build: compileSdk 34 vs 36 required by flutter_plugin_android_lifecycle). Tests: test/collection_test.dart.

## ShowRUm export (not compiled; the shape is checked with tool/showrum_check.py)
- The game ShowRUm imports cars from a ZIP ("ShowRUm ZIP card manifest v1": documents and schemas in tool/showrum/, README-RU.txt is the owner's text). The app writes the PACK format always: `pack.json` +
  `cards/<folder>/card.json` + `media/car.png` (+ `media/logo.png`), up to 50 cars per ZIP, 100 MiB packed / 200 MiB unpacked / 20 MiB per car, 151 files. `python tool/showrum_check.py file.zip` checks a ZIP with the
  official schemas (`pip install jsonschema pillow`); it accepts the owner's example-export.zip.
- Entry points: block "ShowRUm export" in the editor (`ShowrumSection`: Check / Export ZIP), "Export for ShowRUm (ZIP)" in the editor export sheet and in the album / selection export sheet. All go to
  `exportForShowrum()` (lib/ui/showrum/showrum_flow.dart): gives every car its permanent id (`_assignIds`), builds the manifests, shows a review dialog (cars with a blocking problem are LEFT OUT, the rest is exported; the
  source code can be changed there), makes the pictures, shares the ZIP. Cars that failed while the pictures were made are listed afterwards.
- `ShowrumBuilder.build()` (lib/data/showrum_card.dart, pure, tests in test/showrum_test.dart) mirrors the schema: where each field comes from -
  manufacturer/model = Brand/Model; year (2 digits read as 20xx up to 27, else 19xx); countryCode = ShowRUm block country, else the card's (must be one of GB DE IT FR US AU JP CH CZ ES AT SE ZA);
  bodyStyleCode = ShowRUm block (required, no default); drive = card (FWD / RWD / 4WD -> AWD); tyres = ShowRUm block, else Physics tyre type (Drag, Formula, StockCar, Truck are refused with the text the owner asked for: choose a
  supported type by hand or leave the car out); tier = ShowRUm block, else the class (S5 A4 B3 C2 D1; E and F have none); rq = card RQ (1-99); topSpeedMph = card top speed; primary acceleration = Physics accel point 1 (speed 60 or 62)
  else card 0-60 at 60 mph; secondary = Physics accel point 2 (70 or 100 mph, slower and later than point 1); powerHp / torqueNm = Physics; massKg = Physics mass else the card weight; handling = Physics handling else the card's
  GRIP (with a warning; ASSUMPTION: the card's Grip is the game's handling score); braking60to0Seconds = ShowRUm block (Physics only has the A/B/C brake class); timeToTopSpeedSeconds = Physics (not before the last accel point);
  clearanceLevel = Physics ground clearance lower-cased; lengthMm / widthMm = ShowRUm block (optional, warning when both are empty). Not exported: Cd, drag multiplier, agility, hill ability, ABS, traction control, sources, photoLayout.
- Ids: `source` = settings key `showrumSource` (default `friend-app`, the value in the owner's examples; keep it the same for ever) and `externalId` made once from brand-model-year (`makeExternalId`, a number is added when taken),
  saved in the card (`ShowrumData` key `externalId`, saved WITHOUT changing the change date) so a later export updates the same car in the game. `ProjectRepository.duplicate` removes the id of the copy.
- Pictures (`ShowrumImages`, lib/editor/export/showrum_images.dart): picture mode "template" = the whole card drawn offscreen like the album export (`AlbumExporter.renderCard`, no tags / prize) at 1194 px wide =
  2 x 597 x 372, `photoType` "card-template" (the game cuts the photo out of the layout of the ORIGINAL game card, so this is right for the beta template only: 1280 x 797 is 1.606, the game frame 1.605); mode "photo" = the original
  photo as png, scaled down (2048, 1600, 1280, 1024 px) until it is under 8 MiB, at least 512 x 256, `photoType` "photo". Automatic = template for the beta template, else the original photo. A jpg is never written (the importer
  of the game fails on it); webp can not be written from Dart. Logo = the card's logo fitted into a transparent 512 x 512 png.
- Tyre, country and body-style lists live in `ShowrumData` (lib/data/models/showrum_data.dart): update them when the game accepts more.

## Country code placement (not compiled)
- A text is placed by the boxes of its letters, but the empty space at the sides of a letter box differs (A, V, J almost none, M, U, I, N more, K reaches over the right edge), so with plain alignment the INK of some country codes sat a few
  pixels to one side (beta, centred, size 72: VI -2.4 px ... HK +1.8 px from the typical position, 4.1 px spread; standard/modern, right aligned, size 66.6: 4.5 px spread; the real ink of rendered codes matches the formula within 0.5 px).
- Fix: `opticalShift(text, fontSize, align)` (lib/editor/canvas/glyph_bearings.dart, table of left/right bearings of A-Z and 0-9 of RobotoCondensed Bold, made by `python tool/country_code_check.py --table`) moves the text so its ink sits like
  the ink of a TYPICAL code (median over all ISO codes), so typical codes do not move and the outliers do. Used only by the country field: `FieldText(optical: true)` in card_view.dart (centre, left and right alignments).
  The year field is NOT corrected (digits of this font are tabular, but a 1 has more empty space on the left than other digits): if year digits also look off, pass `optical: true` there and add digits to the table logic.
  `python tool/country_code_check.py` prints how far the codes are spread for every template. Tests: test/glyph_bearings_test.dart.

## Brand logo catalog (not compiled)
- Built-in catalog of 435 car brands with logos: `assets/brand_logos/` (one flat folder: `<slug>.png` + `catalog.json`, 2.1 MB, must be listed in pubspec as `- assets/brand_logos/`),
  made by `tool/make_logo_catalog.py` from github.com/filippofilip95/car-logos-dataset v2.8.0 (thumbs, 256 px, code and metadata MIT; the logos come from carlogos.org and are trademarks of their owners,
  used only to identify the brand). Metadata per brand: name, slug, country (ISO alpha-2), founded year.
- Each brand has `versions` = logo pictures with `from` (introduced) and `to` (replaced) years; null = not known; the logo in use now is the last one. Today every brand has ONE version (the current logo, no dates):
  there is no ready-made source for older logos with years. To add history: put older pictures into a folder named `<slug>_<from>-<to>[_note].png` (e.g. `bmw_1963-1997.png`, `bmw_2020-.png`, `bmw_-1997.png`)
  and run `python tool/make_logo_catalog.py --dataset <dataset dir> --history <folder>` (needs Pillow). The years differ between sources (BMW: 1917/1933/1953/1963/1997/2020 vs 1917-1936-1963-1997-2020), so they are only as good as the source.
- App: `BrandCatalog` / `CatalogBrand` / `BrandVersion` (lib/data/brand_catalog.dart; `years` label, accent-free search via `IsoCountries.fold`), `showBrandLogoPicker` (lib/editor/panels/brand_logo_picker.dart: searchable list with
  light plates behind the logos, a brand with several versions asks which one with its years), button "Brand catalog" in the Brand logo section of `MediaSection` (copies the picture into the logo library with
  `logos.addFromBytes`, sets it as the card's logo and sets the card's Brand text to the brand of the folder the logo came from, unless it already says that brand ignoring case and accents). Tests: test/brand_catalog_test.dart (also checks that every picture of the real catalog exists).
- The person's own logos: `CustomLogo` (lib/data/models/custom_logo.dart) in `CustomLogoRepository` (`AppStore.customLogos`; custom_logos.json + pictures in custom_logos/ inside the data folder, so they are part
  of the zip backup; a logo whose picture is missing is dropped on load). Each has a brand slug, optional `from` / `to` years and a note; a logo whose brand name matches a catalog brand (accents and case ignored) becomes one more
  version of it, any other name makes a brand of its own (slug `my-<name>`, optional country and founded year, shown as "My brand"). `BrandCatalog.withCustom()` merges them at use time (the shipped catalog stays cached and untouched);
  `compareVersions` sorts dated versions by year, undated ones last, shipped before custom. UI: "+" in the picker header (`showCustomLogoEditor`, lib/editor/panels/custom_logo_editor.dart: picture from the gallery or from the logo library,
  brand, years, note), a tap on a brand ALWAYS opens its folder (`_BrandFolderSheet`): a 3-column grid, oldest logo first, each logo on a white plate with a grey bar under it with the years (`BrandVersion.years`) and the note, like the history table on 1000logos; the last tile "Add a logo" adds one to that brand, tapping a logo uses it, logos you added have a small menu (Edit / Delete; deleting does not touch cards that already copied the logo into their library). The rows of the brand list show "N logos". Tests: test/custom_logo_test.dart.

## LaMa fill (not compiled, pipeline checked in Python)
- Settings key `fillEngine` ('patchmatch' default | 'lama'), picker `FillEngineRow` (editor/panels/fill_engine_row.dart) above the Generate button of the smart fill. `EditorController.generateSmartFill` reads it; when
  'lama' and the model is missing it answers with a message instead of silently falling back. `FillService.generate(engine:, lamaModelPath:)` -> `_generateLama`.
- Model: big-lama exported by Carve (`Carve/LaMa-ONNX`, `lama_fp32.onnx`, Apache-2.0), 208 044 816 bytes, SHA-256 1faef530...68d6 (verified), fixed 512x512, inputs `image` (float, CHW, RGB 0..1) and
  `mask` (float, 1 = fill), output `output` (float, CHW, 0..255). NOT in the APK: `LamaModel.download()` fetches it once (Hugging Face first, a byte-identical GitHub copy as fallback, checksum checked with
  package:crypto), keeps it in `getApplicationSupportDirectory()/models/` (so it is not in the zip backup); `LamaModel.delete()` removes it.
- `lama_fill.dart` (pure Dart, unit tests in test/lama_fill_test.dart): the card (long side 512, straight RGBA, alpha < 250 = no photo) is centred in a 512x512 square and the rest of the square is filled by
  MIRRORING the card (`reflectIndex`), the empty mask is dilated by 2, hole pixels are black; after the model the card part is cropped, brought up to the card size (bilinear) and `lamaCompose` keeps the real
  photo pixels, taking the model only in the empty area plus a 4 px feather inside the photo. `lama_runner.dart` runs onnxruntime_v2 (CPU, up to 4 threads) with SYNC `session.run` inside `Isolate.run`
  (`runAsync` has a 5 s timeout) and releases everything. Python prototype (onnxruntime on CPU, same steps): about 5.7 s per card, trees and road continued well, no visible seam; a car cut by the photo edge is still smeared.
- Costs: new dependencies `onnxruntime_v2: ^1.23.2+2` and `crypto: ^3.0.3` (pubspec), APK grows by the ONNX Runtime native libraries; the model needs about 1 GB of free RAM while it runs.
- The new part is only 512 px sharp (upscaled to the card size), a bit softer than the photo.

## Known limitations / ideas
- Sizes were calibrated against screenshots, partly on one phone; `textScale` is an estimate.
- Content-aware fill takes a few seconds and can look streaky on asphalt.
- Logos from the internet often have margins or backgrounds: "Trim margins" and "Remove background" help;
  background removal works on plain backgrounds only (flood fill, no ML).
- Game and fan looks differ only in the title (right-hand stat numbers, year, country measured equal; tyre row not compared).
- Ideas not done: ONNX inpainting, real "medium" font weight, thumbnails cache for the home grid.

## Video cards (stage 1 done, export not yet)
- `CardProject.videoId/videoStartMs/videoLengthMs/videoDurationMs/videoPosterMs`; a video card has `photoId == null`.
  `store.photoFileFor(project)` returns the photo or the poster frame (`<video>.poster-<ms>.jpg`), so everything that
  needs a still (grid, PNG export, fills' background) works unchanged. `hasMedia` = photo or video.
- Live video: `VideoLayer` (video_player) drawn over `PhotoLayer` in the preview only, same cover/scale/rotate/shift
  math as `paintPhoto`. `EditorController.withoutVideo` hides it while the card is captured (textures are not
  reliably captured by `toImage`).
- Frames: Kotlin channel `card_maker/video` ("frame": path, timeMs, out) written by tool/patch_android.py.
- Stage 2 done: MP4 export. `VideoExporter.exportMp4` puts each video frame (JPEG from the channel) into the live card
  via `EditorController.exportFrame`, captures `cardKey/fullKey` as RGBA (`CardExporter.captureRgba`) and streams it to
  `Mp4Encoder.kt` (MediaCodec YUV420 flexible + MediaMuxer, BT.709 limited). Channel calls: encoderStart/Add/Finish/Cancel.
- Stage 3 done: GIF export. `VideoExporter.exportGif`: frames -> zlib temp files (compute) -> `gifWorker` isolate
  (gif_encoder.dart): one global palette (median cut on 15-bit histogram of ~10 sampled frames), Floyd-Steinberg dither,
  GIF LZW, written per frame; progress 0.7 render + 0.3 encode. fps 10/20/25 (centisecond delays), scale 1/.75/.5 via
  toImage pixelRatio. LZW/container verified in Python against Pillow; ~0.7 MB per full-size frame.
- Possible later: frame differencing with transparency to shrink GIFs, MP4 fallback if an encoder rejects the size.

## Templates and flag
- Templates: `assets/templates/<id>.json` + frames; list in `TemplateRegistry._ids`; `EditorController.template` is a getter
  (follows `project.templateId`). New frame folders must be declared in pubspec (assets are not recursive).
- `modern` frames are generated: `python3 tool/make_modern_frames.py` (from the standard frames, in 2400x1494 pixels).
  Measured from a Porsche 911 GT2 card: no stars/bottom strip, wrench 1.5x at (185,750), stat panels fading in from fully clear
  (alpha 0 -> 0.72 over x 1066..1260; the template's blur fades over the same width via `blurRegions[].fadeLeft`),
  colour block topped by a see-through chequered flag (35-unit squares, 3 columns, alpha fading upwards; class colour),
  dark RQ number (`fields.rq.color`, y 699). Pitfalls fixed in the generator: the standard frame paints the ROUNDED CARD CORNERS as opaque black pixels (the app's ClipRRect does not do it), so the generator copies them back at the end; the standard class flag's edge reaches x~142 (clear x<150), and the standard bottom shading strip (alpha grows
  downwards) must not count as a 'word' (words are found by BRIGHTNESS). Everything measured ON the reference card, not by eye: stat panels = neutral grey 50 with measured alpha curve (0 at x=1062, .78 at 1191, .90 at the
  right edge; fitted from the clear photo in the gaps between panels), blur fadeLeft 130; title row parts (logo 58 opaque, bar 47 a=.55, year/country 53
  a=.95); chequered flag = tilted by 0.19 (10.8 deg), squares 26.5 tall / 46.5 wide, alpha (u-562)/116, solid block from u=678.5; class A colour
  (147,80,255). Stat panels re-spaced to the reference (gaps centred at 288/471/654, `NEW_PANELS`), baked words moved down per group
  (`WORD_GROUPS`), tyres word dx -12 / dy +5, `blurRegions` y/h and `drivePrefix.baseline` 743 follow. Checked against a card of
  the new design: static words within 1-2 units. Calibration trick: use the reference card as the photo (zoom 1, no shift) and
  compare the dynamic fields by eye/measure. Title row recoloured neutral grey (logo 58, bar 84/84/86, year 55, country 48),
  Modern has its own `titleStyles.fan` (brand 54.5, baseline 68.5, x 155) and tyres shifted -15 (frame sprite + `fields.tyre.x` 405). Only class A was seen. `drivePrefix` has an explicit baseline (738, measured on a phone: 742 put the letter 3 px low) so the
  F/R/4 stands on the baseline of the baked "WD".
- Flag: `CardProject.showFlag`, `CountryFlags` (painted, simplified), `FlagBadge` between frame and texts, polygon and
  opacity in template `flag`. Works in every template.

## Performance notes
- Every `BackdropFilter` is a GPU layer; keep the count low. A fading blur (`blurRegions[].fadeLeft`) is ONE full blur per region plus ONE shared sharp
  photo copy under a `ShaderMask` gradient (see `CardView._frostedGlass`), never many narrow strips (12 strips x 4 panels = 52 layers made the Modern
  template very slow, in the editor and in the home grid). While a live video plays the fade uses 3 strips (a second video decoder is not an option).
- Home-grid thumbnails use `CardView(lite: true)`: no frosted glass (invisible at that size).
- `TitleLayout.compute` caches its result (the card rebuilds on every frame of a drag; long names need dozens of text measurements).
- While a finger moves the photo, `EditorController.update(..., form: false)` pings only `previewTick` (the card preview); the form under the card
  is rebuilt once when the finger lifts (`gestureEnd`). Before, all 5 form sections were rebuilt on every frame of a drag.
- `CardView` puts the frame, logo, flag and all texts into one `RepaintBoundary`: a drag repaints only the photo and the frosted glass.
- Ideas not done yet: cache the blurred picture of `PhotoFill.blur` / `mirror` (they run `saveLayer` + blur on every paint); decode the photo at
  ~1600 px while editing and at full size only for export; pipeline frame extraction in the video export (extract frame N+1 while N is captured);
  store each project in its own file instead of rewriting the whole list.

## Tag colour picker
- `lib/ui/common/color_wheel.dart`: `ColorWheelPicker` (hue = angle, saturation = radius, brightness bar; own code, no package) and `colourPalette`
  (42 ready colours). Used in `tag_editor_sheet.dart` next to the hex field; wheel, palette and hex stay in sync.
## Ideas: AI photo extend (the on-device LaMa part is built, see the LaMa fill section; Stable Diffusion / API are still future)
- Pixelcut API outpaint: 10 credits (= $0.10) per image, 100 free credits at signup, plans from $10/month (1000 credits, no rollover), up to 2000 px
  per side, best with small extensions and creativity 0.2-0.4. Docs say never embed the key in a mobile app (use a backend or each person's own key).

## Photo quality and fill (v13)
- The card used to be exported at 1338x828 (pixelRatio 1) although the frames are 2400 px wide. Export now has "Picture size": Standard 1338 px /
  High 2400 px (default, pixelRatio 2400/1338). `EditorController.withSharpPhoto` used to decode the photo at up to 4096 px wide during the capture
  (preview stays at 2600) so a zoomed-in photo does not turn soft.
  v13 BUG (seen in the user's screenshots, both 1338 and 2400 exports): a 512x512 block in the top-left corner of the saved PNG was black /
  garbage and pieces of the photo sat in the wrong place, logo and title were hidden. Standard-size export from before v13 was fine, so the
  cause is the decode-width swap right before the capture (new ResizeImage key -> images replaced and disposed while the capture runs).
  v18 removed the swap: `photoDecodeWidth` is a constant 2600, `withSharpPhoto` only waits for a settled frame. Not verified on a device;
  if 2400 px still shows the block, the next suspect is the capture size itself (BackdropFilter / ShaderMask layers at pixelRatio 1.79).
  Do NOT change the photo's decode width around a capture again. Sharp photo on its own: "Save cropped photo" (up to 4096 px).
- Fill (`lib/photo_fill`): work size 400 -> 480 px (long side); `_correctSeam` spreads the colour jump between the filled area and the photo into the fill
  (fades over ~10 working px; texture untouched). NOT benchmarked against the old result: a Python PatchMatch stand-in was too weak to be a test
  (13 dB even before correction), so only the logic is verified. To judge the fill properly we need ORIGINAL photos (not screenshots).
- Known ceiling: PatchMatch re-arranges existing pixels, it cannot invent content; big extensions need a generative model (API) or an on-device model (LaMa).

## Physics (hidden stats) and the ZIP (not compiled)
- `lib/data/models/car_physics.dart`: `CarPhysics` = the hidden numbers of the game's race simulation, typed in by hand and independent of the card's own numbers
  (the mass here is not the card's weight). Keys as in the game: m_horsepower, m_torque, m_mass, m_Cd, m_dragMultiplier, m_accelPoint1/2Time/Speed, m_timeToTopSpeed,
  m_brakingDecelerationRate, m_handling, m_agility, m_hillAbility, m_groundClearance, m_tractionControl, m_ABS and `tyreType`.
  Plain text fields, except five that are picked from a list: braking (shown Good / Normal / Bad, STORED AND EXPORTED as the letters A / B / C = the brake class of the game, via `PhysicsField.labels`;
  topdrivesrecords.com: A 3 stars ~4.0 s, B 2 stars ~4.9 s, C 1 star ~5.7 s for 100-0), ground clearance (Low / Medium / High, kind `choice`, exported as that text), traction control and ABS (Not set / Yes / No, kind `flag`,
  stored as 'true' / 'false'), tyre type (kind `choice`, `CarPhysics.tyreTypes` = TyreType values of TopDrives_Beta_Tyre_Data.csv: Drag, Formula, HiPerformance, Offroad, Slicks, StockCar, Tourism, Truck).
  `CarPhysics.typed()` guesses the json type: number kind -> number (else the text), flag -> true/false (yes/no/1/0/on/off also read), choice -> text. A stored value that is not in a list
  (typed in an older version) is added to the dropdown so it is not lost and not a crash (a DropdownButton needs its value among the items).
- Editor: `PhysicsSection` (closed ExpansionTile at the bottom of `FieldsPanel`). NEVER put a `PageStorageKey` on that tile: TextFields inside read the tile's saved state (a bool) as scroll offset and
  fail (release build showed huge grey boxes instead of fields); a plain `ValueKey` keeps its state in the ListView.
- `CardMakerApp` wraps everything in `SafeArea(top: false)` (builder of MaterialApp) because Android draws edge to edge and the system buttons covered the bottom of the screens. The unit of every number is up to the person typing it, nothing is converted.
- Export: `PhysicsExport` (lib/data/physics_export.dart): per car `<Brand_Model>.png` + `<Brand_Model>.json` ({card: {...as typed on the card}, physics: {...}}), and `cars.json`
  (the same for all cars in one list) when there is more than one car; the same car twice becomes `name_2`. Editor export sheet: "Share ZIP (card + physics data)";
  album / selection export: "Share ZIP (PNGs + physics data)". The way the fan build of the game unpacks it is not decided yet; the format is kept as plain as possible on purpose.
- Tyre surfaces / friction values from the CSV (AsphaltDry ... Ice) are NOT used in the app; only the tyre type names are.

## Beta template: capital letters (not compiled)
- `TemplateSpec.uppercaseTitle` (template json `uppercaseTitle`, true only in beta.json): `CardView` draws brand and model with `.toUpperCase()` (the beta game wrote names in capitals).
  Only the drawing changes; the text fields and the saved card keep what was typed, so switching the template back shows the normal letters.

## Closest beta cards (not compiled)
- Every match shows ALL numbers of the beta card (top speed, 0-60, weight, grip, RQ, year, drive), also those the person has not typed in yet (no difference then);
  only typed-in numbers are compared and counted in the distance. The big badge on the left is the RQ in the colour of its class.
- Optional and OFF by default: `SettingsRepository.betaMatchesEnabled` (settings.json key `betaMatches`, `setBetaMatches`), toggled by the checked item
  "Compare with beta cards" in the home screen's three-dot menu. `FieldsPanel` shows the section only when the template is beta AND the setting is on (it listens to settings too).
- Beta template only: `BetaMatchesSection` (lib/editor/panels/beta_matches_section.dart, put in `FieldsPanel` right after `TextSection` when `project.templateId == 'beta'`)
  lists the 5 cards of the old beta game that are closest to the numbers typed in (top speed, 0-60, weight, grip, RQ, year, drive; needs at least 2 stats).
- Data: `assets/data/beta_cards.json` (333 stock cars read card by card from the cards.zip screenshots, registered in pubspec `assets/data/`), made by `tool/make_beta_cards_json.py` from `tool/beta_cards_source.csv`.
  The CSV comes from the user's screenshots of the beta game (OCR with a digit classifier built from the game's own font), so it is incomplete and has errors:
  names that could not be read are empty (UI: "Name not read"), doubtful names carry `q` (UI: trailing "?"). Keys: n name, y year, c country, r rating (RQ, number in the lower left corner),
  s mph, z 0-60, w weight, d 4WD/RWD/FWD, g grip, gh = grip is 100 or more (the beta card shows only two digits, so only "100+" is known), cls class from the rating.
- The data is now 333 STOCK cars (every car once, no upgraded copies). Source: `tool/beta_cards_source.csv` (made from the 1280x764 screenshots of cards.zip with the
  helpers in `tool/beta_ocr/`, names checked by eye). The class is taken from the badge colour (`COLOR_CLS` in make_beta_cards_json.py), not from RQ.
  `drop_upgraded()` stays as a safety net (same name+year = same car, weakest stays; `--keep-upgraded` skips it); it removes nothing from the current data.
  The older data (111 rows from battle frames, with upgraded copies and misread names) was replaced; the video frames (2400x1080) only repeated cars already in the set
  or showed upgraded versions (SLS GT, P1, GT90), so they were not used.
- Rating -> class colour, measured on the screenshots: D grey 3-5, C green 6-7, B blue 8-10, A purple 11-15, S yellow 16-19 (same colours as `classColors` in beta.json).
- Algorithm (lib/data/beta_cards.dart, `BetaMatcher`): per value (difference / tolerance)^2, tolerances 8 mph, 0.4 s, 100 weight, 6 grip, 1.5 RQ, 4 years; weighted mean (RQ 1.2, year 0.5, others 1);
  +1.0 for another drive, +0.5 for another class when no RQ is typed. Closeness shown = exp(-distance / 2). A card with hidden grip matches any typed grip >= 100.
  Tests: test/beta_matches_test.dart. Not compiled; the algorithm was prototyped in Python first.
- The zip of this iteration had `pubspec.yaml`, `pubspec.lock`, `README.md` filled with zero bytes (and a broken .git). pubspec.yaml and README.md were restored from loose git objects
  (README may lack the last ~500 bytes of edits), pubspec.lock was removed (CI runs `flutter pub get`).

## FUTURE: a Stable Diffusion version of the background extension (not built, wanted by the owner)
- LaMa only continues what is there (textures, trees, road); it cannot invent new content. A real generative extension (Stable Diffusion inpainting / outpainting, or a newer mobile diffusion model) should be added
  later as a third fill method next to "Fast" and "LaMa" (`FillEngine` enum, `FillEngineRow`, `FillService`), same contract: card with the photo placed on it, alpha < 250 = empty, result = card sized RGBA, the real photo pixels kept.
- Options researched: on-device Stable Diffusion needs 1-4 GB of model files and 5-15 s on a Snapdragon NPU (Qualcomm/MNN/QNN demos) or 20-60 s on ordinary phones; research models such as BlazeEdit (195M parameters,
  about 0.3 s on a Pixel 10, May 2026) were not available as usable weights when checked; an API (for example Pixelcut, the user's own key, paid per image) is the other way. Check licences of the weights before using any.
- Keep it optional and downloaded on demand like the LaMa model, and keep LaMa / the fast method as the offline fallback.

## Country code is centred (not compiled)
- `fields.country` in all templates is `align: center` on the visual middle of the flag block (standard/modern centre x=1267, beta 1212.5).
  The optical-bearing fix described in "Country code placement" above is NOT in this code base (no glyph_bearings.dart).
- USSR = code `SU` in `IsoCountries` with `assets/flags/su.png`.
- `FieldText` with a `baseline` shrinks text that is wider than its field; the custom tyre name has no length limit.

## LaMa fill: detail pass (not compiled in the app; the maths was checked in Dart and Python)
- Pass 1 as before (whole card squeezed into 512 x 512). Pass 2 (`lamaDetailLongSide` = 1024, band `lamaBandPx` = 160 px, at most `lamaMaxWindows` = 6 windows):
  the model runs on 512 x 512 windows of the card at nearly its own size, only for the empty pixels within the band next to the photo;
  further out the pass-1 result is the known input. Windows are chosen greedily (`lamaPickWindows`), blended with a weight that falls off at the window edge.
- `lamaSeamFix` pulls the colour of the fill at the seam to the photo (fades over 28 px). Then `lamaCompose` as before.
- If pass 2 throws, pass 1 is used. Cards with a long side <= 640 px skip pass 2 (`FillService._generateLama`).
- Tried and dropped: matching the photo's grain by adding noise (looked worse).
- Cost: about one model run per window (4 windows for a card with the photo in the middle and empty sides), plus the first run.
