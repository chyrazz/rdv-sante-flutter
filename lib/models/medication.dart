import '../core/json_util.dart';

const medicationForms = {
  'TABLET': 'Comprimé',
  'CAPSULE': 'Gélule',
  'SYRUP': 'Sirop',
  'INJECTION': 'Injection',
  'CREAM': 'Crème',
  'DROPS': 'Gouttes',
  'OTHER': 'Autre',
};

class Medication {
  const Medication({
    required this.id,
    required this.name,
    this.genericName = '',
    this.form = 'TABLET',
    this.dosage = '',
    this.category = 'Général',
    this.manufacturer = '',
    this.requiresPrescription = false,
    this.contraindications = const [],
    this.sideEffects = const [],
  });

  final String id, name, genericName, form, dosage, category, manufacturer;
  final bool requiresPrescription;
  final List<String> contraindications, sideEffects;

  factory Medication.fromJson(Map<String, dynamic> j) => Medication(
        id: asStr(j['id']),
        name: asStr(j['name']),
        genericName: asStr(j['genericName']),
        form: asStr(j['form'], 'TABLET'),
        dosage: asStr(j['dosage']),
        category: asStr(j['category'], 'Général'),
        manufacturer: asStr(j['manufacturer']),
        requiresPrescription: asBool(j['requiresPrescription']),
        contraindications: asStrList(j['contraindications']),
        sideEffects: asStrList(j['sideEffects']),
      );
}

class PrescriptionItem {
  const PrescriptionItem({
    required this.medicationId,
    required this.medicationName,
    this.medicationGeneric = '',
    this.form = '',
    this.dosage = '',
    this.frequency = '',
    this.durationDays,
    this.instructions = '',
  });

  final String medicationId, medicationName, medicationGeneric, form;
  final String dosage, frequency, instructions;
  final int? durationDays;

  factory PrescriptionItem.fromJson(Map<String, dynamic> j) => PrescriptionItem(
        medicationId: asStr(j['medicationId']),
        medicationName: asStr(j['medicationName'], 'Médicament'),
        medicationGeneric: asStr(j['medicationGeneric']),
        form: asStr(j['form']),
        dosage: asStr(j['dosage']),
        frequency: asStr(j['frequency']),
        durationDays: j['durationDays'] == null ? null : asInt(j['durationDays']),
        instructions: asStr(j['instructions']),
      );
}

class Prescription {
  const Prescription({
    required this.id,
    required this.appointmentId,
    required this.patientName,
    required this.doctorName,
    required this.items,
    required this.issuedAt,
    this.validUntil,
    this.status = 'ACTIVE',
    this.appointmentDate = '',
    this.appointmentReason = '',
  });

  final String id, appointmentId, patientName, doctorName, status;
  final String appointmentDate, appointmentReason;
  final List<PrescriptionItem> items;
  final String issuedAt;
  final String? validUntil;

  factory Prescription.fromJson(Map<String, dynamic> j) {
    final appt = asMap(j['appointment']);
    return Prescription(
      id: asStr(j['id']),
      appointmentId: asStr(j['appointmentId']),
      patientName: asStr(asMap(j['patient'])['name']),
      doctorName: asStr(asMap(j['doctor'])['name']),
      items: asList(j['items'], PrescriptionItem.fromJson),
      issuedAt: asStr(j['issuedAt']),
      validUntil: j['validUntil'] == null ? null : asStr(j['validUntil']),
      status: asStr(j['status'], 'ACTIVE'),
      appointmentDate: asStr(appt['date']),
      appointmentReason: asStr(appt['reason']),
    );
  }
}
