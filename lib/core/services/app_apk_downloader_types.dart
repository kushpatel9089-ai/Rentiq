typedef ApkDownloadProgress = ({
  int receivedBytes,
  int totalBytes,
  double speedBytesPerSec,
  int activeChunks,
});

/// Cancellation token for an in-flight APK download.
class ApkDownloadCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  final List<void Function()> _listeners = [];

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final l in List<void Function()>.from(_listeners)) {
      l();
    }
    _listeners.clear();
  }
}

/// Minimum plausible size for a valid Rentiq Android APK (1 MB).
const int minValidApkBytes = 1024 * 1024;

/// Standard ZIP/APK local file header magic bytes (`PK\x03\x04`).
const List<int> zipApkMagicBytes = [0x50, 0x4B, 0x03, 0x04];

/// Returns `true` when [headerBytes] starts with the ZIP/APK magic signature.
bool hasValidApkMagicBytes(List<int> headerBytes) {
  if (headerBytes.length < zipApkMagicBytes.length) return false;
  for (var i = 0; i < zipApkMagicBytes.length; i++) {
    if (headerBytes[i] != zipApkMagicBytes[i]) return false;
  }
  return true;
}

/// Validates downloaded APK byte size and ZIP/APK header magic bytes.
/// Returns `null` when valid, or a short human-readable failure reason.
String? validateApkMetadata({
  required int actualBytes,
  required int expectedBytes,
  required List<int> headerBytes,
}) {
  if (actualBytes < minValidApkBytes) {
    return 'file is too small ($actualBytes bytes)';
  }
  if (expectedBytes > 0 && actualBytes != expectedBytes) {
    return 'incomplete download ($actualBytes of $expectedBytes bytes)';
  }
  if (!hasValidApkMagicBytes(headerBytes)) {
    return 'invalid APK archive header';
  }
  return null;
}

/// Computes [chunkCount] inclusive byte ranges covering `0 .. totalBytes - 1`.
List<({int start, int end})> buildByteRanges(int totalBytes, int chunkCount) {
  if (totalBytes <= 0 || chunkCount <= 1) {
    return [(start: 0, end: totalBytes > 0 ? totalBytes - 1 : 0)];
  }
  final safeChunks = chunkCount.clamp(1, totalBytes);
  final chunkSize = totalBytes ~/ safeChunks;
  final ranges = <({int start, int end})>[];
  for (var i = 0; i < safeChunks; i++) {
    final start = i * chunkSize;
    final end = (i == safeChunks - 1) ? totalBytes - 1 : start + chunkSize - 1;
    ranges.add((start: start, end: end));
  }
  return ranges;
}
