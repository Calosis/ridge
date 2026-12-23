import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:ridge/core/paper_reader.dart';
import 'package:ridge/theme/ridge_theme.dart';

/// Made-up files. Only their first bytes are like the real thing.
Uint8List pdfFile([String about = '']) => utf8.encode('%PDF-1.7\n$about');

/// A one-pixel PNG that decodes.
final Uint8List pngFile = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// What the phone's own reader does with a file, for tests.
class FakePaperReader extends PaperReader {
  FakePaperReader({
    this.pages = 1,
    this.password,
    this.trouble,
    this.paint,
    this.size = const ui.Size(595, 842),
    this.words,
  });

  final int pages;
  final String? password;
  final PaperTrouble? trouble;
  final void Function(ui.Canvas canvas, ui.Size size, int page)? paint;
  final ui.Size size;
  final String? words;
  final opened = <DrawnPaper>[];

  @override
  Future<Paper> open(Uint8List bytes, {String? password}) async {
    if (trouble case final trouble?) throw PaperException(trouble);
    if (this.password != null && password != this.password) {
      throw PaperException(
        password == null ? PaperTrouble.locked : PaperTrouble.wrongPassword,
      );
    }
    final paper = DrawnPaper(this);
    opened.add(paper);
    return paper;
  }
}

class DrawnPaper implements Paper {
  DrawnPaper(this._reader);

  final FakePaperReader _reader;
  final drawn = <({int page, double scale, ui.Rect? part})>[];
  bool closed = false;

  @override
  int get pages => _reader.pages;

  @override
  bool get drawsParts => true;

  @override
  ui.Size sizeOf(int page) => _reader.size;

  @override
  Future<void> get measured async {}

  @override
  Future<ui.Image> draw(
    int page, {
    required double scale,
    ui.Rect? part,
  }) async {
    drawn.add((page: page, scale: scale, part: part));
    final area = part ?? ui.Offset.zero & _reader.size;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xffffffff), ui.BlendMode.src)
      ..scale(scale)
      ..translate(-area.left, -area.top);
    _reader.paint?.call(canvas, _reader.size, page);
    return recorder.endRecording().toImageSync(
      (area.width * scale).round(),
      (area.height * scale).round(),
    );
  }

  @override
  Future<String?> words(int page) async => _reader.words;

  @override
  void close() => closed = true;
}

/// A bus timetable as an office prints one, with made-up times.
void paintTimetable(ui.Canvas canvas, ui.Size size, int page) {
  const navy = ui.Color(0xff1d3557), grey = ui.Color(0xffd9dee5);
  void write(
    String text,
    double x,
    double y,
    double height, {
    bool bold = false,
    ui.Color color = navy,
  }) {
    TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: RidgeType.family,
            fontSize: height,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )
      ..layout()
      ..paint(canvas, ui.Offset(x, y));
  }

  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, size.width, 86),
    ui.Paint()..color = navy,
  );
  const white = ui.Color(0xffffffff);
  write('Example shuttle', 40, 22, 24, bold: true, color: white);
  write('Route 0: North Stop to South Stop', 40, 54, 13, color: white);
  write('Weekdays, page ${page + 1}', 40, 108, 15, bold: true);
  const stops = ['North Stop', 'Library', 'Field', 'South Stop'];
  for (final (i, stop) in stops.indexed) {
    write(stop, 44 + i * 130, 142, 11, bold: true);
  }
  for (var row = 0; row < 26; row++) {
    final y = 164.0 + row * 24;
    if (row.isEven) {
      canvas.drawRect(
        ui.Rect.fromLTWH(36, y - 4, size.width - 72, 24),
        ui.Paint()..color = grey.withValues(alpha: .5),
      );
    }
    for (var i = 0; i < stops.length; i++) {
      final at = 6 * 60 + page * 390 + row * 15 + i * 4;
      final hour = '${at ~/ 60 % 24}'.padLeft(2, '0');
      write('$hour:${'${at % 60}'.padLeft(2, '0')}', 44 + i * 130, y, 11);
    }
  }
}
