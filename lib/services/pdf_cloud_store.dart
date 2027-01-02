import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

typedef ProgressCallback = void Function(double progress);

/// خطأ نقل ملف برسالة عربية جاهزة للعرض
class PdfTransferException implements Exception {
  const PdfTransferException(this.message, {this.notFound = false});

  final String message;
  final bool notFound;

  @override
  String toString() => message;
}

/// تخزين ملفات PDF في السحابة (يُستبدل ببديل وهمي في الاختبارات)
class PdfCloudStore {
  /// الحد المطابق لقواعد storage.rules
  static const int maxBytes = 200 * 1024 * 1024;

  static String pathFor(String uid, String bookId) =>
      'users/$uid/pdfs/$bookId.pdf';

  Reference _ref(String path) {
    final storage = FirebaseStorage.instance
      ..setMaxUploadRetryTime(const Duration(seconds: 60))
      ..setMaxDownloadRetryTime(const Duration(seconds: 60))
      ..setMaxOperationRetryTime(const Duration(seconds: 30));
    return storage.ref(path);
  }

  Future<void> upload(String path, File file, ProgressCallback onProgress) =>
      _guard(() async {
        final task = _ref(path).putFile(
          file,
          SettableMetadata(contentType: 'application/pdf'),
        );
        await _follow(task, onProgress);
        // لا يُربط السجل بالملف إلا بعد التأكد من وصوله كاملاً
        final stored = await _ref(path).getMetadata();
        if (stored.size != await file.length()) {
          throw const PdfTransferException('لم يكتمل رفع الملف. أعد المحاولة.');
        }
      }, uploading: true);

  /// ينزّل إلى ملف مؤقت ثم يعيد تسميته، فلا يبقى ملف ناقص
  Future<void> download(
    String path,
    File destination,
    ProgressCallback onProgress,
  ) =>
      _guard(() async {
        final partial = File('${destination.path}.part');
        try {
          await _follow(_ref(path).writeToFile(partial), onProgress);
          await partial.rename(destination.path);
        } finally {
          if (await partial.exists()) await partial.delete();
        }
      });

  /// حذف ملف غير موجود يُعد نجاحاً
  Future<void> delete(String path) async {
    try {
      await _guard(() => _ref(path).delete());
    } on PdfTransferException catch (e) {
      if (!e.notFound) rethrow;
    }
  }

  Future<void> _follow(Task task, ProgressCallback onProgress) async {
    final events = task.snapshotEvents.listen(
      (s) {
        if (s.totalBytes > 0) onProgress(s.bytesTransferred / s.totalBytes);
      },
      onError: (Object _) {}, // الخطأ يصل عبر await أدناه
    );
    try {
      await task;
    } finally {
      await events.cancel();
    }
  }

  Future<void> _guard(
    Future<void> Function() action, {
    bool uploading = false,
  }) async {
    try {
      await action();
    } on FirebaseException catch (e) {
      throw PdfTransferException(
        switch (e.code) {
          'unauthorized' || 'unauthenticated' =>
            'رفضت السحابة الطلب. تحقق من قواعد التخزين وتسجيل الدخول.',
          'quota-exceeded' => 'امتلأت حصة التخزين السحابي.',
          // أثناء الرفع لا يوجد ملف «مفقود»: معناه أن مستودع التخزين نفسه غير منشأ
          'object-not-found' when uploading =>
            'التخزين السحابي غير مفعّل بعد في مشروع Firebase. يرجى تفعيل خدمة التخزين (Storage) من لوحة التحكم، ويمكنك المتابعة بحفظ ملفاتك محلياً على جهازك.',
          'object-not-found' =>
            'الملف غير موجود في السحابة. أعد رفعه من الجهاز الذي هو عليه.',
          'bucket-not-found' || 'project-not-found' =>
            'التخزين السحابي غير مفعّل بعد في مشروع Firebase. يمكنك المتابعة بحفظ ملفاتك محلياً على جهازك.',
          'retry-limit-exceeded' => 'انقطع الاتصال أثناء النقل. سيعاد الرفع تلقائياً عند توفر الشبكة.',
          _ => 'تعذّر إتمام المزامنة السحابية حالياً. بياناتك محفوظة بأمان على جهازك.',
        },
        notFound: e.code == 'object-not-found',
      );
    }
  }
}
