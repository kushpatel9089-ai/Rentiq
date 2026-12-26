import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'app_apk_downloader_types.dart';

int _activeDownloads = 0;
int _runSequence = 0;
final Random _rng = Random();

class _RangeUnsupportedException implements Exception {
  const _RangeUnsupportedException(this.message);
  final String message;

  @override
  String toString() => message;
}

Future<void> _safeCloseSink(IOSink? sink) async {
  if (sink == null) return;
  try {
    await sink.close();
  } catch (_) {}
}

Future<void> _safeDeleteFile(File file) async {
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}

Future<void> _safeDeleteDir(Directory dir) async {
  try {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {}
}

Future<void> _cleanupStaleUpdates(Directory updatesDir) async {
  try {
    if (!await updatesDir.exists()) return;
    await for (final entity in updatesDir.list(followLinks: false)) {
      try {
        await entity.delete(recursive: true);
      } catch (_) {}
    }
  } catch (_) {}
}

/// Downloads an Android APK using up to [chunkCount] parallel HTTP `Range`
/// connections (dramatically faster than single-stream browser downloads on
/// throttled mobile networks) and merges them cleanly inside an isolated
/// per-download temp directory under `cache/updates/`.
///
/// Safety guarantees:
/// - Concurrent calls never share temp files (eliminating `PathNotFoundException`).
/// - Strictly requires HTTP `206` and exact chunk byte counts; if a server or
///   proxy ignores `Range` (returns `200`) or a chunk fails, automatically falls
///   back to a single-stream download.
/// - Verifies final file length and ZIP/APK magic bytes (`PK\x03\x04`) before
///   returning so Android never sees a corrupt archive.
Future<String?> downloadApkWithParallelChunks({
  required String url,
  required void Function(ApkDownloadProgress progress) onProgress,
  required ApkDownloadCancelToken cancelToken,
  int chunkCount = 4,
}) async {
  final cacheRoot = await getTemporaryDirectory();
  final updatesDir = Directory('${cacheRoot.path}/updates');

  // Purge stale files from previous runs only when no download is active.
  if (_activeDownloads == 0) {
    await _cleanupStaleUpdates(updatesDir);
  }
  _activeDownloads++;

  final runId =
      'run_${DateTime.now().millisecondsSinceEpoch}_${++_runSequence}_${_rng.nextInt(9999)}';
  final runDir = Directory('${updatesDir.path}/$runId');
  final outPath = '${runDir.path}/rentiq_update.apk';
  final outFile = File(outPath);
  var keepOutput = false;

  try {
    await runDir.create(recursive: true);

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
      if (headResp.statusCode >= 200 && headResp.statusCode < 300) {
        totalBytes = headResp.contentLength ?? -1;
        final acceptRanges =
            (headResp.headers['accept-ranges'] ?? '').toLowerCase();
        supportsRanges =
            acceptRanges.contains('bytes') && totalBytes > 2 * 1024 * 1024;
      }
      await headResp.stream.drain<void>();
    } catch (_) {
      // Proceed cleanly to single-stream fallback on HEAD failure.
    } finally {
      probeClient.close();
    }

    if (cancelToken.isCancelled) return null;

    final startedAt = DateTime.now();
    var lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

    void emitProgress(
      int received,
      int total,
      int activeChunks, {
      bool force = false,
    }) {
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

    Future<int> downloadSingleStream() async {
      await _safeDeleteFile(outFile);
      await outFile.parent.create(recursive: true);

      final client = http.Client();
      cancelToken.addListener(client.close);
      IOSink? sink;
      try {
        final req = http.Request('GET', finalUri)..followRedirects = true;
        final resp =
            await client.send(req).timeout(const Duration(seconds: 25));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw HttpException('Download failed (HTTP ${resp.statusCode})');
        }
        final headerTotal = resp.contentLength ?? -1;
        final expectedTotal = headerTotal > 0 ? headerTotal : totalBytes;
        final activeSink = outFile.openWrite();
        sink = activeSink;
        var received = 0;
        await for (final chunk in resp.stream) {
          if (cancelToken.isCancelled) {
            await _safeCloseSink(activeSink);
            sink = null;
            await _safeDeleteFile(outFile);
            return -1;
          }
          activeSink.add(chunk);
          received += chunk.length;
          emitProgress(received, expectedTotal, 1);
        }
        await activeSink.flush();
        await activeSink.close();
        sink = null;
        emitProgress(
          received,
          received > expectedTotal ? received : expectedTotal,
          1,
          force: true,
        );
        return expectedTotal > 0 ? expectedTotal : received;
      } finally {
        await _safeCloseSink(sink);
        client.close();
      }
    }

    Future<int> downloadParallelRanges() async {
      final ranges = buildByteRanges(totalBytes, chunkCount);
      final chunkProgress = List<int>.filled(ranges.length, 0);
      final partPaths = List<String>.generate(
        ranges.length,
        (i) => '${runDir.path}/rentiq_part_$i.tmp',
      );

      Future<void> downloadRange(int index) async {
        final range = ranges[index];
        final expectedLen = range.end - range.start + 1;
        final partFile = File(partPaths[index]);

        for (var attempt = 0; attempt < 2; attempt++) {
          if (cancelToken.isCancelled) return;
          chunkProgress[index] = 0;
          await _safeDeleteFile(partFile);
          await partFile.parent.create(recursive: true);

          final client = http.Client();
          cancelToken.addListener(client.close);
          IOSink? sink;
          try {
            final req = http.Request('GET', finalUri)
              ..followRedirects = true
              ..headers['Range'] = 'bytes=${range.start}-${range.end}';
            final resp =
                await client.send(req).timeout(const Duration(seconds: 20));
            if (resp.statusCode == 200) {
              // Server ignored Range header and sent the full body; never merge.
              await resp.stream.drain<void>();
              throw const _RangeUnsupportedException(
                'Server returned HTTP 200 instead of 206 Partial Content.',
              );
            }
            if (resp.statusCode != 206) {
              throw HttpException('Chunk $index HTTP ${resp.statusCode}');
            }
            sink = partFile.openWrite();
            var written = 0;
            await for (final bytes in resp.stream) {
              if (cancelToken.isCancelled) return;
              sink.add(bytes);
              written += bytes.length;
              chunkProgress[index] = written;
              final totalReceived = chunkProgress.fold<int>(0, (a, b) => a + b);
              emitProgress(totalReceived, totalBytes, ranges.length);
            }
            await sink.flush();
            await sink.close();
            sink = null;

            if (written != expectedLen) {
              throw HttpException(
                'Chunk $index size mismatch ($written != $expectedLen)',
              );
            }
            return;
          } on _RangeUnsupportedException {
            await _safeCloseSink(sink);
            sink = null;
            await _safeDeleteFile(partFile);
            rethrow;
          } catch (_) {
            await _safeCloseSink(sink);
            sink = null;
            await _safeDeleteFile(partFile);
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
        if (cancelToken.isCancelled) return -1;

        await _safeDeleteFile(outFile);
        await outFile.parent.create(recursive: true);
        IOSink? outSink;
        try {
          outSink = outFile.openWrite();
          for (var i = 0; i < partPaths.length; i++) {
            final f = File(partPaths[i]);
            final expectedLen = ranges[i].end - ranges[i].start + 1;
            if (!await f.exists() || await f.length() != expectedLen) {
              throw HttpException('Chunk $i missing or incomplete during merge');
            }
            await outSink.addStream(f.openRead());
            await _safeDeleteFile(f);
          }
          await outSink.flush();
          await outSink.close();
          outSink = null;
        } finally {
          await _safeCloseSink(outSink);
        }
        emitProgress(totalBytes, totalBytes, ranges.length, force: true);
        return totalBytes;
      } finally {
        for (final p in partPaths) {
          await _safeDeleteFile(File(p));
        }
      }
    }

    int expectedFinalBytes;
    if (supportsRanges && totalBytes > 0) {
      try {
        expectedFinalBytes = await downloadParallelRanges();
      } catch (_) {
        if (cancelToken.isCancelled) return null;
        // Clean fallback to reliable single-stream download on any range error.
        expectedFinalBytes = await downloadSingleStream();
      }
    } else {
      expectedFinalBytes = await downloadSingleStream();
    }

    if (cancelToken.isCancelled || expectedFinalBytes < 0) return null;

    // 4. Verify downloaded file integrity before returning to native installer.
    if (!await outFile.exists()) {
      throw const FormatException('Downloaded update file could not be found.');
    }
    final actualBytes = await outFile.length();
    final headerBytes = <int>[];
    final raf = await outFile.open();
    try {
      headerBytes.addAll(await raf.read(zipApkMagicBytes.length));
    } finally {
      await raf.close();
    }
    final validationError = validateApkMetadata(
      actualBytes: actualBytes,
      expectedBytes: expectedFinalBytes,
      headerBytes: headerBytes,
    );
    if (validationError != null) {
      throw FormatException(
        'Downloaded update file is incomplete or invalid ($validationError). Please retry.',
      );
    }

    keepOutput = true;
    return outPath;
  } finally {
    if (!keepOutput) {
      await _safeDeleteDir(runDir);
    }
    _activeDownloads = max(0, _activeDownloads - 1);
  }
}
