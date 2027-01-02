import 'quran_page_data.dart';

/// بيانات سور القرآن الكريم الـ 114 (المصحف المدني - 604 صفحة، 6236 آية)
class SurahInfo {
  const SurahInfo({
    required this.number,
    required this.name,
    required this.ayahCount,
    required this.startPage,
    required this.juz,
  });

  final int number;
  final String name;
  final int ayahCount;
  final int startPage;
  final int juz;
}

abstract final class QuranData {
  static const int totalPages = 604;
  static const int totalAyahs = 6236;
  static const int totalSurahs = 114;
  static const int totalJuz = 30;

  static const List<SurahInfo> surahs = [
    SurahInfo(number: 1, name: 'الفَاتِحَة', ayahCount: 7, startPage: 1, juz: 1),
    SurahInfo(number: 2, name: 'البَقَرَة', ayahCount: 286, startPage: 2, juz: 1),
    SurahInfo(number: 3, name: 'آل عِمْرَان', ayahCount: 200, startPage: 50, juz: 3),
    SurahInfo(number: 4, name: 'النِّسَاء', ayahCount: 176, startPage: 77, juz: 4),
    SurahInfo(number: 5, name: 'المَائِدَة', ayahCount: 120, startPage: 106, juz: 6),
    SurahInfo(number: 6, name: 'الأَنْعَام', ayahCount: 165, startPage: 128, juz: 7),
    SurahInfo(number: 7, name: 'الأَعْرَاف', ayahCount: 206, startPage: 151, juz: 8),
    SurahInfo(number: 8, name: 'الأَنْفَال', ayahCount: 75, startPage: 177, juz: 9),
    SurahInfo(number: 9, name: 'التَّوْبَة', ayahCount: 129, startPage: 187, juz: 10),
    SurahInfo(number: 10, name: 'يُونُس', ayahCount: 109, startPage: 208, juz: 11),
    SurahInfo(number: 11, name: 'هُود', ayahCount: 123, startPage: 221, juz: 11),
    SurahInfo(number: 12, name: 'يُوسُف', ayahCount: 111, startPage: 235, juz: 12),
    SurahInfo(number: 13, name: 'الرَّعْد', ayahCount: 43, startPage: 249, juz: 13),
    SurahInfo(number: 14, name: 'إِبْرَاهِيم', ayahCount: 52, startPage: 255, juz: 13),
    SurahInfo(number: 15, name: 'الحِجْر', ayahCount: 99, startPage: 262, juz: 14),
    SurahInfo(number: 16, name: 'النَّحْل', ayahCount: 128, startPage: 267, juz: 14),
    SurahInfo(number: 17, name: 'الإِسْرَاء', ayahCount: 111, startPage: 282, juz: 15),
    SurahInfo(number: 18, name: 'الكَهْف', ayahCount: 110, startPage: 293, juz: 15),
    SurahInfo(number: 19, name: 'مَرْيَم', ayahCount: 98, startPage: 305, juz: 16),
    SurahInfo(number: 20, name: 'طٰهٰ', ayahCount: 135, startPage: 312, juz: 16),
    SurahInfo(number: 21, name: 'الأَنْبِيَاء', ayahCount: 112, startPage: 322, juz: 17),
    SurahInfo(number: 22, name: 'الحَجّ', ayahCount: 78, startPage: 332, juz: 17),
    SurahInfo(number: 23, name: 'المُؤْمِنُون', ayahCount: 118, startPage: 342, juz: 18),
    SurahInfo(number: 24, name: 'النُّور', ayahCount: 64, startPage: 350, juz: 18),
    SurahInfo(number: 25, name: 'الفُرْقَان', ayahCount: 77, startPage: 359, juz: 18),
    SurahInfo(number: 26, name: 'الشُّعَرَاء', ayahCount: 227, startPage: 367, juz: 19),
    SurahInfo(number: 27, name: 'النَّمْل', ayahCount: 93, startPage: 377, juz: 19),
    SurahInfo(number: 28, name: 'القَصَص', ayahCount: 88, startPage: 385, juz: 20),
    SurahInfo(number: 29, name: 'العَنْكَبُوت', ayahCount: 69, startPage: 396, juz: 20),
    SurahInfo(number: 30, name: 'الرُّوم', ayahCount: 60, startPage: 404, juz: 21),
    SurahInfo(number: 31, name: 'لُقْمَان', ayahCount: 34, startPage: 411, juz: 21),
    SurahInfo(number: 32, name: 'السَّجْدَة', ayahCount: 30, startPage: 415, juz: 21),
    SurahInfo(number: 33, name: 'الأَحْزَاب', ayahCount: 73, startPage: 418, juz: 21),
    SurahInfo(number: 34, name: 'سَبَأ', ayahCount: 54, startPage: 428, juz: 22),
    SurahInfo(number: 35, name: 'فَاطِر', ayahCount: 45, startPage: 434, juz: 22),
    SurahInfo(number: 36, name: 'يس', ayahCount: 83, startPage: 440, juz: 22),
    SurahInfo(number: 37, name: 'الصَّافَّات', ayahCount: 182, startPage: 446, juz: 23),
    SurahInfo(number: 38, name: 'ص', ayahCount: 88, startPage: 453, juz: 23),
    SurahInfo(number: 39, name: 'الزُّمَر', ayahCount: 75, startPage: 458, juz: 23),
    SurahInfo(number: 40, name: 'غَافِر', ayahCount: 85, startPage: 467, juz: 24),
    SurahInfo(number: 41, name: 'فُصِّلَت', ayahCount: 54, startPage: 477, juz: 24),
    SurahInfo(number: 42, name: 'الشُّورَى', ayahCount: 53, startPage: 483, juz: 25),
    SurahInfo(number: 43, name: 'الزُّخْرُف', ayahCount: 89, startPage: 489, juz: 25),
    SurahInfo(number: 44, name: 'الدُّخَان', ayahCount: 59, startPage: 496, juz: 25),
    SurahInfo(number: 45, name: 'الجَاثِيَة', ayahCount: 37, startPage: 499, juz: 25),
    SurahInfo(number: 46, name: 'الأَحْقَاف', ayahCount: 35, startPage: 502, juz: 26),
    SurahInfo(number: 47, name: 'مُحَمَّد', ayahCount: 38, startPage: 507, juz: 26),
    SurahInfo(number: 48, name: 'الفَتْح', ayahCount: 29, startPage: 511, juz: 26),
    SurahInfo(number: 49, name: 'الحُجُرَات', ayahCount: 18, startPage: 515, juz: 26),
    SurahInfo(number: 50, name: 'ق', ayahCount: 45, startPage: 518, juz: 26),
    SurahInfo(number: 51, name: 'الذَّارِيَات', ayahCount: 60, startPage: 520, juz: 26),
    SurahInfo(number: 52, name: 'الطُّور', ayahCount: 49, startPage: 523, juz: 27),
    SurahInfo(number: 53, name: 'النَّجْم', ayahCount: 62, startPage: 526, juz: 27),
    SurahInfo(number: 54, name: 'القَمَر', ayahCount: 55, startPage: 528, juz: 27),
    SurahInfo(number: 55, name: 'الرَّحْمٰن', ayahCount: 78, startPage: 531, juz: 27),
    SurahInfo(number: 56, name: 'الوَاقِعَة', ayahCount: 96, startPage: 534, juz: 27),
    SurahInfo(number: 57, name: 'الحَدِيد', ayahCount: 29, startPage: 537, juz: 27),
    SurahInfo(number: 58, name: 'المُجَادِلَة', ayahCount: 22, startPage: 542, juz: 28),
    SurahInfo(number: 59, name: 'الحَشْر', ayahCount: 24, startPage: 545, juz: 28),
    SurahInfo(number: 60, name: 'المُمْتَحَنَة', ayahCount: 13, startPage: 549, juz: 28),
    SurahInfo(number: 61, name: 'الصَّفّ', ayahCount: 14, startPage: 551, juz: 28),
    SurahInfo(number: 62, name: 'الجُمُعَة', ayahCount: 11, startPage: 553, juz: 28),
    SurahInfo(number: 63, name: 'المُنَافِقُون', ayahCount: 11, startPage: 554, juz: 28),
    SurahInfo(number: 64, name: 'التَّغَابُن', ayahCount: 18, startPage: 556, juz: 28),
    SurahInfo(number: 65, name: 'الطَّلَاق', ayahCount: 12, startPage: 558, juz: 28),
    SurahInfo(number: 66, name: 'التَّحْرِيم', ayahCount: 12, startPage: 560, juz: 28),
    SurahInfo(number: 67, name: 'المُلْك', ayahCount: 30, startPage: 562, juz: 29),
    SurahInfo(number: 68, name: 'القَلَم', ayahCount: 52, startPage: 564, juz: 29),
    SurahInfo(number: 69, name: 'الحَاقَّة', ayahCount: 52, startPage: 566, juz: 29),
    SurahInfo(number: 70, name: 'المَعَارِج', ayahCount: 44, startPage: 568, juz: 29),
    SurahInfo(number: 71, name: 'نُوح', ayahCount: 28, startPage: 570, juz: 29),
    SurahInfo(number: 72, name: 'الجِنّ', ayahCount: 28, startPage: 572, juz: 29),
    SurahInfo(number: 73, name: 'المُزَّمِّل', ayahCount: 20, startPage: 574, juz: 29),
    SurahInfo(number: 74, name: 'المُدَّثِّر', ayahCount: 56, startPage: 575, juz: 29),
    SurahInfo(number: 75, name: 'القِيَامَة', ayahCount: 40, startPage: 577, juz: 29),
    SurahInfo(number: 76, name: 'الإِنْسَان', ayahCount: 31, startPage: 578, juz: 29),
    SurahInfo(number: 77, name: 'المُرْسَلَات', ayahCount: 50, startPage: 580, juz: 29),
    SurahInfo(number: 78, name: 'النَّبَأ', ayahCount: 40, startPage: 582, juz: 30),
    SurahInfo(number: 79, name: 'النَّازِعَات', ayahCount: 46, startPage: 583, juz: 30),
    SurahInfo(number: 80, name: 'عَبَسَ', ayahCount: 42, startPage: 585, juz: 30),
    SurahInfo(number: 81, name: 'التَّكْوِير', ayahCount: 29, startPage: 586, juz: 30),
    SurahInfo(number: 82, name: 'الانْفِطَار', ayahCount: 19, startPage: 587, juz: 30),
    SurahInfo(number: 83, name: 'المُطَفِّفِين', ayahCount: 36, startPage: 587, juz: 30),
    SurahInfo(number: 84, name: 'الانْشِقَاق', ayahCount: 25, startPage: 589, juz: 30),
    SurahInfo(number: 85, name: 'البُرُوج', ayahCount: 22, startPage: 590, juz: 30),
    SurahInfo(number: 86, name: 'الطَّارِق', ayahCount: 17, startPage: 591, juz: 30),
    SurahInfo(number: 87, name: 'الأَعْلَى', ayahCount: 19, startPage: 591, juz: 30),
    SurahInfo(number: 88, name: 'الغَاشِيَة', ayahCount: 26, startPage: 592, juz: 30),
    SurahInfo(number: 89, name: 'الفَجْر', ayahCount: 30, startPage: 593, juz: 30),
    SurahInfo(number: 90, name: 'البَلَد', ayahCount: 20, startPage: 594, juz: 30),
    SurahInfo(number: 91, name: 'الشَّمْس', ayahCount: 15, startPage: 595, juz: 30),
    SurahInfo(number: 92, name: 'اللَّيْل', ayahCount: 21, startPage: 595, juz: 30),
    SurahInfo(number: 93, name: 'الضُّحَى', ayahCount: 11, startPage: 596, juz: 30),
    SurahInfo(number: 94, name: 'الشَّرْح', ayahCount: 8, startPage: 596, juz: 30),
    SurahInfo(number: 95, name: 'التِّين', ayahCount: 8, startPage: 597, juz: 30),
    SurahInfo(number: 96, name: 'العَلَق', ayahCount: 19, startPage: 597, juz: 30),
    SurahInfo(number: 97, name: 'القَدْر', ayahCount: 5, startPage: 598, juz: 30),
    SurahInfo(number: 98, name: 'البَيِّنَة', ayahCount: 8, startPage: 598, juz: 30),
    SurahInfo(number: 99, name: 'الزَّلْزَلَة', ayahCount: 8, startPage: 599, juz: 30),
    SurahInfo(number: 100, name: 'العَادِيَات', ayahCount: 11, startPage: 599, juz: 30),
    SurahInfo(number: 101, name: 'القَارِعَة', ayahCount: 11, startPage: 600, juz: 30),
    SurahInfo(number: 102, name: 'التَّكَاثُر', ayahCount: 8, startPage: 600, juz: 30),
    SurahInfo(number: 103, name: 'العَصْر', ayahCount: 3, startPage: 601, juz: 30),
    SurahInfo(number: 104, name: 'الهُمَزَة', ayahCount: 9, startPage: 601, juz: 30),
    SurahInfo(number: 105, name: 'الفِيل', ayahCount: 5, startPage: 601, juz: 30),
    SurahInfo(number: 106, name: 'قُرَيْش', ayahCount: 4, startPage: 602, juz: 30),
    SurahInfo(number: 107, name: 'المَاعُون', ayahCount: 7, startPage: 602, juz: 30),
    SurahInfo(number: 108, name: 'الكَوْثَر', ayahCount: 3, startPage: 602, juz: 30),
    SurahInfo(number: 109, name: 'الكَافِرُون', ayahCount: 6, startPage: 603, juz: 30),
    SurahInfo(number: 110, name: 'النَّصْر', ayahCount: 3, startPage: 603, juz: 30),
    SurahInfo(number: 111, name: 'المَسَد', ayahCount: 5, startPage: 603, juz: 30),
    SurahInfo(number: 112, name: 'الإِخْلَاص', ayahCount: 4, startPage: 604, juz: 30),
    SurahInfo(number: 113, name: 'الفَلَق', ayahCount: 5, startPage: 604, juz: 30),
    SurahInfo(number: 114, name: 'النَّاس', ayahCount: 6, startPage: 604, juz: 30),
  ];

  static SurahInfo byNumber(int number) {
    final safe = number.clamp(1, 114);
    return surahs[safe - 1];
  }

  static SurahInfo surahAtPage(int page) {
    final safePage = page.clamp(1, totalPages);
    SurahInfo match = surahs.first;
    for (final s in surahs) {
      if (s.startPage <= safePage) {
        match = s;
      } else {
        break;
      }
    }
    return match;
  }

  /// تحويل رقم (سورة، آية) إلى رقم آية تراكمي (1..6236)
  static int toGlobalAyah(int surahNumber, int ayahNumber) {
    final s = surahNumber.clamp(1, 114);
    int sum = 0;
    for (int i = 0; i < s - 1; i++) {
      sum += surahs[i].ayahCount;
    }
    final maxAyah = surahs[s - 1].ayahCount;
    return sum + ayahNumber.clamp(1, maxAyah);
  }

  /// تحويل رقم الآية التراكمي إلى (سورة، آية)
  static ({SurahInfo surah, int ayah}) fromGlobalAyah(int globalAyah) {
    int remaining = globalAyah.clamp(1, totalAyahs);
    for (final s in surahs) {
      if (remaining <= s.ayahCount) {
        return (surah: s, ayah: remaining);
      }
      remaining -= s.ayahCount;
    }
    return (surah: surahs.last, ayah: surahs.last.ayahCount);
  }

  /// رقم الصفحة التي تقع فيها الآية
  static int pageOfAyah(int surahNumber, int ayahNumber) =>
      _lastStartNotAfter(quranPageStartAyahs, toGlobalAyah(surahNumber, ayahNumber));

  static int juzOfAyah(int surahNumber, int ayahNumber) =>
      _lastStartNotAfter(quranJuzStartAyahs, toGlobalAyah(surahNumber, ayahNumber));

  static ({SurahInfo surah, int ayah}) firstAyahOfPage(int page) =>
      fromGlobalAyah(quranPageStartAyahs[page.clamp(1, totalPages) - 1]);

  static ({SurahInfo surah, int ayah}) firstAyahOfJuz(int juz) =>
      fromGlobalAyah(quranJuzStartAyahs[juz.clamp(1, totalJuz) - 1]);

  static int pageForJuz(int juz) {
    final start = firstAyahOfJuz(juz);
    return pageOfAyah(start.surah.number, start.ayah);
  }

  static int juzForPage(int page) {
    final first = firstAyahOfPage(page);
    return juzOfAyah(first.surah.number, first.ayah);
  }

  /// ترتيب الآية في مسار القراءة (1..6236). في اتجاه «من الناس إلى الفاتحة»
  /// تُعكس السور، أما الآيات داخل السورة فتُقرأ بترتيبها المعتاد.
  static int readingIndex(int surahNumber, int ayahNumber, {required bool reverse}) {
    final global = toGlobalAyah(surahNumber, ayahNumber);
    if (!reverse) return global;
    final s = byNumber(surahNumber);
    final endOfSurah = toGlobalAyah(s.number, s.ayahCount);
    return totalAyahs - endOfSurah + (global - toGlobalAyah(s.number, 1) + 1);
  }

  static ({SurahInfo surah, int ayah}) fromReadingIndex(int index, {required bool reverse}) {
    var remaining = index.clamp(1, totalAyahs);
    if (!reverse) return fromGlobalAyah(remaining);
    for (final s in surahs.reversed) {
      if (remaining <= s.ayahCount) return (surah: s, ayah: remaining);
      remaining -= s.ayahCount;
    }
    return (surah: surahs.first, ayah: surahs.first.ayahCount);
  }

  static int _lastStartNotAfter(List<int> starts, int value) {
    var low = 0;
    var high = starts.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (starts[mid] <= value) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low + 1;
  }
}
