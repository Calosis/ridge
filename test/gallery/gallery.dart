import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';

/// Renders real pages with synthetic data in both appearances.
///
/// Without flags these are smoke tests: every page builds, lays out and scrolls
/// without overflowing. With `--dart-define=RIDGE_SCREENSHOTS=true` they also
/// write PNGs to `RIDGE_SHOTS` (default `build/gallery`).
const galleryShots = bool.fromEnvironment('RIDGE_SCREENSHOTS');
const _directory = String.fromEnvironment(
  'RIDGE_SHOTS',
  defaultValue: 'build/gallery',
);

const phone = Size(412, 892);
const smallPhone = Size(320, 640);
const tablet = Size(840, 1100);

/// The screens every page must suit, from the smallest phone still in use to a
/// large tablet. Sizes are logical pixels; insets are what the system covers.
const galleryDevices = <String, ({Size size, EdgeInsets insets, double text})>{
  'small': (size: Size(320, 568), insets: EdgeInsets.only(top: 20), text: 1),
  'phone': (
    size: Size(412, 892),
    insets: EdgeInsets.only(top: 36, bottom: 24),
    text: 1,
  ),
  'phone-large-text': (
    size: Size(360, 780),
    insets: EdgeInsets.only(top: 36, bottom: 24),
    text: 2,
  ),
  'phone-side': (
    size: Size(892, 412),
    insets: EdgeInsets.only(left: 44, top: 24, right: 44, bottom: 20),
    text: 1,
  ),
  'split-screen': (
    size: Size(412, 430),
    insets: EdgeInsets.only(top: 36),
    text: 1,
  ),
  'foldable': (
    size: Size(673, 841),
    insets: EdgeInsets.only(top: 30, bottom: 24),
    text: 1,
  ),
  'tablet': (
    size: Size(800, 1280),
    insets: EdgeInsets.only(top: 24, bottom: 24),
    text: 1,
  ),
  'tablet-side': (
    size: Size(1280, 800),
    insets: EdgeInsets.only(top: 24, bottom: 24),
    text: 1,
  ),
  'tablet-large-text': (
    size: Size(1024, 768),
    insets: EdgeInsets.only(top: 24, bottom: 20),
    text: 1.6,
  ),
};

/// Always the app's own fonts. Flutter's test font is a row of squares, far
/// wider than real text, so layouts would fail that work on a phone.
Future<void> loadGalleryFonts() async {
  for (final style in ['Regular', 'Bold', 'Fill', 'Duotone']) {
    final loader = FontLoader('packages/phosphor_icons/Phosphor$style')
      ..addFont(
        rootBundle.load(
          'packages/phosphor_icons/lib/fonts/${style == 'Regular' ? 'Phosphor' : 'Phosphor-$style'}.ttf',
        ),
      );
    await loader.load();
  }
  for (final font in [RidgeType.family, RidgeType.serif]) {
    final loader = FontLoader(font)
      ..addFont(rootBundle.load('assets/fonts/$font.ttf'));
    await loader.load();
  }
}

/// Pumps [child] as the home of a themed app at a phone size, with a status bar
/// and gesture inset like a real device.
Future<void> pumpGallery(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  Size size = phone,
  double textScale = 1,
  EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
  bool settle = true,
  TransitionBuilder? builder,
}) async {
  // Restored by galleryTest. Keeps real blurred shadows in the screenshots.
  if (galleryShots) debugDisableShadows = false;
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  final padding = FakeViewPadding(
    left: insets.left * 2,
    top: insets.top * 2,
    right: insets.right * 2,
    bottom: insets.bottom * 2,
  );
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ridgeTheme(Brightness.light),
      darkTheme: ridgeTheme(Brightness.dark),
      themeMode: brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      themeAnimationDuration: Duration.zero,
      builder: builder,
      home: child,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 1200));
  }
}

/// Writes what is on screen now to `<directory>/<name>.png`. Name files
/// `feature-page-state-day` or `-night`.
///
/// Also fails when a run of text lies loose on the page, see [looseText]. Say
/// why in [loose] for the rare page where that is right.
Future<void> shoot(WidgetTester tester, String name, {String? loose}) async {
  expect(tester.takeException(), isNull, reason: name);
  if (loose == null) {
    expect(looseText(tester), isEmpty, reason: '$name: put it on a surface');
  }
  if (!galleryShots) return;

  await tester.runAsync(() async {
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final image = await layer.toImage(
      Offset.zero & view.size * view.flutterView.devicePixelRatio,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_directory/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

/// Text of three lines or more that stands directly on the page background, at
/// normal text size on a phone or wider. A wall of loose text is hard to follow:
/// it belongs on a card, in a fold, or shorter.
List<String> looseText(WidgetTester tester) {
  final view = tester.view.physicalSize / tester.view.devicePixelRatio;
  if (view.width < phone.width ||
      tester.platformDispatcher.textScaleFactor != 1) {
    return const [];
  }
  final loose = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final text = element.renderObject;
    if (text is! RenderParagraph || !text.attached || !text.hasSize) continue;

    final words = text.text.toPlainText(includePlaceholders: false).trim();
    if (words.length < 60) continue;

    final lines = {
      for (final box in text.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: words.length),
      ))
        (box.bottom / 4).round(),
    }.length;
    if (lines < 3 || _onSurface(element)) continue;
    loose.add('$lines lines: ${words.replaceAll('\n', ' ')}');
  }
  return loose;
}

/// Whether anything between this text and its page paints a background that is
/// not the page's own.
bool _onSurface(Element text) {
  final canvas = Theme.of(text).scaffoldBackgroundColor;
  bool paints(Color? color) =>
      color != null && color.a > .02 && color != canvas;
  var found = false;
  text.visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is Scaffold) return false;

    found = switch (widget) {
      DecoratedBox(:final ShapeDecoration decoration) =>
        paints(decoration.color) || decoration.gradient != null,
      DecoratedBox(:final BoxDecoration decoration) =>
        paints(decoration.color) || decoration.gradient != null,
      DecoratedSliver(:final ShapeDecoration decoration) =>
        paints(decoration.color) || decoration.gradient != null,
      ColoredBox(:final color) => paints(color),
      Material(:final color, :final type) =>
        type != MaterialType.transparency && paints(color),
      CustomPaint(:final painter) => painter != null,
      _ => false,
    };
    return !found;
  });
  return found;
}

/// Runs [body] once per appearance, with a `-day` or `-night` suffix.
void galleryTest(
  String description,
  Future<void> Function(WidgetTester tester, Brightness brightness, String look)
  body,
) {
  for (final brightness in Brightness.values) {
    final look = brightness == Brightness.dark ? 'night' : 'day';
    testWidgets('$description ($look)', (tester) async {
      await body(tester, brightness, look);
      // The binding checks that this is restored before the test ends.
      debugDisableShadows = true;
    });
  }
}

/// Renders the same page on every one of [galleryDevices] and checks that
/// nothing overflows. Writes `<name>-<device>-<look>.png`. Use [visit] to
/// scroll or open something before the picture is taken.
void galleryDeviceTest(
  String name,
  Widget Function() page, {
  Future<void> Function(WidgetTester tester, String device)? visit,
  String? loose,
}) {
  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('$name on $device', (tester, brightness, look) async {
      // Whoever sets large text may well have turned off motion too.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpGallery(
        tester,
        page(),
        brightness: brightness,
        size: spec.size,
        insets: spec.insets,
        textScale: spec.text,
      );
      await visit?.call(tester, device);
      await shoot(tester, '$name-$device-$look', loose: loose);
    });
  }
}
