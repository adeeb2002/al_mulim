import 'dart:convert';
import 'dart:io';

import 'package:al_mulim/app.dart';
import 'package:al_mulim/core/constants/app_constants.dart';
import 'package:al_mulim/features/design/design_export.dart';
import 'package:al_mulim/features/design/design_project.dart';
import 'package:al_mulim/features/design/design_renderer.dart';
import 'package:al_mulim/features/design/design_templates.dart';
import 'package:al_mulim/features/design/snapping.dart';
import 'package:al_mulim/features/writing/embeds.dart';
import 'package:al_mulim/features/writing/writing_document.dart';
import 'package:al_mulim/screens/design/design_canvas.dart';
import 'package:al_mulim/screens/design/design_editor_screen.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/services/local_storage_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Offline extends CloudSyncService {
  @override
  Future<bool> initialize() async => false;
}

Future<void> _loadFonts() async {
  String? family;
  final loaders = <String, FontLoader>{};
  for (final line
      in File('pubspec.yaml').readAsLinesSync().map((l) => l.trim())) {
    if (line.startsWith('- family:')) family = line.split(':')[1].trim();
    if (line.startsWith('- asset:') && line.endsWith('.ttf')) {
      final bytes = File(line.split(':')[1].trim()).readAsBytesSync();
      (loaders[family!] ??= FontLoader(family))
          .addFont(Future.value(ByteData.sublistView(bytes)));
    }
  }
  for (final loader in loaders.values) {
    await loader.load();
  }
}

DesignProject _project() {
  final now = DateTime(2026);
  const brand = BrandKit();
  final project = DesignProject(
    id: 'p',
    title: 'كتابي',
    pageNumbers: true,
    createdAt: now,
    updatedAt: now,
  );
  project.pages
    ..clear()
    ..addAll([
      for (final kind in ['cover', 'toc', 'chapter', 'quote'])
        buildTemplate(kind, project, brand),
    ]);
  project.pages[1].elements.last.link = 'page:${project.pages[2].id}';
  project.pages[3].background = {
    'color': '#F6F4EC',
    'color2': '#E5EAE7',
    'pattern': 'stars',
  };
  project.pages[2].elements.add(
    DesignElement(
      type: ElementType.table,
      x: 36,
      y: 480,
      w: 348,
      h: 60,
      comment: 'راجع',
      props: {
        'data': const TableData([
          [(text: 'المتن', color: '#C8E6C9'), (text: 'الفن', color: null)],
          [(text: 'الآجرومية', color: null), (text: 'النحو', color: null)],
        ]).data,
      },
    ),
  );
  return project;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('الالتصاق بخطوط المحاذاة', () {
    final snap = snapRect(
      const Rect.fromLTWH(98, 40, 100, 20),
      [0, 100, 300],
      [0, 200],
      6,
    );
    expect(snap.offset, const Offset(100, 40));
    expect((snap.x, snap.y), (100, null));
  });

  test('الترقيم يستثني الغلاف والفهرس، والنسخ مستقل', () {
    final project = _project();
    expect(
      [for (var i = 0; i < 4; i++) DesignRenderer.pageNumber(project, i)],
      [null, null, 1, 2],
    );
    final copy = project.pages.first.duplicate();
    expect(copy.id, isNot(project.pages.first.id));
    expect(copy.elements.first.id, isNot(project.pages.first.elements.first.id));
    expect(
      DesignProject.fromJson(
        jsonDecode(jsonEncode(project.toJson())) as Map<String, dynamic>,
      ).toJson(),
      project.toJson(),
    );
  });

  test('المزامنة: الأحدث يغلب، والحذف يغلب', () {
    final old = _project();
    final newer = old.clone()
      ..title = 'أحدث'
      ..updatedAt = DateTime(2027);
    final local = LocalSnapshot.fromJson({
      'designs': [old.toJson()],
    });
    final cloud = newer.toJson()..['pages'] = jsonEncode(newer.toJson()['pages']);
    expect(
      CloudSyncService.mergeSnapshots(local, remoteDesigns: [cloud])
          .designs
          .single
          .title,
      'أحدث',
    );
    expect(
      CloudSyncService.mergeSnapshots(
        local,
        remoteDesigns: [cloud],
        remoteDeletedIds: {'p'},
      ).designs,
      isEmpty,
    );
  });

  test('التصدير: PDF وصور وحزمة تُستورد', () async {
    await _loadFonts();
    final dir = Directory.systemTemp.createTempSync('design');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/a.png').writeAsBytesSync(
      File('assets/fonts/OFL.txt').readAsBytesSync(),
    );
    final project = _project();
    project.pages.first.elements.add(
      DesignElement(
        type: ElementType.image,
        x: 10,
        y: 10,
        w: 40,
        h: 40,
        props: {'file': 'a.png'},
      ),
    );

    final pdf = await exportDesignPdf(project, dir);
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    final images = await exportDesignImages(project, dir, [0, 2]);
    expect(images.keys, ['page-1.png', 'page-3.png']);

    final package = await exportDesignPackage(project, dir);
    final imported = await importDesignPackage(package, dir);
    final file = imported.pages.first.elements.last.props['file'] as String;
    expect(file, isNot('a.png'));
    expect(File('${dir.path}/$file').existsSync(), isTrue);

    final out = Platform.environment['DESIGN_OUT'];
    if (out != null) {
      File('$out/design.pdf').writeAsBytesSync(pdf);
    }
  });

  test('تصميم من مستند: فاصل الصفحة والتوزيع على الصفحات', () async {
    await _loadFonts();
    final now = DateTime(2026);
    final project =
        DesignProject(id: 'p', title: 't', createdAt: now, updatedAt: now);
    final pages = await pagesFromDocument(
      WritingDocument(
        id: 'd',
        title: 'd',
        createdAt: now,
        updatedAt: now,
        ops: [
          {'insert': 'أول\n'},
          {
            'insert': {'pagebreak': 'true'}
          },
          {'insert': '\n${'فقرة من المتن تملأ الصفحة.\n' * 40}'},
        ],
      ),
      project,
      Directory.systemTemp,
    );
    expect(pages.length, greaterThan(2));
    final renderer = DesignRenderer(Directory.systemTemp);
    addTearDown(renderer.dispose);
    for (final page in pages) {
      await renderer.prepare(page);
      expect(renderer.overflows(page.elements.single), isFalse);
    }
  });

  testWidgets('المحرر: تحديد وسحب وقفل وتراجع وحفظ واستكمال', (tester) async {
    final dir = Directory.systemTemp.createTempSync('design_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({});
    for (final (name, value) in [
      ('plugins.flutter.io/path_provider', dir.path as Object?),
      ('dev.fluttercommunity.plus/connectivity_status', null),
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => value,
      );
    }
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    late AppState state;
    late String id;
    Future<void> io() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    Future<void> launch() async {
      await tester.runAsync(() async {
        state = AppState(cloudSync: _Offline());
        await state.initialize();
      });
      state.setSection(AppSection.writing);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          key: UniqueKey(),
          value: state,
          child: const AlMulimApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    await launch();
    await tester.runAsync(() async {
      id = (await state.addDesign(_project())).id;
    });
    await tester.tap(find.text('التصميم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كتابي'));
    await tester.pump();
    await io();
    await io();

    DesignElement element() =>
        state.findDesign(id)!.pages.first.elements[1];
    final before = element();
    Offset screen(Offset page) {
      final canvas = tester.state<DesignCanvasState>(find.byType(DesignCanvas));
      return tester.getTopLeft(find.byType(DesignCanvas)) +
          canvas.origin +
          page * canvas.scale;
    }

    final center =
        Offset(before.x + before.w / 2, before.y + before.h / 2);
    await tester.tapAt(screen(center));
    await tester.pumpAndSettle();
    expect(find.text('المظهر'), findsOneWidget);

    await tester.dragFrom(screen(center), const Offset(0, 90));
    await tester.pump(const Duration(seconds: 1));
    await io();
    expect(element().y, greaterThan(before.y + 40));

    await tester.tap(find.byTooltip('تراجع'));
    await tester.pump(const Duration(seconds: 1));
    await io();
    expect(element().y, before.y);

    // تغيير المقاس من الركن
    await tester.dragFrom(
      screen(Offset(before.x + before.w, before.y + before.h)),
      const Offset(-60, 40),
    );
    await tester.pump(const Duration(seconds: 1));
    await io();
    expect(element().w, lessThan(before.w));
    expect(element().h, greaterThan(before.h));
    await tester.tap(find.byTooltip('تراجع'));
    await tester.pump(const Duration(seconds: 1));
    await io();

    await tester.tap(find.text('قفل'));
    await tester.pump(const Duration(seconds: 1));
    await io();
    await tester.dragFrom(screen(center), const Offset(0, 90));
    await tester.pump(const Duration(seconds: 1));
    await io();
    expect(element().locked, isTrue);
    expect(element().y, before.y);

    final out = Platform.environment['DESIGN_OUT'];
    if (out != null) {
      await expectLater(
        find.byType(AlMulimApp),
        matchesGoldenFile('$out/editor.png'),
      );
    }

    // إغلاق التطبيق والمحرر مفتوح ثم فتحه من جديد
    await tester.pumpWidget(const SizedBox());
    await io();
    await launch();
    await io();
    expect(find.byType(DesignEditorScreen), findsOneWidget);
    await tester.tap(find.byTooltip('رجوع'));
    await io();
    expect(state.openDesignId, isNull);
  });
}
