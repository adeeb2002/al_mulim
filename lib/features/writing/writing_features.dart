/// ميزات قسم «الكتابة». كل ميزة تُفعَّل أو تُلغى من إعدادات القسم،
/// وإضافة ميزة جديدة تكون بإضافة عنصر هنا ثم فحصه في موضع استعمالها.
enum WritingFeature {
  fontFamily('تغيير الخط'),
  fontSize('حجم الخط'),
  textStyles('غامق ومائل وتسطير وشطب'),
  colors('لون النص والتظليل'),
  formatPainter('ناسخ التنسيق'),
  clearFormat('مسح التنسيق'),
  headings('العناوين'),
  alignment('المحاذاة والضبط'),
  lists('القوائم والمسافة البادئة'),
  links('الروابط'),
  symbols('العبارات والرموز الجاهزة'),
  images('الصور'),
  dividers('الفواصل الزخرفية'),
  pageBreak('فاصل الصفحات'),
  tables('الجداول'),
  comments('التعليقات الجانبية'),
  bookmarks('الإشارات المرجعية'),
  findReplace('البحث والاستبدال'),
  zoom('التكبير والتصغير'),
  readMode('وضع القراءة'),
  preview('معاينة الصفحات'),
  pdfExport('تصدير PDF'),
  fileImportExport('استيراد وتصدير الملفات'),
  design('قسم التصميم'),
  templates('قوالب الصفحات'),
  snapGuides('خطوط المحاذاة الذكية'),
  brandKit('الهوية البصرية');

  const WritingFeature(this.label);
  final String label;
}
