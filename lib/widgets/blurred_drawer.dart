import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/date_formatter.dart';
import '../screens/about/about_screen.dart';
import '../services/cloud_sync_service.dart';
import '../state/app_state.dart';

/// القائمة الجانبية (Drawer) لجميع الأقسام السبعة مع تغبيش (Blur) فعلي للخلفية
class BlurredAppDrawer extends StatelessWidget {
  const BlurredAppDrawer({
    super.key,
    required this.animation,
    required this.appState,
    required this.onSelectSection,
    required this.onClose,
    required this.onSignInTap,
    required this.onSignOutTap,
    required this.onSyncTap,
  });

  final Animation<double> animation;
  final AppState appState;
  final ValueChanged<AppSection> onSelectSection;
  final VoidCallback onClose;
  final VoidCallback onSignInTap;
  final VoidCallback onSignOutTap;
  final VoidCallback onSyncTap;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final drawerWidth = (width * 0.80).clamp(260.0, 325.0);

    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(animation.value);
        if (t <= 0.001) return const SizedBox.shrink();

        return Stack(
          fit: StackFit.expand,
          children: [
            // طبقة التغبيش/الضبابية (Blurring) على الخلفية بالكامل
            GestureDetector(
              onTap: onClose,
              behavior: HitTestBehavior.opaque,
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: 10.0 * t,
                  sigmaY: 10.0 * t,
                ),
                child: Container(
                  color: Colors.black.withValues(alpha: 0.24 * t),
                ),
              ),
            ),
            // لوحة القائمة الجانبية تنزلق من اليمين (RTL)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionalTranslation(
                translation: Offset(1.0 - t, 0.0),
                child: SizedBox(
                  width: drawerWidth,
                  height: double.infinity,
                  child: child,
                ),
              ),
            ),
          ],
        );
      },
      child: _DrawerPanel(
        appState: appState,
        onSelectSection: onSelectSection,
        onClose: onClose,
        onSignInTap: onSignInTap,
        onSignOutTap: onSignOutTap,
        onSyncTap: onSyncTap,
      ),
    );
  }
}

class _DrawerPanel extends StatelessWidget {
  const _DrawerPanel({
    required this.appState,
    required this.onSelectSection,
    required this.onClose,
    required this.onSignInTap,
    required this.onSignOutTap,
    required this.onSyncTap,
  });

  final AppState appState;
  final ValueChanged<AppSection> onSelectSection;
  final VoidCallback onClose;
  final VoidCallback onSignInTap;
  final VoidCallback onSignOutTap;
  final VoidCallback onSyncTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final user = appState.user;

    return Material(
      color: AppConstants.pureWhite.withValues(alpha: 0.96),
      elevation: 16,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      borderRadius: const BorderRadiusDirectional.only(
        topEnd: Radius.circular(24),
        bottomEnd: Radius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: Column(
          children: [
            // ترويسة القائمة باسم التطبيق والتشكيل الكامل
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              decoration: const BoxDecoration(
                color: AppConstants.pureWhite,
                border: Border(
                  bottom: BorderSide(color: AppConstants.borderColor),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppConstants.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppConstants.primaryColor.withValues(alpha: 0.2),
                      ),
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: AppConstants.primaryColor,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          AppConstants.appName,
                          style: TextStyle(
                            fontFamily: AppConstants.fontFamily,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: AppConstants.primaryDark,
                            height: 1.4,
                          ),
                        ),
                        Text(
                          DateFormatter.formatHijri(now),
                          style: const TextStyle(
                            fontFamily: AppConstants.fontFamily,
                            fontSize: 11.5,
                            color: AppConstants.mutedInkColor,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded, size: 21),
                    tooltip: 'إغلاق القائمة',
                    color: AppConstants.mutedInkColor,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),

            // قائمة الأقسام السبعة كاملة
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      'الأقسام',
                      style: TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.mutedInkColor,
                      ),
                    ),
                  ),
                  for (final section in AppSection.values)
                    _DrawerSectionTile(
                      section: section,
                      selected: appState.currentSection == section,
                      onTap: () => onSelectSection(section),
                    ),
                  const Divider(height: 14),
                  ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.explore_outlined,
                      size: 20,
                      color: AppConstants.mutedInkColor,
                    ),
                    title: const Text(
                      AboutScreen.title,
                      style: TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 14.5,
                      ),
                    ),
                    onTap: () {
                      onClose();
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AboutScreen()),
                      );
                    },
                  ),
                ],
              ),
            ),

            // بطاقة حساب Google والمزامنة السحابية أسفل القائمة
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppConstants.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppConstants.borderColor),
              ),
              child: user == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              appState.isFirebaseConfigured
                                  ? Icons.cloud_outlined
                                  : Icons.offline_pin_outlined,
                              size: 18,
                              color: AppConstants.primaryColor,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                appState.isFirebaseConfigured
                                    ? 'المزامنة السحابية جاهزة'
                                    : 'الوضع المحلي (Offline) نشط',
                                style: const TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppConstants.inkColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          onPressed: onSignInTap,
                          icon: const Icon(Icons.account_circle_outlined, size: 19),
                          label: const Text('تسجيل الدخول بحساب جوجل'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            textStyle: const TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: AppConstants.primaryLight,
                              backgroundImage: user.photoUrl != null
                                  ? NetworkImage(user.photoUrl!)
                                  : null,
                              child: user.photoUrl == null
                                  ? const Icon(
                                      Icons.person_rounded,
                                      color: AppConstants.primaryColor,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: AppConstants.fontFamily,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    user.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: AppConstants.fontFamily,
                                      fontSize: 11.5,
                                      color: AppConstants.mutedInkColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _syncLabel(appState.syncStatus),
                                style: const TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 11.5,
                                  color: AppConstants.mutedInkColor,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: onSyncTap,
                              icon: const Icon(Icons.sync_rounded, size: 16),
                              label: const Text('مزامنة'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                            IconButton(
                              onPressed: onSignOutTap,
                              icon: const Icon(Icons.logout_rounded, size: 18),
                              tooltip: 'تسجيل الخروج',
                              color: AppConstants.dangerColor,
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _syncLabel(SyncStatus status) => switch (status) {
        SyncStatus.synced => 'متزامن سحابياً',
        SyncStatus.syncing => 'جارٍ المزامنة...',
        SyncStatus.pendingUpload => 'بانتظار الرفع التلقائي',
        SyncStatus.error => 'تعذّرت المزامنة',
        SyncStatus.notSignedIn => 'غير متصل بالحساب',
        SyncStatus.offlineLocal => 'حفظ محلي (Offline)',
      };
}

class _DrawerSectionTile extends StatelessWidget {
  const _DrawerSectionTile({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final AppSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected ? AppConstants.primaryLight : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(
                  selected ? section.activeIcon : section.icon,
                  size: 20,
                  color: selected
                      ? AppConstants.primaryColor
                      : AppConstants.mutedInkColor,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    section.drawerTitle,
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? AppConstants.primaryDark
                          : AppConstants.inkColor,
                      height: 1.4,
                    ),
                  ),
                ),
                if (selected)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppConstants.primaryColor,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
