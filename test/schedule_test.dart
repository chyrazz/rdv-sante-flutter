import 'package:flutter_test/flutter_test.dart';
import 'package:rdv_sante/models/schedule.dart';

WeeklySchedule weekdays() => WeeklySchedule(
      slotMinutes: 30,
      days: List.generate(
        7,
        (wd) => DaySchedule(
          enabled: wd >= 1 && wd <= 5,
          ranges: wd >= 1 && wd <= 5
              ? [TimeRange('09:00', '12:00'), TimeRange('14:00', '15:00')]
              : [],
        ),
      ),
    );

void main() {
  test('slotsOfRanges découpe en créneaux', () {
    expect(slotsOfRanges([TimeRange('09:00', '10:30')], 30), ['09:00', '09:30', '10:00']);
  });

  test('slotsForDate : jour ouvré, week-end et congé', () {
    final s = weekdays();
    // 2026-12-02 est un mercredi, 2026-12-06 un dimanche
    expect(slotsForDate(s, '2026-12-02'), [
      '09:00', '09:30', '10:00', '10:30', '11:00', '11:30', '14:00', '14:30',
    ]);
    expect(slotsForDate(s, '2026-12-06'), isEmpty);
    s.daysOff = ['2026-12-02'];
    expect(slotsForDate(s, '2026-12-02'), isEmpty);
    expect(slotsForDate(s, 'pas-une-date'), isEmpty);
  });

  test('jsWeekday : dimanche = 0', () {
    expect(jsWeekday(DateTime(2026, 12, 6)), 0);
    expect(jsWeekday(DateTime(2026, 12, 7)), 1);
  });

  test('validateSchedule', () {
    expect(validateSchedule(weekdays()), isNull);

    final noDay = weekdays()..days.forEach((d) => d.enabled = false);
    expect(validateSchedule(noDay), isNotNull);

    final overlap = weekdays()..days[1].ranges = [TimeRange('09:00', '12:00'), TimeRange('11:00', '13:00')];
    expect(validateSchedule(overlap), contains('chevauchent'));

    final reversed = weekdays()..days[1].ranges = [TimeRange('12:00', '09:00')];
    expect(validateSchedule(reversed), isNotNull);

    final tooShort = weekdays()
      ..slotMinutes = 60
      ..days[1].ranges = [TimeRange('09:00', '09:30')];
    expect(validateSchedule(tooShort), contains('plus courte'));
  });

  test('toJson / fromJson aller-retour', () {
    final s = weekdays()..daysOff = ['2026-12-25'];
    final back = WeeklySchedule.fromJson(s.toJson());
    expect(back.toJson(), s.toJson());
  });
}
