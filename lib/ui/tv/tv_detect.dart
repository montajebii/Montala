/// Platform TV detection, picked at compile time: browser APIs on the web,
/// a small Android platform channel on native platforms.
library;

export 'tv_detect_io.dart' if (dart.library.js_interop) 'tv_detect_web.dart';
