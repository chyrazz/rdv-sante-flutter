import '../core/json_util.dart';
import 'schedule.dart';

/// Libellés renvoyés par l'API (et attendus en retour pour changer de statut).
class ApptStatus {
  static const pending = 'En attente';
  static const accepted = 'Accepté';
  static const refused = 'Refusé';
  static const cancelled = 'Annulé';
  static const done = 'Terminé';
  static const all = [pending, accepted, refused, cancelled, done];
  static const closed = [refused, cancelled, done];
}

/// Type de rendez-vous : sur place ou visioconférence (Google Meet).
class ApptMode {
  static const onSite = 'ON_SITE';
  static const video = 'VIDEO';
}

/// Lien Google Meet valide (même règle que le serveur).
bool isMeetUrl(String v) => RegExp(
        r'^https://meet\.google\.com/([a-z]{3}-[a-z]{4}-[a-z]{3}|lookup/[A-Za-z0-9_-]+)(\?\S*)?$')
    .hasMatch(v) && v.length <= 200;

class Appointment {
  const Appointment({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.doctorId,
    required this.doctorName,
    required this.specialty,
    required this.date,
    required this.time,
    required this.reason,
    required this.status,
    this.notes = '',
    this.cancelReason,
    this.mode = ApptMode.onSite,
    this.meetUrl,
  });

  final String id, patientId, patientName, doctorId, doctorName, specialty;
  final String date; // AAAA-MM-JJ
  final String time; // HH:MM
  final String reason, status, notes;
  final String? cancelReason;
  final String mode; // ApptMode
  final String? meetUrl; // lien Meet (visio acceptée seulement)

  bool get isVideo => mode == ApptMode.video;
  bool get hasMeetUrl => meetUrl != null && meetUrl!.isNotEmpty;

  /// Patient : modifier = seulement « En attente ».
  bool get canPatientEdit => status == ApptStatus.pending;

  /// Patient : annuler = « En attente » ou « Accepté » (jamais refusé / terminé).
  bool get canPatientCancel => status == ApptStatus.pending || status == ApptStatus.accepted;

  Appointment copyWith({String? status}) => Appointment(
        id: id, patientId: patientId, patientName: patientName,
        doctorId: doctorId, doctorName: doctorName, specialty: specialty,
        date: date, time: time, reason: reason, status: status ?? this.status,
        notes: notes, cancelReason: cancelReason, mode: mode, meetUrl: meetUrl,
      );

  bool get isClosed => ApptStatus.closed.contains(status);
  /// Le médecin peut consulter la fiche du patient (pas pour refusé / annulé).
  bool get canViewPatientFile =>
      status == ApptStatus.pending ||
      status == ApptStatus.accepted ||
      status == ApptStatus.done;
  bool get isActive =>
      status == ApptStatus.pending || status == ApptStatus.accepted;
  DateTime get dateTime => DateTime.tryParse('${date}T$time:00') ?? DateTime(1970);

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
        id: asStr(j['id']),
        patientId: asStr(j['patientId']),
        patientName: asStr(j['patientName']),
        doctorId: asStr(j['doctorId']),
        doctorName: asStr(j['doctorName']),
        specialty: asStr(j['specialty']),
        date: asStr(j['date']),
        time: asStr(j['time']),
        reason: asStr(j['reason']),
        status: asStr(j['status'], ApptStatus.pending),
        notes: asStr(j['notes']),
        cancelReason: j['cancelReason'] == null ? null : asStr(j['cancelReason']),
        mode: asStr(j['mode']) == ApptMode.video ? ApptMode.video : ApptMode.onSite,
        meetUrl: j['meetUrl'] == null || asStr(j['meetUrl']).isEmpty ? null : asStr(j['meetUrl']),
      );
}

class Doctor {
  const Doctor({
    required this.id,
    required this.name,
    required this.specialty,
    required this.address,
    required this.city,
    required this.price,
    required this.schedule,
    required this.initials,
    required this.reservations,
    this.ratingAvg,
    this.ratingCount = 0,
  });

  final String id, name, specialty, address, city, initials;
  final double price;
  final WeeklySchedule schedule;
  final int reservations, ratingCount;
  final double? ratingAvg;

  factory Doctor.fromJson(Map<String, dynamic> j) => Doctor(
        id: asStr(j['id']),
        name: asStr(j['name']),
        specialty: asStr(j['specialty']),
        address: asStr(j['address']),
        city: asStr(j['city']),
        price: asDoubleOrNull(j['price']) ?? 0,
        schedule: WeeklySchedule.fromJson(asMap(j['schedule'])),
        initials: asStr(j['initials']),
        reservations: asInt(j['reservations']),
        ratingAvg: asDoubleOrNull(j['ratingAvg']),
        ratingCount: asInt(j['ratingCount']),
      );
}

class DoctorProfile {
  const DoctorProfile({
    required this.specialty,
    required this.address,
    required this.city,
    required this.price,
    required this.licenseNumber,
  });
  final String specialty, address, city, licenseNumber;
  final double price;

  factory DoctorProfile.fromJson(Map<String, dynamic> j) => DoctorProfile(
        specialty: asStr(j['specialty']),
        address: asStr(j['address']),
        city: asStr(j['city']),
        price: asDoubleOrNull(j['price']) ?? 0,
        licenseNumber: asStr(j['licenseNumber']),
      );
}
