import 'package:flutter/material.dart';

/// الثوابت الأساسية لتطبيق «المُلِمُّ لِطَالِبِ العِلْمِ»
abstract final class AppConstants {
  /// اسم التطبيق الرسمي مع الالتزام الكامل بالتشكيل
  static const String appName = 'المُلِمُّ لِطَالِبِ العِلْمِ';

  /// اسم عائلة خط النسخ العربي المدمج محلياً
  static const String fontFamily = 'NotoNaskhArabic';

  /// الألوان الأساسية للسمة البيضاء النقية
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF6F8F7);
  static const Color borderColor = Color(0xFFE5EAE7);
  static const Color primaryColor = Color(0xFF1B5E4A);
  static const Color primaryLight = Color(0xFFE8F3EF);
  static const Color primaryDark = Color(0xFF124234);
  static const Color inkColor = Color(0xFF1A2220);
  static const Color mutedInkColor = Color(0xFF5D6A65);
  static const Color goldAccent = Color(0xFFB58A3A);
  static const Color dangerColor = Color(0xFFB9382C);

  /// ألوان رفوف المكتبة المستوحاة من Moon+ Reader
  static const Color shelfTop = Color(0xFFC99B6B);
  static const Color shelfFront = Color(0xFF8D6038);
  static const Color shelfShadow = Color(0xFF4A2F18);
  static const Color shelfRecess = Color(0xFFF7F4EF);

  /// ألوان أغلفة الكتب الافتراضية على الرفوف
  static const List<Color> bookCoverPalette = [
    Color(0xFF1B5E4A),
    Color(0xFF23476B),
    Color(0xFF6B2D3E),
    Color(0xFF5C4327),
    Color(0xFF364958),
    Color(0xFF4A3B5C),
    Color(0xFF2D5A52),
    Color(0xFF7A442E),
  ];

  /// ألوان الملاحظات المستوحاة من Google Keep (مع الأبيض النقي كافتراضي)
  static const List<Color> noteColors = [
    Color(0xFFFFFFFF), // أبيض نقي
    Color(0xFFFFF8E1), // أصفر دافئ هادئ
    Color(0xFFE8F5E9), // أخضر فاتح
    Color(0xFFE3F2FD), // أزرق هادئ
    Color(0xFFFCE4EC), // وردي ناعم
    Color(0xFFF3E5F5), // بنفسجي خفيف
    Color(0xFFFFF3E0), // مشمشي فاتح
    Color(0xFFECEFF1), // رمادي مزرق هادئ
  ];
}

/// الأقسام السبعة في التطبيق (تظهر جميعها في القائمة الجانبية Drawer)
enum AppSection {
  library(
    drawerTitle: 'المكتبة',
    navTitle: 'المكتبة',
    icon: Icons.local_library_outlined,
    activeIcon: Icons.local_library_rounded,
    inBottomNav: true,
  ),
  quran(
    drawerTitle: 'متابعة القرآن الكريم',
    navTitle: 'متابعة القرآن',
    icon: Icons.menu_book_outlined,
    activeIcon: Icons.menu_book_rounded,
    inBottomNav: true,
  ),
  counter(
    drawerTitle: 'عداد تكرار المتون',
    navTitle: 'التكرار',
    icon: Icons.touch_app_outlined,
    activeIcon: Icons.touch_app_rounded,
    inBottomNav: true,
  ),
  tasks(
    drawerTitle: 'مهام طالب العلم',
    navTitle: 'المهام',
    icon: Icons.task_alt_outlined,
    activeIcon: Icons.task_alt_rounded,
    inBottomNav: true,
  ),
  heart(
    drawerTitle: 'الرياضات القلبية',
    navTitle: 'الرياضات',
    icon: Icons.favorite_border_rounded,
    activeIcon: Icons.favorite_rounded,
    inBottomNav: false,
  ),
  notes(
    drawerTitle: 'الملاحظات',
    navTitle: 'الملاحظات',
    icon: Icons.sticky_note_2_outlined,
    activeIcon: Icons.sticky_note_2_rounded,
    inBottomNav: true,
  ),
  calculator(
    drawerTitle: 'الآلة الحاسبة',
    navTitle: 'الحاسبة',
    icon: Icons.calculate_outlined,
    activeIcon: Icons.calculate_rounded,
    inBottomNav: false,
  ),
  myBooks(
    drawerTitle: 'مصنفاتي (كُتبي)',
    navTitle: 'مصنفاتي',
    icon: Icons.auto_stories_outlined,
    activeIcon: Icons.auto_stories_rounded,
    inBottomNav: false,
  ),
  writing(
    drawerTitle: 'الكتابة',
    navTitle: 'الكتابة',
    icon: Icons.edit_note_outlined,
    activeIcon: Icons.edit_note_rounded,
    inBottomNav: false,
  );

  const AppSection({
    required this.drawerTitle,
    required this.navTitle,
    required this.icon,
    required this.activeIcon,
    required this.inBottomNav,
  });

  final String drawerTitle;
  final String navTitle;
  final IconData icon;
  final IconData activeIcon;
  final bool inBottomNav;

  /// الأقسام الخمسة الأساسية في شريط التنقل السفلي
  static List<AppSection> get bottomNavSections =>
      AppSection.values.where((s) => s.inBottomNav).toList(growable: false);
}
