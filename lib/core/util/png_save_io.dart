/// Saves PNG bytes to a file the user chooses (native platforms).
///
/// Mirrors the CSV export in `networth_screen.dart`: `file_picker`'s static
/// `saveFile`, which writes the bytes itself on Android and asks for a path on
/// desktop. The web build uses `png_save_web.dart` instead.
library;

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Asks for a destination and writes [bytes] there. Returns false when the user
/// cancels.
Future<bool> savePng(Uint8List bytes, String fileName) async {
  final path = await FilePicker.saveFile(
    fileName: fileName,
    mimeType: 'image/png',
    bytes: bytes,
  );
  return path != null;
}
