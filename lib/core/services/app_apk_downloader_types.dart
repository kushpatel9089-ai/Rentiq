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
