import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/date_formatter.dart';
import '../services/cloud_sync_service.dart';

/// شريط التاريخ العلوي: يعرض التاريخ الهجري أولاً يليه التاريخ الميلادي
class TopDateHeader extends StatelessWidget {
  const TopDateHeader({
    super.key,
    required this.syncStatus,
    required this.onSyncTap,
    this._date,
  });

  final SyncStatus syncStatus;
  final VoidCallback onSyncTap;
  final DateTime? _date;

  @override
  Widget build(BuildContext context) {
    final now = _date ?? DateTime.now();
    final hijri = DateFormatter.formatHijri(now);
    final gregorian = DateFormatter.formatGregorian(now);

    final (IconData icon, Color color, String tooltip) = switch (syncStatus) {
      SyncStatus.synced => (
          Icons.cloud_done_outlined,
          AppConstants.primaryColor,
          'متزامن سحابياً',
        ),
      SyncStatus.syncing => (
          Icons.cloud_sync_outlined,
          AppConstants.goldAccent,
          'جارٍ المزامنة...',
        ),
      SyncStatus.pendingUpload => (
          Icons.cloud_upload_outlined,
          AppConstants.goldAccent,
          'بانتظار المزامنة',
        ),
      SyncStatus.notSignedIn => (
          Icons.cloud_off_outlined,
          AppConstants.mutedInkColor,
          'غير مسجّل الدخول',
        ),
      SyncStatus.error => (
          Icons.error_outline,
          AppConstants.dangerColor,
          'تعذّرت المزامنة',
        ),
      SyncStatus.offlineLocal => (
          Icons.offline_pin_outlined,
          AppConstants.mutedInkColor,
          'حفظ محلي (Offline)',
        ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: AppConstants.surfaceSubtle,
        border: Border(
          bottom: BorderSide(color: AppConstants.borderColor, width: 0.8),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_today_outlined,
            size: 14.5,
            color: AppConstants.primaryColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                // التاريخ الهجري أولاً
                Text(
                  hijri,
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 12.8,
                    fontWeight: FontWeight.w700,
                    color: AppConstants.primaryColor,
                    height: 1.45,
                  ),
                ),
                Text(
                  '|',
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 12,
                    color: AppConstants.mutedInkColor.withValues(alpha: 0.5),
                    height: 1.45,
                  ),
                ),
                // يليه التاريخ الميلادي
                Text(
                  gregorian,
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 12.3,
                    fontWeight: FontWeight.w500,
                    color: AppConstants.mutedInkColor,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: tooltip,
            child: InkWell(
              onTap: onSyncTap,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(icon, size: 17, color: color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
