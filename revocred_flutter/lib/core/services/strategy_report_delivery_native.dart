import 'dart:ui' show Rect;
import 'dart:typed_data';

import 'package:printing/printing.dart';

/// The share sheet saves the file as it is ("Save to Files"). The print
/// preview used before would squeeze the one long page onto paper.
Future<void> deliverStrategyReportDownload(Uint8List bytes, String filename) =>
    Printing.sharePdf(bytes: bytes, filename: filename);

Future<void> deliverStrategyReportShare(
  Uint8List bytes,
  String filename, {
  Rect? bounds,
}) => Printing.sharePdf(bytes: bytes, filename: filename, bounds: bounds);
