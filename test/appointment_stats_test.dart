import 'package:flutter_test/flutter_test.dart';
import 'package:rdv_sante/models/appointment.dart';
import 'package:rdv_sante/models/appointment_stats.dart';

Appointment appt(String id, String patientId, String name, String date, String status,
        {String time = '10:00'}) =>
    Appointment(
      id: id,
      patientId: patientId,
      patientName: name,
      doctorId: 'd1',
      doctorName: 'Dr X',
      specialty: 'Cardiologie',
      date: date,
      time: time,
      reason: 'Consultation',
      status: status,
    );

void main() {
  group('rendez-vous par jour', () {
    test('compte les rendez-vous pris, hors refusés et annulés', () {
      final list = [
        appt('1', 'p1', 'Sara', '2026-12-12', ApptStatus.accepted),
        appt('2', 'p2', 'Ali', '2026-12-12', ApptStatus.pending, time: '11:00'),
        appt('3', 'p3', 'Amel', '2026-12-12', ApptStatus.refused, time: '12:00'),
        appt('4', 'p1', 'Sara', '2026-12-13', ApptStatus.done),
        appt('5', 'p1', 'Sara', '2026-12-14', ApptStatus.cancelled),
        appt('6', 'p1', 'Sara', '2027-01-30', ApptStatus.accepted), // hors fenêtre
      ];
      final counts = appointmentCountsPerDay(list, DateTime(2026, 12, 11), 5);
      expect(counts, [0, 2, 1, 0, 0]);
    });

    test('change de mois correctement', () {
      final counts = appointmentCountsPerDay(
          [appt('1', 'p1', 'Sara', '2027-01-01', ApptStatus.accepted)], DateTime(2026, 12, 30), 4);
      expect(counts, [0, 0, 1, 0]);
    });
  });

  group('dossiers patients', () {
    test('regroupe par patient, tri alphabétique, plus récent en tête', () {
      final list = [
        appt('1', 'p2', 'Sara', '2026-11-01', ApptStatus.done),
        appt('2', 'p1', 'Ali', '2026-12-01', ApptStatus.accepted),
        appt('3', 'p2', 'Sara', '2026-12-20', ApptStatus.pending),
      ];
      final patients = summarizePatients(list);
      expect(patients.map((p) => p.name), ['Ali', 'Sara']);
      expect(patients.last.total, 2);
      expect(patients.last.latest.id, '3');
    });

    test('ignore les patients dont tous les rendez-vous sont refusés ou annulés', () {
      final list = [
        appt('1', 'p1', 'Ali', '2026-12-01', ApptStatus.refused),
        appt('2', 'p1', 'Ali', '2026-12-02', ApptStatus.cancelled),
        appt('3', 'p2', 'Sara', '2026-12-03', ApptStatus.pending),
      ];
      expect(summarizePatients(list).map((p) => p.id), ['p2']);
    });
  });
}
