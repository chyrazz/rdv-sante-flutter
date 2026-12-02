import '../core/json_util.dart';

/// Horaires de travail d'un médecin — port de lib/schedule.ts.

class TimeRange {
  TimeRange(this.start, this.end);
  String start; // "09:00"
  String end;

  factory TimeRange.fromJson(Map<String, dynamic> j) =>
      TimeRange(asStr(j['start']), asStr(j['end']));
  Map<String, dynamic> toJson() => {'start': start, 'end': end};
  TimeRange copy() => TimeRange(start, end);
}

class DaySchedule {
  DaySchedule({this.enabled = false, List<TimeRange>? ranges})
      : ranges = ranges ?? [];
  bool enabled;
  List<TimeRange> ranges;

  factory DaySchedule.fromJson(Map<String, dynamic> j) => DaySchedule(
        enabled: asBool(j['enabled']),
        ranges: asList(j['ranges'], TimeRange.fromJson),
      );
  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'ranges': ranges.map((r) => r.toJson()).toList(),
      };
}

class WeeklySchedule {
  WeeklySchedule({
    this.slotMinutes = 30,
    List<DaySchedule>? days,
    List<String>? daysOff,
  })  : days = days ?? List.generate(7, (_) => DaySchedule()),
        daysOff = daysOff ?? [];

  int slotMinutes;

  /// 7 entrées ; index = jour JavaScript (0 = dimanche … 6 = samedi).
  List<DaySchedule> days;

  /// Congés (AAAA-MM-JJ).
  List<String> daysOff;

  factory WeeklySchedule.fromJson(Map<String, dynamic> j) {
    final days = asList(j['days'], DaySchedule.fromJson);
    return WeeklySchedule(
      slotMinutes: asInt(j['slotMinutes'], 30),
      days: days.length == 7 ? days : null,
      daysOff: asStrList(j['daysOff']),
    );
  }

  Map<String, dynamic> toJson() => {
        'slotMinutes': slotMinutes,
        'days': days.map((d) => d.toJson()).toList(),
        'daysOff': daysOff,
      };

  WeeklySchedule copy() => WeeklySchedule(
        slotMinutes: slotMinutes,
        days: days
            .map((d) => DaySchedule(
                enabled: d.enabled, ranges: d.ranges.map((r) => r.copy()).toList()))
            .toList(),
        daysOff: [...daysOff],
      );
}

const slotDurations = [15, 20, 30, 45, 60];

/// Ordre d'affichage : lundi → dimanche (index de jour JS).
const weekdayOrder = [1, 2, 3, 4, 5, 6, 0];
const weekdayLabel = [
  'Dimanche', 'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi',
];
const maxRangesPerDay = 4;

final _timeRe = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
final _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

bool isTime(String v) => _timeRe.hasMatch(v);
bool isIsoDate(String v) => _dateRe.hasMatch(v) && DateTime.tryParse(v) != null;

int toMinutes(String t) {
  final p = t.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

String toTime(int min) =>
    '${(min ~/ 60).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}';

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Jour JS (0 = dimanche) d'une date Dart.
int jsWeekday(DateTime d) => d.weekday % 7;

List<String> slotsOfRanges(List<TimeRange> ranges, int slotMinutes) {
  final out = <String>{};
  for (final r in ranges) {
    if (!isTime(r.start) || !isTime(r.end)) continue;
    for (var m = toMinutes(r.start); m + slotMinutes <= toMinutes(r.end); m += slotMinutes) {
      out.add(toTime(m));
    }
  }
  return out.toList()..sort();
}

/// Créneaux proposés un jour donné (vide si jour fermé, congé ou date invalide).
List<String> slotsForDate(WeeklySchedule s, String date) {
  if (!isIsoDate(date) || s.daysOff.contains(date)) return [];
  final d = DateTime.parse('${date}T12:00:00');
  final day = s.days[jsWeekday(d)];
  return day.enabled ? slotsOfRanges(day.ranges, s.slotMinutes) : [];
}

/// Les prochaines dates où le médecin reçoit.
List<DateTime> upcomingWorkingDates(WeeklySchedule s, int count, {int horizonDays = 90}) {
  final out = <DateTime>[];
  final now = DateTime.now();
  var cursor = DateTime(now.year, now.month, now.day, 12);
  for (var i = 0; i < horizonDays && out.length < count; i++) {
    if (slotsForDate(s, isoDate(cursor)).isNotEmpty) out.add(cursor);
    cursor = cursor.add(const Duration(days: 1));
  }
  return out;
}

/// Vérifie des horaires saisis ; renvoie un message d'erreur ou null.
String? validateSchedule(WeeklySchedule s) {
  if (!slotDurations.contains(s.slotMinutes)) {
    return 'La durée d\'un créneau doit être ${slotDurations.join(', ')} minutes.';
  }
  if (s.days.length != 7) return 'Horaires invalides.';
  for (var wd = 0; wd < 7; wd++) {
    final label = weekdayLabel[wd];
    final day = s.days[wd];
    if (day.ranges.length > maxRangesPerDay) {
      return '$label : $maxRangesPerDay plages horaires au maximum.';
    }
    for (final r in day.ranges) {
      if (!isTime(r.start) || !isTime(r.end)) return '$label : heure invalide.';
      if (toMinutes(r.start) >= toMinutes(r.end)) {
        return '$label : l\'heure de début doit précéder l\'heure de fin.';
      }
      if (toMinutes(r.end) - toMinutes(r.start) < s.slotMinutes) {
        return '$label : la plage ${r.start}–${r.end} est plus courte qu\'un créneau de ${s.slotMinutes} min.';
      }
    }
    final sorted = [...day.ranges]
      ..sort((a, b) => toMinutes(a.start).compareTo(toMinutes(b.start)));
    for (var i = 1; i < sorted.length; i++) {
      if (toMinutes(sorted[i].start) < toMinutes(sorted[i - 1].end)) {
        return '$label : deux plages horaires se chevauchent.';
      }
    }
    if (day.enabled && day.ranges.isEmpty) {
      return '$label : ajoutez une plage horaire ou désactivez ce jour.';
    }
  }
  if (!s.days.any((d) => d.enabled)) {
    return 'Activez au moins un jour de travail (utilisez les congés pour une absence).';
  }
  if (s.daysOff.length > 366 || s.daysOff.any((d) => !isIsoDate(d))) {
    return 'Dates de congé invalides.';
  }
  return null;
}
