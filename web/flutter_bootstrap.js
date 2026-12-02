{{flutter_js}}
{{flutter_build_config}}

// CanvasKit comes from this site, not from www.gstatic.com.
//
// A default `flutter build web` points the engine at
// https://www.gstatic.com/flutter-canvaskit/<engine-revision>/, but that host is
// unreachable in Iran. The engine then never finishes initializing, so no first
// frame is ever painted and the app stays on its loading screen forever.
// `flutter build web` copies the whole CanvasKit bundle (canvaskit/ plus its
// chromium/ and webparagraph/ variants) into the build output, so a relative
// base URL here keeps working on any host and sub-path.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: 'canvaskit/',
  },
});
