import 'package:flutter_test/flutter_test.dart';
import 'package:rdv_sante/models/patient_record.dart';

PatientRecord valid() => PatientRecord(
      firstName: 'Sara',
      lastName: 'Othmani',
      birthDate: '1995-06-15',
    );

void main() {
  final now = DateTime(2026, 12, 12);

  group('dossier patient', () {
    test('âge calculé à la date du jour', () {
      expect(valid().ageAt(now), 31);
      expect(valid().ageAt(DateTime(2026, 6, 14)), 30); // veille de l'anniversaire
      expect(valid().ageAt(DateTime(2026, 6, 15)), 31);
    });

    test('champs obligatoires', () {
      expect(validateRecord(PatientRecord(), now: now), hasLength(3));
      expect(validateRecord(valid(), now: now), isEmpty);
    });

    test('date de naissance dans le futur refusée', () {
      final r = valid()..birthDate = '2030-01-01';
      expect(validateRecord(r, now: now), isNotEmpty);
    });

    test('maladies chroniques : « Oui » sans maladie refusé', () {
      final r = valid()..hasChronic = true;
      expect(validateRecord(r, now: now), hasLength(1));
      r.chronicDiseases = ['Diabète'];
      expect(validateRecord(r, now: now), isEmpty);
      r.chronicDiseases = [];
      r.otherChronic = 'Lupus, Crohn';
      expect(r.allChronic, ['Lupus', 'Crohn']);
      expect(validateRecord(r, now: now), isEmpty);
    });

    test('opérations : nom et date obligatoires', () {
      final r = valid()..hadSurgeries = true;
      expect(validateRecord(r, now: now), isNotEmpty); // aucune opération
      r.surgeries = [Surgery(id: '1', name: 'Appendicite')];
      expect(validateRecord(r, now: now), hasLength(1)); // date manquante
      r.surgeries = [Surgery(id: '1', name: 'Appendicite', date: '2030-01-01')];
      expect(validateRecord(r, now: now), hasLength(1)); // date future
      r.surgeries = [Surgery(id: '1', name: 'Appendicite', date: '2010-03-02')];
      expect(validateRecord(r, now: now), isEmpty);
      r.surgeries = [Surgery(id: '1', name: 'Appendicite', date: '1990-01-01')];
      expect(validateRecord(r, now: now), hasLength(1)); // avant la naissance
    });

    test('JSON aller-retour', () {
      final r = valid()
        ..hasChronic = true
        ..chronicDiseases = ['Asthme']
        ..hadSurgeries = true
        ..surgeries = [Surgery(id: 's1', name: 'Amygdales', date: '2001-05-05')]
        ..heightCm = 170
        ..weightKg = 65.5;
      final back = PatientRecord.fromJson(r.toJson());
      expect(back.fullName, 'Sara Othmani');
      expect(back.hasChronic, true);
      expect(back.surgeries.single.date, '2001-05-05');
      expect(back.weightKg, 65.5);
      expect(back.bmi, closeTo(22.7, 0.1));
    });

    test('avancement', () {
      expect(PatientRecord().completion, 0);
      expect(valid().completion, greaterThan(0));
    });
  });
}
