/// Web-only hint for iPhone/iPad users: Safari has no install prompt, so the
/// app has to tell them how to add itself to the home screen.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../theme.dart';

/// Whether the hint makes sense here: only in a browser on iOS, where Safari
/// offers no `beforeinstallprompt` and no install button of its own.
bool get canOfferIosInstallHint =>
    kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// One-time, dismissible card explaining Safari's Share → Add to Home Screen.
///
/// The card hides itself once dismissed; the flag lives in [Settings], so it
/// never comes back on that device.
class IosInstallHintCard extends StatefulWidget {
  const IosInstallHintCard({super.key});

  @override
  State<IosInstallHintCard> createState() => _IosInstallHintCardState();
}

class _IosInstallHintCardState extends State<IosInstallHintCard> {
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    // Reading the flag after the first frame keeps this widget free of a
    // settings dependency during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (AppScope.of(context).settings.iosInstallHintSeen) {
        setState(() => _visible = false);
      }
    });
  }

  void _dismiss() {
    // Write the flag first: hiding the card without persisting it would only
    // postpone the same hint to the next launch.
    AppScope.of(context).settings.markIosInstallHintSeen();
    setState(() => _visible = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(Space.l),
      decoration: BoxDecoration(
        color: MontalaColors.surfaceCard,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: MontalaColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: MontalaColors.goldSoft,
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.ios_share,
                    size: 22, color: MontalaColors.gold),
              ),
              const SizedBox(width: Space.m),
              const Expanded(
                child: Text(
                  'مُنتَلا را روی آیفون نصب کنید',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.m),
          const Text(
            'در Safari دکمهٔ «اشتراک‌گذاری» را بزنید و «افزودن به صفحهٔ خانه» '
            'را انتخاب کنید؛ مُنتَلا مثل یک برنامه باز می‌شود و آفلاین هم کار '
            'می‌کند.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.8,
              color: MontalaColors.inkMuted,
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: _dismiss,
              child: const Text('متوجه شدم'),
            ),
          ),
        ],
      ),
    );
  }
}
