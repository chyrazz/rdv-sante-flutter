import 'appointment.dart';
import 'schedule.dart' show isoDate;

/// Nombre de rendez-vous pris (hors refusés / annulés) pour chacun des
/// [days] jours à partir de [start].
List<int> appointmentCountsPerDay(List<Appointment> all, DateTime start, int days) {
  final first = DateTime(start.year, start.month, start.day);
  final keys = [
    for (var i = 0; i < days; i++) isoDate(DateTime(first.year, first.month, first.day + i)),
  ];
  final counts = <String, int>{for (final k in keys) k: 0};
  for (final a in all) {
    if (a.status == ApptStatus.refused || a.status == ApptStatus.cancelled) continue;
    final c = counts[a.date];
    if (c != null) counts[a.date] = c + 1;
  }
  return [for (final k in keys) counts[k]!];
}

/// Un patient et ses rendez-vous chez le médecin connecté.
class PatientSummary {
  PatientSummary({required this.id, required this.name, required this.appointments});
  final String id, name;

  /// Du plus récent au plus ancien.
  final List<Appointment> appointments;

  int get total => appointments.length;
  Appointment get latest => appointments.first;
}

/// Regroupe les rendez-vous par patient. Seuls les patients dont au moins un
/// rendez-vous donne accès à la fiche (en attente, accepté, terminé) sont
/// listés — même règle que le serveur. Tri alphabétique.
List<PatientSummary> summarizePatients(List<Appointment> all) {
  final byPatient = <String, List<Appointment>>{};
  for (final a in all) {
    (byPatient[a.patientId] ??= []).add(a);
  }
  final out = <PatientSummary>[];
  for (final e in byPatient.entries) {
    final list = [...e.value]..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    if (!list.any((a) => a.canViewPatientFile)) continue;
    out.add(PatientSummary(id: e.key, name: list.first.patientName, appointments: list));
  }
  out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return out;
}
