import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_constants.dart';
import '../models/book_model.dart';
import '../state/app_state.dart';

String formatFileSize(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} ك.ب'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';

/// شارة حالة السحابة فوق غلاف الكتاب
class PdfCloudBadge extends StatelessWidget {
  const PdfCloudBadge({super.key, required this.book});

  final BookModel book;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    if (book.type != BookType.pdf) return const SizedBox.shrink();

    final state = appState.pdfState(book);
    final failed = appState.transferError(book.id) != null;
    final (IconData?, String) look = switch (state) {
      PdfFileState.synced => (Icons.cloud_done_rounded, 'محفوظ في السحابة'),
      PdfFileState.cloudOnly => (
          Icons.cloud_download_rounded,
          'في السحابة، اضغط للتنزيل'
        ),
      PdfFileState.notUploaded => failed
          ? (Icons.cloud_off_rounded, 'تعذّر الرفع')
          : (Icons.cloud_upload_outlined, 'لم يُرفع بعد'),
      PdfFileState.uploading => (null, 'جارٍ الرفع'),
      PdfFileState.downloading => (null, 'جارٍ التنزيل'),
      PdfFileState.missing => (Icons.error_outline_rounded, 'الملف غير متوفر'),
      PdfFileState.localOnly => (null, ''),
    };
    if (state == PdfFileState.localOnly) return const SizedBox.shrink();

    return Semantics(
      label: look.$2,
      child: Container(
        width: 24,
        height: 24,
        padding: const EdgeInsets.all(4),
        decoration: const BoxDecoration(
          color: AppConstants.pureWhite,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 3)],
        ),
        child: look.$1 == null
            ? CircularProgressIndicator(
                value: appState.transferProgress(book.id),
                strokeWidth: 2.5,
                color: AppConstants.primaryColor,
                backgroundColor: AppConstants.primaryLight,
              )
            : Icon(
                look.$1,
                size: 16,
                color: failed || state == PdfFileState.missing
                    ? AppConstants.goldAccent
                    : AppConstants.primaryColor,
              ),
      ),
    );
  }
}

/// شريط تقدم الرفع أو التنزيل أعلى المكتبة
class PdfTransferBanner extends StatelessWidget {
  const PdfTransferBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final active = context.watch<AppState>().activeTransfer;
    if (active == null) return const SizedBox.shrink();
    return Container(
      color: AppConstants.primaryLight,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${active.downloading ? 'جارٍ تنزيل' : 'جارٍ رفع'} «${active.book.title}»',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 12.5,
                    color: AppConstants.primaryDark,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(active.progress * 100).round()}%',
                style: const TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppConstants.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: active.progress,
              minHeight: 4,
              color: AppConstants.primaryColor,
              backgroundColor: AppConstants.pureWhite,
            ),
          ),
        ],
      ),
    );
  }
}

/// ما يظهر في القارئ عندما لا يكون الملف على الجهاز
class PdfDownloadView extends StatelessWidget {
  const PdfDownloadView({super.key, required this.book});

  final BookModel book;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final state = appState.pdfState(book);
    final progress = appState.transferProgress(book.id);
    final error = appState.transferError(book.id);
    final available = state == PdfFileState.cloudOnly ||
        state == PdfFileState.downloading;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppConstants.primaryLight,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                available
                    ? Icons.cloud_download_outlined
                    : Icons.error_outline_rounded,
                size: 44,
                color: AppConstants.primaryColor,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              book.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              available
                  ? 'الكتاب محفوظ في السحابة${book.fileSize == null ? '' : ' (${formatFileSize(book.fileSize!)})'}. نزّله مرة واحدة لتقرأه دون إنترنت.'
                  : 'ملف هذا الكتاب ليس على الجهاز ولا في السحابة. إن كان على جهاز آخر فافتح التطبيق عليه حتى يُرفع.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 14,
                color: AppConstants.mutedInkColor,
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 13.5,
                  color: AppConstants.dangerColor,
                ),
              ),
            ],
            const SizedBox(height: 22),
            if (progress != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: AppConstants.primaryColor,
                  backgroundColor: AppConstants.primaryLight,
                ),
              ),
              const SizedBox(height: 8),
              Text('${(progress * 100).round()}%'),
            ] else if (available)
              ElevatedButton.icon(
                onPressed: () => appState.downloadPdf(book.id),
                icon: const Icon(Icons.download_rounded),
                label: Text(error == null ? 'تنزيل وقراءة' : 'إعادة المحاولة'),
              ),
          ],
        ),
      ),
    );
  }
}
