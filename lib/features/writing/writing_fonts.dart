import '../../core/constants/app_constants.dart';

/// الخطوط العربية المضمّنة داخل التطبيق (تعمل دون إنترنت)
const Map<String, String> writingFonts = {
  AppConstants.fontFamily: 'النسخ',
  'Amiri': 'الأميري',
  'ScheherazadeNew': 'شهرزاد',
  'ArefRuqaa': 'الرقعة',
  'ReemKufi': 'الكوفي',
};

/// خطوط بديلة لما لا يحويه الخط المختار (ﷺ ﷻ ﴿ ﴾ ۝) فلا تظهر مربعات فارغة
const List<String> writingFontFallback = ['Amiri', AppConstants.fontFamily];

const List<String> writingPhrases = [
  'بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ',
  'ﷺ',
  'ﷻ',
  'رَحِمَهُ اللَّهُ',
  'رَضِيَ اللَّهُ عَنْهُ',
  'وَاللَّهُ أَعْلَمُ',
  '﴿﴾',
  '«»',
  '۝',
  '۞',
  '⁂',
];
