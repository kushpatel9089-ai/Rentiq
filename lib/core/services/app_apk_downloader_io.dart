import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'app_apk_downloader_types.dart';

/// Downloads an Android APK using up to [chunkCount] parallel HTTP `Range`
/// connections (dramatically faster than single-stream browser downloads on
/// throttled mobile networks) and merges them cleanly into `cache/updates/`.
///
/// Automatically resolves redirects once so all 4 connections hit the final
/// CDN edge directly, retries transient chunk errors once, and falls back to
/// single-stream download when the server does not advertise byte ranges.
Future<String?> downloadApkWithParallelChunks({
  required String url,
  required void Function(ApkDownloadProgress progress) onProgress,
  required ApkDownloadCancelToken cancelToken,
  int chunkCount = 4,
}) async {
  final cacheRoot = await getTemporaryDirectory();
  final updatesDir = Directory('${cacheRoot.path}/updates');
  if (!await updatesDir.exists()) {
    await updatesDir.create(recursive: true);
  }
  final outPath = '${updatesDir.path}/rentiq_update.apk';
  final outFile = File(outPath);
  if (await outFile.exists()) {
    await outFile.delete();
  }

  // 1. Probe redirect chain + Content-Length + Accept-Ranges once.
  final probeClient = http.Client();
  Uri finalUri = Uri.parse(url);
  var totalBytes = -1;
  var supportsRanges = false;
  try {
    final headReq = http.Request('HEAD', finalUri)..followRedirects = true;
    final headResp =
        await probeClient.send(headReq).timeout(const Duration(seconds: 12));
    if (headResp.request != null) {
      finalUri = headResp.request!.url;
    }
    totalBytes = headResp.contentLength ?? -1;
    final acceptRanges =
        (headResp.headers['accept-ranges'] ?? '').toLowerCase();
    supportsRanges = acceptRanges.contains('bytes') && totalBytes > 2 * 1024 * 1024;
    await headResp.stream.drain<void>();
  } catch (_) {
    // Proceed cleanly to single-stream fallback on HEAD failure.
  } finally {
    probeClient.close();
  }

  if (cancelToken.isCancelled) return null;

  final startedAt = DateTime.now();
  var lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  void emitProgress(int received, int total, int activeChunks, {bool force = false}) {
    final now = DateTime.now();
    if (!force && now.difference(lastNotify).inMilliseconds < 110) return;
    lastNotify = now;
    final elapsedSec =
        (now.difference(startedAt).inMilliseconds / 1000.0).clamp(0.1, 3600.0);
    onProgress((
      receivedBytes: received,
      totalBytes: total,
      speedBytesPerSec: received / elapsedSec,
      activeChunks: activeChunks,
    ));
  }

  // 2. Fallback: single-stream download when Range is unavailable.
  if (!supportsRanges || totalBytes <= 0) {
    final client = http.Client();
    cancelToken.addListener(client.close);
    try {
      final req = http.Request('GET', finalUri)..followRedirects = true;
      final resp = await client.send(req).timeout(const Duration(seconds: 25));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('Download failed (HTTP ${resp.statusCode})');
      }
      final knownTotal = resp.contentLength ?? totalBytes;
      final sink = outFile.openWrite();
      var received = 0;
      await for (final chunk in resp.stream) {
        if (cancelToken.isCancelled) {
          await sink.close();
          if (await outFile.exists()) await outFile.delete();
          return null;
        }
        sink.add(chunk);
        received += chunk.length;
        emitProgress(received, knownTotal, 1);
      }
      await sink.flush();
      await sink.close();
      emitProgress(received, received > knownTotal ? received : knownTotal, 1,
          force: true);
      return outPath;
    } finally {
      client.close();
    }
  }

  // 3. Parallel multi-chunk HTTP Range download!
  final ranges = buildByteRanges(totalBytes, chunkCount);
  final chunkProgress = List<int>.filled(ranges.length, 0);
  final partPaths = List<String>.generate(
    ranges.length,
    (i) => '${updatesDir.path}/rentiq_part_$i.tmp',
  );

  Future<void> downloadRange(int index) async {
    final range = ranges[index];
    final partFile = File(partPaths[index]);

    for (var attempt = 0; attempt < 2; attempt++) {
      if (cancelToken.isCancelled) return;
      chunkProgress[index] = 0;
      final client = http.Client();
      cancelToken.addListener(client.close);
      IOSink? sink;
      try {
        final req = http.Request('GET', finalUri)
          ..followRedirects = true
          ..headers['Range'] = 'bytes=${range.start}-${range.end}';
        final resp =
            await client.send(req).timeout(const Duration(seconds: 20));
        if (resp.statusCode != 206 && resp.statusCode != 200) {
          throw HttpException('Chunk $index HTTP ${resp.statusCode}');
        }
        sink = partFile.openWrite();
        await for (final bytes in resp.stream) {
          if (cancelToken.isCancelled) return;
          sink.add(bytes);
          chunkProgress[index] += bytes.length;
          final totalReceived = chunkProgress.fold<int>(0, (a, b) => a + b);
          emitProgress(totalReceived, totalBytes, ranges.length);
        }
        await sink.flush();
        await sink.close();
        sink = null;
        return;
      } catch (e) {
        if (sink != null) {
          await sink.close();
        }
        if (cancelToken.isCancelled || attempt == 1) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      } finally {
        client.close();
      }
    }
  }

  try {
    await Future.wait(
      List.generate(ranges.length, (i) => downloadRange(i)),
    );
    if (cancelToken.isCancelled) {
      return null;
    }

    // Merge parts cleanly in exact byte order.
    final outSink = outFile.openWrite();
    for (final p in partPaths) {
      final f = File(p);
      await outSink.addStream(f.openRead());
      await f.delete();
    }
    await outSink.flush();
    await outSink.close();
    emitProgress(totalBytes, totalBytes, ranges.length, force: true);
    return outPath;
  } finally {
    for (final p in partPaths) {
      final f = File(p);
      if (await f.exists()) {
        await f.delete();
      }
    }
  }
}
