import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Saves PDF bytes to the device's Downloads directory on Android (with safe
/// scoped-storage fallback to external/app documents directory) and returns path.
Future<String?> savePdfBytesToDevice({
  required Uint8List bytes,
  required String fileName,
}) async {
  final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  if (Platform.isAndroid) {
    final publicDownloads = Directory('/storage/emulated/0/Download');
    try {
      if (await publicDownloads.exists()) {
        final target = File('${publicDownloads.path}/$safeName');
        await target.writeAsBytes(bytes, flush: true);
        return target.path;
      }
    } catch (_) {
      // Android 11+ scoped storage restriction: fall back to app-specific Downloads dir.
    }
    final extDownloads = await getDownloadsDirectory();
    if (extDownloads != null) {
      await extDownloads.create(recursive: true);
      final target = File('${extDownloads.path}/$safeName');
      await target.writeAsBytes(bytes, flush: true);
      return target.path;
    }
  } else {
    try {
      final downloadsDir = await getDownloadsDirectory();
      if (downloadsDir != null) {
        await downloadsDir.create(recursive: true);
        final target = File('${downloadsDir.path}${Platform.pathSeparator}$safeName');
        await target.writeAsBytes(bytes, flush: true);
        return target.path;
      }
    } catch (_) {}
  }

  final dir = await getApplicationDocumentsDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}$safeName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
