import 'package:flutter_test/flutter_test.dart';
import 'package:rdv_sante/models/appointment.dart';

Appointment appt(String status, {String mode = ApptMode.onSite, String? meetUrl}) => Appointment(
      id: '1',
      patientId: 'p1',
      patientName: 'Sara',
      doctorId: 'd1',
      doctorName: 'Dr X',
      specialty: 'Cardiologie',
      date: '2026-12-20',
      time: '10:00',
      reason: 'Consultation',
      status: status,
      mode: mode,
      meetUrl: meetUrl,
    );

void main() {
  group('droits du patient', () {
    test('en attente : modifier et annuler', () {
      final a = appt(ApptStatus.pending);
      expect(a.canPatientEdit, isTrue);
      expect(a.canPatientCancel, isTrue);
    });

    test('accepté : annuler seulement', () {
      final a = appt(ApptStatus.accepted);
      expect(a.canPatientEdit, isFalse);
      expect(a.canPatientCancel, isTrue);
    });

    test('refusé, annulé, terminé : rien', () {
      for (final s in [ApptStatus.refused, ApptStatus.cancelled, ApptStatus.done]) {
        final a = appt(s);
        expect(a.canPatientEdit, isFalse, reason: s);
        expect(a.canPatientCancel, isFalse, reason: s);
      }
    });
  });

  group('visioconférence', () {
    test('liens Google Meet', () {
      expect(isMeetUrl('https://meet.google.com/abc-defg-hij'), isTrue);
      expect(isMeetUrl('https://meet.google.com/abc-defg-hij?authuser=0'), isTrue);
      expect(isMeetUrl('http://meet.google.com/abc-defg-hij'), isFalse);
      expect(isMeetUrl('https://meet.google.com.evil.com/abc-defg-hij'), isFalse);
      expect(isMeetUrl('https://zoom.us/j/123'), isFalse);
      expect(isMeetUrl(''), isFalse);
    });

    test('lecture JSON : sur place par défaut, lien seulement pour la visio', () {
      final old = Appointment.fromJson({'id': '1', 'status': 'En attente'});
      expect(old.isVideo, isFalse);
      expect(old.hasMeetUrl, isFalse);

      final v = Appointment.fromJson({
        'id': '2',
        'status': 'Accepté',
        'mode': 'VIDEO',
        'meetUrl': 'https://meet.google.com/abc-defg-hij',
      });
      expect(v.isVideo, isTrue);
      expect(v.hasMeetUrl, isTrue);
    });

    test('copyWith conserve le mode et le lien', () {
      final a = appt(ApptStatus.accepted, mode: ApptMode.video, meetUrl: 'https://meet.google.com/abc-defg-hij');
      final b = a.copyWith(status: ApptStatus.done);
      expect(b.status, ApptStatus.done);
      expect(b.isVideo, isTrue);
      expect(b.meetUrl, a.meetUrl);
    });
  });
}
