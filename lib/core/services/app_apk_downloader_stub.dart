import 'app_apk_downloader_types.dart';

/// Web/non-IO stub — in-app file download is only used on Android.
Future<String?> downloadApkWithParallelChunks({
  required String url,
  required void Function(ApkDownloadProgress progress) onProgress,
  required ApkDownloadCancelToken cancelToken,
  int chunkCount = 4,
}) async {
  throw UnsupportedError('In-app APK download is only available on Android.');
}
