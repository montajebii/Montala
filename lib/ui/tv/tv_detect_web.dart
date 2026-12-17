/// TV detection in the browser (Tizen, webOS, Android TV browsers, ...).
///
/// The reliable switch is the `?tv=1` query parameter; it is what the TV
/// packaging documentation recommends. Everything else is a heuristic:
/// a known TV user agent, or a large screen with no fine pointer (no mouse).
library;

import 'package:web/web.dart' as web;

Future<bool> detectTvPlatform() async {
  final query = Uri.base.queryParameters;
  final flag = query['tv']?.toLowerCase();
  if (flag == '1' || flag == 'true') return true;
  if (flag == '0' || flag == 'false') return false;

  final ua = web.window.navigator.userAgent.toLowerCase();
  const tvAgents = [
    'web0s', 'webos', 'tizen', 'smart-tv', 'smarttv', 'hbbtv', 'netcast',
    'viera', 'bravia', 'googletv', 'android tv', 'aft',
  ];
  if (tvAgents.any(ua.contains)) return true;

  try {
    final noFinePointer =
        !web.window.matchMedia('(any-pointer: fine)').matches;
    if (noFinePointer && web.window.innerWidth >= 1100) return true;
  } catch (_) {
    // matchMedia is always there in practice; never let detection break boot.
  }
  return false;
}
