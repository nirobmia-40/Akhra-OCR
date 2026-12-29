import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Exports the rendered note (Bengali text, math, colors) to a PDF.
/// The note is captured as an image so Bengali shaping and LaTeX math
/// look exactly like on screen, then sliced across A4 pages.
class PdfService {
  static Future<void> exportBoundary(
    GlobalKey boundaryKey, {
    required String filename,
  }) async {
    final boundary =
        boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) {
      throw StateError('Nothing to export.');
    }

    final image = await boundary.toImage(pixelRatio: 2.5);
    final pageFormat = PdfPageFormat.a4;
    const margin = 24.0;
    final contentWidth = pageFormat.width - margin * 2;
    final contentHeight = pageFormat.height - margin * 2;
    final scale = contentWidth / image.width;
    final sliceHeight = (contentHeight / scale).floor().clamp(1, image.height);

    final doc = pw.Document();
    var y = 0;
    while (y < image.height) {
      final h = (y + sliceHeight > image.height)
          ? image.height - y
          : sliceHeight;
      final png = await _slicePng(image, y, h);
      final mem = pw.MemoryImage(png);
      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          margin: const pw.EdgeInsets.all(margin),
          build: (_) => pw.Align(
            alignment: pw.Alignment.topLeft,
            child: pw.Image(mem, width: contentWidth, fit: pw.BoxFit.contain),
          ),
        ),
      );
      y += h;
    }

    final bytes = await doc.save();
    image.dispose();
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static Future<Uint8List> _slicePng(
    ui.Image image,
    int startY,
    int height,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(
        0,
        startY.toDouble(),
        image.width.toDouble(),
        height.toDouble(),
      ),
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), height.toDouble()),
      ui.Paint(),
    );
    final picture = recorder.endRecording();
    final sub = await picture.toImage(image.width, height);
    final data = await sub.toByteData(format: ui.ImageByteFormat.png);
    sub.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }
}
