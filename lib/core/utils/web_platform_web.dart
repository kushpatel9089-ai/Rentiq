import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Returns `true` when running inside Safari/WebKit on iPhone/iPad
/// (including iPadOS desktop mode) or in a standalone home-screen PWA.
bool get isIOSOrStandaloneWeb {
  try {
    final nav = globalContext['navigator'] as JSObject?;
    if (nav == null) return false;
    final ua = (nav['userAgent'] as JSString?)?.toDart ?? '';
    final platform = (nav['platform'] as JSString?)?.toDart ?? '';
    final maxTouch = (nav['maxTouchPoints'] as JSNumber?)?.toDartInt ?? 0;
    final navStandalone = (nav['standalone'] as JSBoolean?)?.toDart ?? false;

    final isIOS = RegExp(r'iPhone|iPad|iPod', caseSensitive: false).hasMatch(ua) ||
        ((RegExp(r'Macintosh', caseSensitive: false).hasMatch(ua) ||
                platform == 'MacIntel') &&
            maxTouch > 1);

    var mediaStandalone = false;
    try {
      final mql = globalContext.callMethod<JSObject?>(
        'matchMedia'.toJS,
        '(display-mode: standalone)'.toJS,
      );
      if (mql != null) {
        mediaStandalone = (mql['matches'] as JSBoolean?)?.toDart ?? false;
      }
    } catch (_) {}

    return isIOS || navStandalone || mediaStandalone;
  } catch (_) {
    return false;
  }
}
