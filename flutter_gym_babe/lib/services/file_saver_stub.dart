import 'dart:typed_data';

Future<void> saveBytesAsFile({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) async {
  throw UnsupportedError('Download file hanya didukung di versi web.');
}
