/// "How old is this data?" line for the launcher.
///
/// Every tool computes from the locally stored price history, so a user who
/// never refreshes sees months-old numbers with no hint that they are old.
library;

import 'package:flutter/material.dart';

import '../../core/util/jalali.dart';
import '../app_scope.dart';
import '../theme.dart';

class PriceFreshnessLine extends StatelessWidget {
  const PriceFreshnessLine({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) {
        final last = settings.lastUpdate;
        final String text;
        final IconData icon;
        final Color color;

        if (last == null) {
          // Bundled data only: usable, but worth saying out loud.
          icon = Icons.cloud_off_outlined;
          color = MontalaColors.inkMuted;
          text = 'قیمت‌ها از نسخهٔ همراه برنامه خوانده می‌شوند؛ برای داده‌های '
              'تازه، به‌روزرسانی را بزنید.';
        } else if (settings.isStale()) {
          icon = Icons.schedule;
          color = MontalaColors.gold;
          text = 'قیمت‌ها ممکن است کهنه باشند — آخرین به‌روزرسانی '
              '${formatJalali(last)}.';
        } else {
          icon = Icons.cloud_done_outlined;
          color = MontalaColors.inkMuted;
          text = 'داده‌های قیمت تازه‌اند — آخرین به‌روزرسانی '
              '${formatJalali(last)}.';
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.6,
                    color: MontalaColors.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
