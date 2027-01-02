import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_constants.dart';
import '../models/book_model.dart';
import '../services/cloud_sync_service.dart';
import '../state/app_state.dart';
import '../widgets/blurred_drawer.dart';
import '../widgets/top_date_header.dart';
import 'calculator/calculator_screen.dart';
import 'heart/heart_exercises_screen.dart';
import 'counter/matn_counter_screen.dart';
import 'library/library_screen.dart';
import 'notes/notes_screen.dart';
import 'quran/quran_tracker_screen.dart';
import 'tasks/tasks_screen.dart';
import 'writing/writing_screen.dart';

/// الهيكل الرئيسي للتطبيق:
/// - شريط التاريخ العلوي (الهجري أولاً يليه الميلادي)
/// - أيقونة القائمة الجانبية (☰) تفتح قائمة الأقسام السبعة مع تغبيش الخلفية
/// - شريط التنقل السفلي للأقسام الخمسة الأساسية
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drawerController;

  @override
  void initState() {
    super.initState();
    _drawerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final appState = context.read<AppState>();
      final settings = appState.readerSettings;
      final book = appState.findBook(settings.lastBookId ?? '');
      if (settings.openLastBook && book != null) openBook(context, book);
    });
  }

  @override
  void dispose() {
    _drawerController.dispose();
    super.dispose();
  }

  void _openDrawer() {
    FocusScope.of(context).unfocus();
    _drawerController.forward();
  }

  void _closeDrawer() {
    _drawerController.reverse();
  }

  Future<void> _handleSignIn(AppState appState) async {
    final error = await appState.signInWithGoogle();
    if (!mounted) return;
    if (error != null) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('تسجيل الدخول بحساب جوجل'),
          content: Text(error),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('حسناً'),
            ),
          ],
        ),
      );
    } else if (appState.user != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('أهلاً بك ${appState.user!.displayName}، بدأت المزامنة.'),
        ),
      );
    }
  }

  Future<void> _showSyncStatusSheet(AppState appState) async {
    final user = appState.user;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الحساب والمزامنة السحابية',
                style: TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                switch (appState.syncStatus) {
                  SyncStatus.synced => appState.syncMessage ??
                      'جميع بياناتك وتقدمك محفوظة محلياً ومتزامنة مع السحابة.',
                  SyncStatus.syncing => 'جارٍ مزامنة بياناتك الآن...',
                  SyncStatus.pendingUpload => 'التعديلات محفوظة محلياً وستُرفع تلقائياً عند توفر الاتصال.',
                  SyncStatus.notSignedIn => 'سجّل الدخول عبر حساب جوجل لحفظ ومزامنة بياناتك على السحابة.',
                  SyncStatus.error => appState.syncMessage ?? 'حدث خطأ أثناء المزامنة.',
                  SyncStatus.offlineLocal =>
                    'المزامنة السحابية غير مفعّلة في هذه النسخة. بياناتك محفوظة بأمان على جهازك.',
                },
                style: const TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 14,
                  color: AppConstants.mutedInkColor,
                ),
              ),
              if (user != null) ...[
                const SizedBox(height: 8),
                ListenableBuilder(
                  listenable: appState,
                  builder: (context, _) => Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('رفع ملفات PDF تلقائياً'),
                        value: appState.pdfAutoUpload,
                        activeTrackColor: AppConstants.primaryColor,
                        onChanged: (v) =>
                            appState.setPdfSyncOptions(autoUpload: v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('الرفع عبر الواي فاي فقط'),
                        subtitle: const Text('لتوفير بيانات الهاتف'),
                        value: appState.pdfWifiOnly,
                        activeTrackColor: AppConstants.primaryColor,
                        onChanged: appState.pdfAutoUpload
                            ? (v) => appState.setPdfSyncOptions(wifiOnly: v)
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (user == null)
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _handleSignIn(appState);
                  },
                  icon: const Icon(Icons.account_circle_outlined),
                  label: const Text('تسجيل الدخول عبر جوجل'),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          appState.syncNow();
                        },
                        icon: const Icon(Icons.sync_rounded),
                        label: const Text('مزامنة الآن'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await appState.signOut();
                      },
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('خروج'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionBody(AppSection section) {
    return switch (section) {
      AppSection.library => const LibraryScreen(
          key: ValueKey('section_library'),
          collection: BookCollection.library,
        ),
      AppSection.quran => const QuranTrackerScreen(
          key: ValueKey('section_quran'),
        ),
      AppSection.counter => const MatnCounterScreen(
          key: ValueKey('section_counter'),
        ),
      AppSection.tasks => const TasksScreen(
          key: ValueKey('section_tasks'),
        ),
      AppSection.heart => const HeartExercisesScreen(
          key: ValueKey('section_heart'),
        ),
      AppSection.notes => const NotesScreen(
          key: ValueKey('section_notes'),
        ),
      AppSection.calculator => const CalculatorScreen(
          key: ValueKey('section_calculator'),
        ),
      AppSection.myBooks => const LibraryScreen(
          key: ValueKey('section_my_books'),
          collection: BookCollection.myBooks,
        ),
      AppSection.writing => const WritingScreen(
          key: ValueKey('section_writing'),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final current = appState.currentSection;
    final bottomSections = AppSection.bottomNavSections;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_drawerController.value > 0.05) {
          _closeDrawer();
          return;
        }
        if (current != AppSection.library) {
          appState.setSection(AppSection.library);
          return;
        }
        // في واجهة المكتبة: الرجوع يخرج من التطبيق كالمعتاد
        SystemNavigator.pop();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Scaffold(
            backgroundColor: AppConstants.pureWhite,
            appBar: AppBar(
              backgroundColor: AppConstants.pureWhite,
              leading: IconButton(
                onPressed: _openDrawer,
                icon: const Icon(Icons.menu_rounded, size: 26),
                tooltip: 'القائمة الجانبية',
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    AppConstants.appName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.primaryDark,
                      height: 1.4,
                    ),
                  ),
                  Text(
                    current.drawerTitle,
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w500,
                      color: AppConstants.mutedInkColor,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            body: Column(
              children: [
                // شريط التاريخ العلوي: الهجري أولاً يليه الميلادي
                TopDateHeader(
                  syncStatus: appState.syncStatus,
                  onSyncTap: () => _showSyncStatusSheet(appState),
                ),
                // محتوى القسم الحالي
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _buildSectionBody(current),
                  ),
                ),
              ],
            ),
            bottomNavigationBar: Container(
              decoration: const BoxDecoration(
                color: AppConstants.pureWhite,
                border: Border(
                  top: BorderSide(color: AppConstants.borderColor, width: 0.9),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      for (final section in bottomSections)
                        Expanded(
                          child: _BottomNavItem(
                            section: section,
                            selected: current == section,
                            onTap: () => appState.setSection(section),
                          ),
                        ),
                      // في أقصى اليسار: بقية الأقسام
                      PopupMenuButton<AppSection>(
                        tooltip: 'بقية الأقسام',
                        icon: Icon(
                          Icons.more_horiz_rounded,
                          color: current.inBottomNav
                              ? AppConstants.mutedInkColor
                              : AppConstants.primaryColor,
                        ),
                        onSelected: appState.setSection,
                        itemBuilder: (_) => [
                          for (final s in const [
                            AppSection.heart,
                            AppSection.calculator,
                            AppSection.myBooks,
                            AppSection.writing,
                          ])
                            PopupMenuItem(
                              value: s,
                              child: Row(
                                children: [
                                  Icon(s.icon, size: 20),
                                  const SizedBox(width: 10),
                                  Text(s.drawerTitle),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // القائمة الجانبية (Drawer) مع تأثير التغبيش/الضبابية (Blurring) على الخلفية
          BlurredAppDrawer(
            animation: _drawerController,
            appState: appState,
            onClose: _closeDrawer,
            onSelectSection: (section) {
              appState.setSection(section);
              _closeDrawer();
            },
            onSignInTap: () {
              _closeDrawer();
              _handleSignIn(appState);
            },
            onSignOutTap: () async {
              _closeDrawer();
              await appState.signOut();
            },
            onSyncTap: () {
              _closeDrawer();
              appState.syncNow();
            },
          ),
        ],
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final AppSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppConstants.primaryColor : AppConstants.mutedInkColor;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              decoration: BoxDecoration(
                color: selected ? AppConstants.primaryLight : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                selected ? section.activeIcon : section.icon,
                size: 22,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              section.navTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 10.8,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
