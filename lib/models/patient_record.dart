import '../core/json_util.dart';

/// Une opération chirurgicale passée : nom + date (AAAA-MM-JJ).
class Surgery {
  Surgery({required this.id, this.name = '', this.date = '', this.notes = ''});

  final String id;
  String name;
  String date;
  String notes;

  factory Surgery.fromJson(Map<String, dynamic> j) => Surgery(
        id: asStr(j['id']),
        name: asStr(j['name']),
        date: asStr(j['date']),
        notes: asStr(j['notes']),
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'date': date, 'notes': notes};
}

/// Maladies chroniques proposées (l'utilisateur peut en ajouter d'autres).
const kChronicDiseases = <String>[
  'Diabète',
  'Hypertension artérielle',
  'Asthme',
  'Maladie cardiaque',
  'Insuffisance rénale',
  'Cholestérol élevé',
  'Épilepsie',
  'Maladie de la thyroïde',
  'Arthrose / rhumatisme',
  'Cancer',
];

const kBloodGroups = <String>['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// Dossier médical du patient : rempli par le patient, consulté par le médecin.
class PatientRecord {
  PatientRecord({
    this.firstName = '',
    this.lastName = '',
    this.birthDate = '',
    this.sex = '',
    this.phone = '',
    this.bloodGroup = '',
    this.heightCm,
    this.weightKg,
    this.hasChronic,
    List<String>? chronicDiseases,
    this.otherChronic = '',
    this.allergies = '',
    this.currentMedications = '',
    this.hadSurgeries,
    List<Surgery>? surgeries,
    this.familyHistory = '',
    this.smoker = '',
    this.emergencyName = '',
    this.emergencyPhone = '',
    this.updatedAt = '',
    this.pending = false,
  })  : chronicDiseases = chronicDiseases ?? [],
        surgeries = surgeries ?? [];

  String firstName, lastName;
  String birthDate; // AAAA-MM-JJ
  String sex; // 'F' | 'M' | ''
  String phone, bloodGroup;
  double? heightCm, weightKg;

  /// null = pas encore répondu, true / false = réponse du patient.
  bool? hasChronic;
  List<String> chronicDiseases;
  String otherChronic;

  String allergies, currentMedications;

  bool? hadSurgeries;
  List<Surgery> surgeries;

  String familyHistory;
  String smoker; // 'NO' | 'YES' | 'FORMER' | ''
  String emergencyName, emergencyPhone;

  String updatedAt;

  /// Modifié sur l'appareil mais pas encore envoyé au serveur.
  bool pending;

  String get fullName => '$firstName $lastName'.trim();

  /// Âge calculé à partir de la date de naissance (null si inconnue).
  int? ageAt(DateTime now) {
    final d = DateTime.tryParse(birthDate);
    if (d == null) return null;
    var a = now.year - d.year;
    if (now.month < d.month || (now.month == d.month && now.day < d.day)) a--;
    return a < 0 ? null : a;
  }

  int? get age => ageAt(DateTime.now());

  double? get bmi {
    final h = heightCm, w = weightKg;
    if (h == null || w == null || h <= 0) return null;
    final m = h / 100;
    return w / (m * m);
  }

  /// Toutes les maladies chroniques (liste + « autre »), sans doublon.
  List<String> get allChronic => [
        ...chronicDiseases,
        for (final o in otherChronic.split(RegExp(r'[,;\n]')))
          if (o.trim().isNotEmpty && !chronicDiseases.contains(o.trim())) o.trim(),
      ];

  /// Avancement du dossier, 0.0 → 1.0.
  double get completion {
    final checks = <bool>[
      firstName.trim().isNotEmpty,
      lastName.trim().isNotEmpty,
      DateTime.tryParse(birthDate) != null,
      sex.isNotEmpty,
      phone.trim().isNotEmpty,
      bloodGroup.isNotEmpty,
      heightCm != null,
      weightKg != null,
      hasChronic != null,
      hadSurgeries != null,
      allergies.trim().isNotEmpty,
      emergencyPhone.trim().isNotEmpty,
    ];
    return checks.where((c) => c).length / checks.length;
  }

  factory PatientRecord.fromJson(Map<String, dynamic> j) => PatientRecord(
        firstName: asStr(j['firstName']),
        lastName: asStr(j['lastName']),
        birthDate: asStr(j['birthDate']),
        sex: asStr(j['sex']),
        phone: asStr(j['phone']),
        bloodGroup: asStr(j['bloodGroup']),
        heightCm: asDoubleOrNull(j['heightCm']),
        weightKg: asDoubleOrNull(j['weightKg']),
        hasChronic: j['hasChronic'] is bool ? j['hasChronic'] as bool : null,
        chronicDiseases: asStrList(j['chronicDiseases']),
        otherChronic: asStr(j['otherChronic']),
        allergies: asStr(j['allergies']),
        currentMedications: asStr(j['currentMedications']),
        hadSurgeries: j['hadSurgeries'] is bool ? j['hadSurgeries'] as bool : null,
        surgeries: asList(j['surgeries'], Surgery.fromJson),
        familyHistory: asStr(j['familyHistory']),
        smoker: asStr(j['smoker']),
        emergencyName: asStr(j['emergencyName']),
        emergencyPhone: asStr(j['emergencyPhone']),
        updatedAt: asStr(j['updatedAt']),
        pending: j['pending'] == true,
      );

  Map<String, dynamic> toJson({bool withLocalFlags = false}) => {
        'firstName': firstName,
        'lastName': lastName,
        'birthDate': birthDate,
        'sex': sex,
        'phone': phone,
        'bloodGroup': bloodGroup,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'hasChronic': hasChronic,
        'chronicDiseases': chronicDiseases,
        'otherChronic': otherChronic,
        'allergies': allergies,
        'currentMedications': currentMedications,
        'hadSurgeries': hadSurgeries,
        'surgeries': surgeries.map((s) => s.toJson()).toList(),
        'familyHistory': familyHistory,
        'smoker': smoker,
        'emergencyName': emergencyName,
        'emergencyPhone': emergencyPhone,
        'updatedAt': updatedAt,
        if (withLocalFlags) 'pending': pending,
      };
}

/// Règles de validation (messages en français). Liste vide = dossier valide.
List<String> validateRecord(PatientRecord r, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final errors = <String>[];

  if (r.firstName.trim().isEmpty) errors.add('Le prénom est obligatoire.');
  if (r.lastName.trim().isEmpty) errors.add('Le nom est obligatoire.');

  final birth = DateTime.tryParse(r.birthDate);
  if (birth == null) {
    errors.add('La date de naissance est obligatoire.');
  } else if (birth.isAfter(today)) {
    errors.add('La date de naissance ne peut pas être dans le futur.');
  } else if (today.year - birth.year > 120) {
    errors.add('La date de naissance semble incorrecte.');
  }

  final h = r.heightCm, w = r.weightKg;
  if (h != null && (h < 30 || h > 250)) errors.add('La taille doit être entre 30 et 250 cm.');
  if (w != null && (w < 1 || w > 400)) errors.add('Le poids doit être entre 1 et 400 kg.');

  if (r.hasChronic == true && r.allChronic.isEmpty) {
    errors.add('Indiquez au moins une maladie chronique (ou répondez « Non »).');
  }

  if (r.hadSurgeries == true) {
    if (r.surgeries.isEmpty) {
      errors.add('Ajoutez au moins une opération (ou répondez « Non »).');
    }
    for (final s in r.surgeries) {
      final label = s.name.trim().isEmpty ? 'Une opération' : 'L\'opération « ${s.name.trim()} »';
      if (s.name.trim().isEmpty) errors.add('Chaque opération doit avoir un nom.');
      final d = DateTime.tryParse(s.date);
      if (d == null) {
        errors.add('$label : la date est obligatoire.');
      } else if (d.isAfter(today)) {
        errors.add('$label : la date ne peut pas être dans le futur.');
      } else if (birth != null && d.isBefore(birth)) {
        errors.add('$label : la date est antérieure à la naissance.');
      }
    }
  }
  return errors;
}
