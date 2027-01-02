import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../core/utils/date_formatter.dart';
import '../../models/note_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/tashkeel_text_field.dart';

/// حذف الملاحظة بعد التأكيد، مع إتاحة التراجع. تُرجع true إن حُذفت.
Future<bool> _deleteWithUndo(
  BuildContext context,
  AppState appState,
  NoteModel note,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await confirmAction(
    context,
    title: 'حذف الملاحظة',
    message: 'هل تريد حذف هذه الملاحظة؟',
  );
  if (!ok) return false;
  appState.deleteNote(note.id);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: const Text('حُذفت الملاحظة.'),
        duration: const Duration(seconds: 5),
        persist: false,
        action: SnackBarAction(
          label: 'تراجع',
          textColor: Colors.white,
          onPressed: () => appState.restoreNote(note),
        ),
      ),
    );
  return true;
}

/// قسم الملاحظات بأسلوب Google Keep: تدوين سريع، تنظيم، تثبيت، ألوان هادئة، تعديل وبحث
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _gridView = true;

  /// الوسم (الكتاب أو المتن) المعروض؛ null = الكل
  String? _label;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openNoteEditor({NoteModel? existing}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _NoteEditorScreen(existing: existing),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final labels = {
      for (final n in appState.notes)
        if (n.label.isNotEmpty) n.label,
    }.toList()
      ..sort();
    // يعود إلى «الكل» إن حُذفت آخر ملاحظة في التبويب
    final label = labels.contains(_label) ? _label : null;
    final allNotes = appState.notes.where((n) {
      if (label != null && n.label != label) return false;
      if (_searchQuery.trim().isEmpty) return true;
      return ArabicTextUtils.matchesSearch(n.title, _searchQuery) ||
          ArabicTextUtils.matchesSearch(n.content, _searchQuery) ||
          ArabicTextUtils.matchesSearch(n.label, _searchQuery);
    }).toList();

    final pinned = allNotes.where((n) => n.isPinned).toList();
    final others = allNotes.where((n) => !n.isPinned).toList();

    return Scaffold(
      body: Column(
        children: [
          // شريط البحث الشبيه بـ Google Keep مع زر التبديل بين الشبكة والقائمة
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppConstants.surfaceSubtle,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: AppConstants.borderColor),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search_rounded,
                    color: AppConstants.mutedInkColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: const InputDecoration(
                        hintText: 'ابحث في ملاحظاتك...',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 19),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
                  IconButton(
                    icon: Icon(
                      _gridView
                          ? Icons.view_agenda_outlined
                          : Icons.grid_view_rounded,
                    ),
                    tooltip: _gridView ? 'عرض قائمة' : 'عرض شبكة',
                    onPressed: () => setState(() => _gridView = !_gridView),
                  ),
                ],
              ),
            ),
          ),

          if (labels.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                children: [
                  for (final l in <String?>[null, ...labels]) ...[
                    ChoiceChip(
                      label: Text(l ?? 'الكل'),
                      selected: label == l,
                      onSelected: (_) => setState(() => _label = l),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),

          Expanded(
            child: allNotes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: AppConstants.primaryLight,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Icon(
                              Icons.sticky_note_2_outlined,
                              size: 34,
                              color: AppConstants.primaryColor,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'دوّن فوائدك العلمية بسرعة',
                            style: TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'ملاحظات بسيطة ومنظمة بأسلوب Google Keep مع تثبيت وبحث فوري ودعم التشكيل الكامل.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 13.5,
                              color: AppConstants.mutedInkColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 92),
                    children: [
                      if (pinned.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(4, 6, 4, 8),
                          child: Text(
                            'مثبّتة',
                            style: TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.mutedInkColor,
                            ),
                          ),
                        ),
                        _buildNotesCollection(pinned, appState),
                        const SizedBox(height: 14),
                      ],
                      if (others.isNotEmpty) ...[
                        if (pinned.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
                            child: Text(
                              'أخرى',
                              style: TextStyle(
                                fontFamily: AppConstants.fontFamily,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppConstants.mutedInkColor,
                              ),
                            ),
                          ),
                        _buildNotesCollection(others, appState),
                      ],
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openNoteEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('ملاحظة جديدة'),
      ),
    );
  }

  Widget _buildNotesCollection(List<NoteModel> items, AppState appState) {
    if (!_gridView) {
      return Column(
        children: [
          for (final note in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _NoteCard(
                note: note,
                onTap: () => _openNoteEditor(existing: note),
                onTogglePin: () => appState.togglePinNote(note.id),
                onDelete: () => _deleteWithUndo(context, appState, note),
              ),
            ),
        ],
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.96,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final note = items[index];
        return _NoteCard(
          note: note,
          onTap: () => _openNoteEditor(existing: note),
          onTogglePin: () => appState.togglePinNote(note.id),
          onDelete: () => _deleteWithUndo(context, appState, note),
        );
      },
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.note,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
  });

  final NoteModel note;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: note.color,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: note.colorValue == 0xFFFFFFFF
                  ? AppConstants.borderColor
                  : Colors.black.withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      note.title.isEmpty ? 'بدون عنوان' : note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onTogglePin,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        note.isPinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        size: 17,
                        color: note.isPinned
                            ? AppConstants.primaryColor
                            : AppConstants.mutedInkColor,
                      ),
                    ),
                  ),
                ],
              ),
              if (note.content.isNotEmpty) ...[
                const SizedBox(height: 6),
                Flexible(
                  child: Text(
                    note.content,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 13.5,
                      color: AppConstants.inkColor,
                      height: 1.7,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  if (note.label.isNotEmpty)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          note.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppConstants.fontFamily,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  const Spacer(),
                  InkWell(
                    onTap: onDelete,
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: AppConstants.mutedInkColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteEditorScreen extends StatefulWidget {
  const _NoteEditorScreen({this.existing});

  final NoteModel? existing;

  @override
  State<_NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<_NoteEditorScreen> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _contentCtrl;
  late final TextEditingController _labelCtrl;
  late int _colorValue;
  late bool _isPinned;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    final n = widget.existing;
    _titleCtrl = TextEditingController(text: n?.title ?? '');
    _contentCtrl = TextEditingController(text: n?.content ?? '');
    _labelCtrl = TextEditingController(text: n?.label ?? '');
    _colorValue = n?.colorValue ?? AppConstants.pureWhite.toARGB32();
    _isPinned = n?.isPinned ?? false;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndClose() async {
    if (_deleted) {
      if (mounted) Navigator.pop(context);
      return;
    }
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text;
    final appState = context.read<AppState>();

    if (title.isEmpty && content.trim().isEmpty) {
      if (mounted) Navigator.pop(context);
      return;
    }

    if (widget.existing == null) {
      await appState.addNote(
        title: title,
        content: content,
        colorValue: _colorValue,
        isPinned: _isPinned,
        label: _labelCtrl.text,
      );
    } else {
      await appState.updateNote(
        widget.existing!.copyWith(
          title: title,
          content: content,
          colorValue: _colorValue,
          isPinned: _isPinned,
          label: _labelCtrl.text.trim(),
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  /// أسماء الكتب والمتون المستعملة، لاختيارها بلمسة
  Widget _labelSuggestions(AppState appState) {
    final names = {
      for (final n in appState.notes) n.label,
      for (final m in appState.itemsOf('matn')) '${m['title']}',
      for (final w in appState.itemsOf('wird')) '${w['title']}',
    }..remove('');
    if (names.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final name in names)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6, top: 4),
              child: ActionChip(
                label: Text(name),
                onPressed: () => _labelCtrl.text = name,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _saveAndClose();
      },
      child: Scaffold(
        backgroundColor: Color(_colorValue),
        appBar: AppBar(
          backgroundColor: Color(_colorValue),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _saveAndClose,
          ),
          actions: [
            IconButton(
              onPressed: () => setState(() => _isPinned = !_isPinned),
              icon: Icon(
                _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                color: _isPinned ? AppConstants.primaryColor : null,
              ),
              tooltip: _isPinned ? 'إلغاء التثبيت' : 'تثبيت الملاحظة',
            ),
            if (widget.existing != null)
              IconButton(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final deleted = await _deleteWithUndo(
                    context,
                    context.read<AppState>(),
                    widget.existing!,
                  );
                  if (!deleted) return;
                  _deleted = true;
                  navigator.pop();
                },
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppConstants.dangerColor,
                ),
                tooltip: 'حذف الملاحظة',
              ),
            TextButton.icon(
              onPressed: _saveAndClose,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('حفظ'),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                  children: [
                    TashkeelTextField(
                      controller: _titleCtrl,
                      hintText: 'عنوان الملاحظة',
                      borderless: true,
                      fontSize: 20,
                      lineHeight: 1.6,
                      maxLines: 2,
                    ),
                    const SizedBox(height: 8),
                    TashkeelTextField(
                      controller: _contentCtrl,
                      hintText: 'دوّن ملاحظتك أو فائدتك هنا (يدعم التشكيل الكامل)...',
                      borderless: true,
                      minLines: 12,
                      maxLines: null,
                      fontSize: 16.5,
                      lineHeight: 1.95,
                      autofocus: widget.existing == null,
                    ),
                    if (widget.existing != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        'آخر تعديل: ${DateFormatter.formatDateTimeShort(widget.existing!.updatedAt)}',
                        style: const TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 11.5,
                          color: AppConstants.mutedInkColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                decoration: BoxDecoration(
                  color: Color(_colorValue),
                  border: Border(
                    top: BorderSide(
                      color: Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TashkeelTextField(
                      controller: _labelCtrl,
                      hintText: 'اسم الكتاب أو المتن (اختياري)',
                      fontSize: 13.5,
                      lineHeight: 1.5,
                      fillColor: Colors.black.withValues(alpha: 0.04),
                    ),
                    _labelSuggestions(context.read<AppState>()),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: AppConstants.noteColors.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, index) {
                          final color = AppConstants.noteColors[index];
                          final selected = _colorValue == color.toARGB32();
                          return GestureDetector(
                            onTap: () => setState(
                              () => _colorValue = color.toARGB32(),
                            ),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selected
                                      ? AppConstants.primaryColor
                                      : AppConstants.borderColor,
                                  width: selected ? 2.4 : 1.1,
                                ),
                              ),
                              child: selected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: AppConstants.primaryColor,
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
