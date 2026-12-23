import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// How many pixels a side the photo keeps. Three times its size on the card.
const _side = 288;

/// A small square PNG of the part of [picture] where a face usually is.
///
/// Decoded straight to a small size, so a photo of many megapixels does not
/// fill the memory. Location and other details in the file are left behind.
/// Throws a [FormatException] when this phone cannot open it.
Future<Uint8List> squarePhoto(Uint8List picture) async {
  ui.Image? source, square;
  try {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(picture),
      getTargetSize: (width, height) {
        final scale = math.min(1.0, _side / math.min(width, height));
        return ui.TargetImageSize(
          width: math.max(1, (width * scale).round()),
          height: math.max(1, (height * scale).round()),
        );
      },
    );
    source = (await codec.getNextFrame()).image;
    codec.dispose();
    final part = math.min(source.width, source.height).toDouble();
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      source,
      ui.Rect.fromLTWH(
        (source.width - part) / 2,
        // A portrait has its face above the middle.
        (source.height - part) * .3,
        part,
        part,
      ),
      ui.Rect.fromLTWH(0, 0, _side.toDouble(), _side.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final drawing = recorder.endRecording();
    square = await drawing.toImage(_side, _side);
    drawing.dispose();
    final data = await square.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const FormatException('No picture.');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException(
      'Ridge can’t open this picture. Choose another one.',
    );
  } finally {
    source?.dispose();
    square?.dispose();
  }
}
