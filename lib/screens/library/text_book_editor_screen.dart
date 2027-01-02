import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';
import '../../widgets/book_details_dialog.dart';
import '../../widgets/tashkeel_text_field.dart';

/// محرر إضافة/تعديل كتاب نصي أو مصنف (يدعم العربية والتشكيل الكامل عند النسخ واللصق)
class TextBookEditorScreen extends StatefulWidget {
  const TextBookEditorScreen({
    super.key,
    required this.collection,
    this.existingBook,
  });

  final BookCollection collection;
  final BookModel? existingBook;

  @override
  State<TextBookEditorScreen> createState() => _TextBookEditorScreenState();
}

class _TextBookEditorScreenState extends State<TextBookEditorScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late String _art;
  String? _coverPath;
  final _wirdDaily = TextEditingController();
  final _wirdTotal = TextEditingController();
  final _wirdStartPage = TextEditingController();
  late final TextEditingController _contentController;
  late int _selectedColor;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final b = widget.existingBook;
    _titleController = TextEditingController(text: b?.title ?? '');
    _authorController = TextEditingController(
      text: b?.author ??
          (widget.collection == BookCollection.myBooks ? 'مؤلَّفي' : ''),
    );
    _art = b?.category ?? noArt;
    _coverPath = b?.coverPath;
    _contentController = TextEditingController(text: b?.textContent ?? '');
    _selectedColor = b?.coverColorValue ??
        AppConstants.bookCoverPalette.first.toARGB32();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _contentController.dispose();
    _wirdDaily.dispose();
    _wirdTotal.dispose();
    _wirdStartPage.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final content = _contentController.text;
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى كتابة عنوان الكتاب أولاً.')),
      );
      return;
    }
    if (content.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى لصق أو كتابة محتوى الكتاب النصي.')),
      );
      return;
    }

    setState(() => _saving = true);
    final appState = context.read<AppState>();
    if (widget.existingBook == null) {
      final book = await appState.addTextBook(
        title: title,
        author: _authorController.text,
        category: _art,
        content: content,
        collection: widget.collection,
        coverColorValue: _selectedColor,
      );
      if (_coverPath != null) {
        await appState.setBookCover(book.id, _coverPath!);
      }
      final daily = int.tryParse(_wirdDaily.text) ?? 0;
      if (daily > 0) {
        await startWird(
          appState,
          book.id,
          book.title,
          daily,
          int.tryParse(_wirdTotal.text),
          startPage: int.tryParse(_wirdStartPage.text),
        );
      }
    } else {
      await appState.updateTextBook(
        id: widget.existingBook!.id,
        title: title,
        author: _authorController.text,
        category: _art,
        content: content,
        coverColorValue: _selectedColor,
      );
      if (_coverPath != null && _coverPath != widget.existingBook!.coverPath) {
        await appState.setBookCover(widget.existingBook!.id, _coverPath!);
      }
    }

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingBook != null;
    final words = ArabicTextUtils.wordCount(_contentController.text);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing
              ? 'تعديل الكتاب النصي'
              : (widget.collection == BookCollection.myBooks
                  ? 'إضافة مصنَّف نصي'
                  : 'إضافة كتاب نصي'),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('حفظ'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
          children: [
            TashkeelTextField(
              controller: _titleController,
              labelText: 'عنوان الكتاب (يدعم التشكيل الكامل)',
              hintText: 'مثال: الأَرْبَعُونَ النَّوَوِيَّةُ',
              fontSize: 17,
              lineHeight: 1.7,
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            TashkeelTextField(
              controller: _authorController,
              labelText: 'المؤلف / الشارح',
              hintText: 'اختياري',
              fontSize: 15,
              lineHeight: 1.65,
            ),
            const SizedBox(height: 12),
            ArtPicker(value: _art, onChanged: (v) => setState(() => _art = v)),
            const SizedBox(height: 12),
            CoverPicker(
              path: _coverPath,
              onChanged: (v) => setState(() => _coverPath = v),
            ),
            if (widget.existingBook == null)
              WirdFields(
                daily: _wirdDaily,
                total: _wirdTotal,
                startPage: _wirdStartPage,
              ),
            const SizedBox(height: 14),
            const Text(
              'لون غلاف الكتاب على الرف',
              style: TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppConstants.mutedInkColor,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: AppConstants.bookCoverPalette.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, index) {
                  final color = AppConstants.bookCoverPalette[index];
                  final selected = _selectedColor == color.toARGB32();
                  return GestureDetector(
                    onTap: () =>
                        setState(() => _selectedColor = color.toARGB32()),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? AppConstants.inkColor
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: selected
                          ? const Icon(Icons.check_rounded,
                              color: Colors.white, size: 18)
                          : null,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'محتوى الكتاب النصي',
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '$words كلمة',
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 12,
                    color: AppConstants.mutedInkColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'الصق النص أو اكتبه مع التشكيل الكامل — يُحفظ دون كسر أو تداخل في الحركات.',
              style: TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 12,
                color: AppConstants.mutedInkColor,
              ),
            ),
            const SizedBox(height: 8),
            TashkeelTextField(
              controller: _contentController,
              hintText:
                  'اكتب أو الصق هنا محتوى الكتاب مع الحركات والتشكيل الكامل...',
              minLines: 14,
              maxLines: null,
              fontSize: 18,
              lineHeight: 2.05,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
    );
  }
}
