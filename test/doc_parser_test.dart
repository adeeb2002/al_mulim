import 'package:al_mulim/core/utils/doc_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('استخراج نص وحواشي ملف Word 97 مع التشكيل', () {
    final text = parseWordFile('test/fixtures/sample.doc');
    expect(text, startsWith('بِسْمِ اللهِ\nالحمد لله (1)'));
    expect(text, contains('## الحواشي\n(1) حاشية'));
  });
}
