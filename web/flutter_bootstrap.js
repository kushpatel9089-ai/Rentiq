{{flutter_js}}
{{flutter_build_config}}

// Boot without registering Flutter's deprecated self-unregistering service worker;
// Rentiq registers `/sw.js` with app-shell caching and an update prompt in index.html.
_flutter.loader.load();
