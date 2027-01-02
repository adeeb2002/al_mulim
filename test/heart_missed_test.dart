import 'package:al_mulim/models/heart_exercise_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الأيام الفائتة منذ آخر تسجيل دون اليوم', () {
    final exercise = HeartExerciseModel(
      id: 'a',
      title: 'ذكر',
      targetDays: 40,
      createdAt: DateTime(2026, 3, 1),
      updatedAt: DateTime(2026, 3, 1),
      doneDates: const ['2026-03-27'],
    );
    expect(exercise.missedDays(DateTime(2026, 3, 28, 23)), isEmpty);
    expect(exercise.missedDays(DateTime(2026, 3, 31)), [
      DateTime(2026, 3, 28),
      DateTime(2026, 3, 29),
      DateTime(2026, 3, 30),
    ]);
    // العداد المصفَّر لا يُطالَب بأيام
    expect(
      exercise.copyWith(doneDates: []).missedDays(DateTime(2026, 4, 1)),
      isEmpty,
    );
  });
}
