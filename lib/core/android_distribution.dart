/// Distribution channel of the Android build, and helpers to open it.
///
/// The web build is the widest entry point to the app, so it points visitors
/// at the Android release on Myket.
library;

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Public Myket page of the Android release (`ir.m0nt.montala`).
const String kAndroidStoreUrl = 'https://myket.ir/app/ir.m0nt.montala';

/// Name shown to the user when referring to the store.
const String kAndroidStoreName = 'مایکت';

/// Whether the Android build should be offered here: only on the web build,
/// where the user is already in a browser and can install the native app.
const bool canOfferAndroidApp = kIsWeb;

/// Opens [kAndroidStoreUrl] in the browser (or the store app on Android).
/// Returns false when the platform refused to launch anything.
Future<bool> launchAndroidStore() async {
  try {
    return await launchUrl(
      Uri.parse(kAndroidStoreUrl),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    return false;
  }
}
