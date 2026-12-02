/// Web-only Android funnel: the one-time install prompt and the launcher
/// download button.
library;

import 'package:flutter/material.dart';

import '../../core/android_distribution.dart';
import '../theme.dart';

const String _kOpenFailed = 'باز کردن صفحهٔ مایکت ممکن نشد.';

/// Opens the store page and reports a launch failure to the user.
Future<void> openAndroidStore(BuildContext context) async {
  // Capture the messenger before the async gap: the caller's context may be
  // deactivated by the time the launch resolves.
  final messenger = ScaffoldMessenger.of(context);
  final opened = await launchAndroidStore();
  if (!opened) {
    messenger.showSnackBar(const SnackBar(content: Text(_kOpenFailed)));
  }
}

/// Persistent button for the web build, sitting under the toolbox.
class AndroidDownloadCard extends StatelessWidget {
  const AndroidDownloadCard({super.key});

  @override
  Widget build(BuildContext context) {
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
                  color: MontalaColors.gainSoft,
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.android,
                    size: 23, color: MontalaColors.gain),
              ),
              const SizedBox(width: Space.m),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'نسخهٔ اندروید مُنتَلا',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        height: 1.45,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'همان ابزارها، نصب‌شده روی گوشی — از $kAndroidStoreName '
                      'دریافت کنید.',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.65,
                        color: MontalaColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.m),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => openAndroidStore(context),
              icon: const Icon(Icons.download, size: 18),
              label: const Text('دریافت از $kAndroidStoreName'),
            ),
          ),
        ],
      ),
    );
  }
}

/// One-time suggestion to install the Android build. The caller records that
/// the prompt was shown, so it appears once per device.
Future<void> showAndroidInstallPrompt(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.android, size: 30, color: MontalaColors.gain),
      title: const Text('نسخهٔ اندروید هم هست'),
      content: const Text(
        'مُنتَلا روی $kAndroidStoreName منتشر شده است. برای نصب روی گوشی، '
        'نسخهٔ اندروید را دریافت کنید؛ نسخهٔ وب هم مثل قبل کار می‌کند.',
        style: TextStyle(fontSize: 12.5, height: 1.95),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('بعداً'),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            openAndroidStore(context);
          },
          icon: const Icon(Icons.download, size: 18),
          label: const Text('دریافت از $kAndroidStoreName'),
        ),
      ],
    ),
  );
}
