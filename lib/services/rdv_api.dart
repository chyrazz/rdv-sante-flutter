import '../core/api_client.dart';
import '../core/json_util.dart';
import '../models/appointment.dart';
import '../models/medication.dart';
import '../models/patient_record.dart';
import '../models/schedule.dart';
import '../models/stock.dart';

/// Un appel = un endpoint de l'API Next.js d'origine (app/api/**).
class RdvApi {
  RdvApi(this.client);
  final ApiClient client;

  // --- Médecins & rendez-vous ---------------------------------------------

  Future<List<Doctor>> doctors() async =>
      asList(await client.get('/api/doctors'), Doctor.fromJson);

  Future<List<Appointment>> appointments() async =>
      asList(await client.get('/api/appointments'), Appointment.fromJson);

  Future<Appointment> createAppointment({
    required String doctorId,
    required String date,
    required String time,
    required String reason,
    String mode = ApptMode.onSite,
  }) async =>
      Appointment.fromJson(asMap(await client.post('/api/appointments', body: {
        'doctorId': doctorId,
        'date': date,
        'time': time,
        'reason': reason,
        'mode': mode,
      })));

  Future<Appointment> patchAppointment(String id, Map<String, dynamic> body) async =>
      Appointment.fromJson(asMap(await client.patch('/api/appointments/$id', body: body)));

  // --- Profil & horaires du médecin ---------------------------------------

  Future<DoctorProfile> doctorProfile() async {
    final res = asMap(await client.get('/api/doctor/profile'));
    return DoctorProfile.fromJson(asMap(res['profile']));
  }

  Future<void> saveDoctorProfile({
    required String specialty,
    required String address,
    required String city,
    required String licenseNumber,
    required double price,
  }) =>
      client.put('/api/doctor/profile', body: {
        'specialty': specialty,
        'address': address,
        'city': city,
        'licenseNumber': licenseNumber,
        'price': price,
      });

  Future<WeeklySchedule> schedule() async {
    final res = asMap(await client.get('/api/doctor/schedule'));
    return WeeklySchedule.fromJson(asMap(res['schedule']));
  }

  /// Renvoie le nombre de rendez-vous à venir hors des nouveaux horaires.
  Future<({WeeklySchedule schedule, int outsideCount})> saveSchedule(
      WeeklySchedule s) async {
    final res = asMap(await client.put('/api/doctor/schedule', body: {'schedule': s.toJson()}));
    return (
      schedule: WeeklySchedule.fromJson(asMap(res['schedule'])),
      outsideCount: asInt(res['outsideCount']),
    );
  }


  // --- Dossier médical du patient -----------------------------------------

  /// Dossier du patient connecté (null s'il n'existe pas encore sur le serveur).
  Future<PatientRecord?> patientRecord() async {
    try {
      final res = asMap(await client.get('/api/patient/record'));
      final rec = res['record'];
      return rec is Map ? PatientRecord.fromJson(asMap(rec)) : null;
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<void> savePatientRecord(PatientRecord r) =>
      client.put('/api/patient/record', body: r.toJson());

  /// Dossier d'un patient, pour le médecin (le serveur vérifie qu'il existe
  /// un rendez-vous entre eux). null = le patient n'a pas rempli son dossier.
  Future<PatientRecord?> doctorViewPatientRecord(String patientId) async {
    try {
      final res = asMap(await client.get('/api/patients/$patientId/record'));
      final rec = res['record'];
      return rec is Map ? PatientRecord.fromJson(asMap(rec)) : null;
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  // --- Médicaments --------------------------------------------------------

  Future<List<Medication>> medications({String? q, String? category}) async =>
      asList(
        await client.get('/api/medications', query: {
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
          if (category != null && category != 'ALL') 'category': category,
        }),
        Medication.fromJson,
      );

  Map<String, dynamic> _medBody(Map<String, dynamic> m) => m;

  Future<void> createMedication(Map<String, dynamic> body) =>
      client.post('/api/medications', body: _medBody(body));

  Future<void> updateMedication(String id, Map<String, dynamic> body) =>
      client.put('/api/medications/$id', body: _medBody(body));

  Future<void> deleteMedication(String id) => client.delete('/api/medications/$id');

  // --- Ordonnances --------------------------------------------------------

  Future<List<Prescription>> prescriptions({String? appointmentId}) async =>
      asList(
        await client.get('/api/prescriptions', query: {
          if (appointmentId != null) 'appointmentId': appointmentId,
        }),
        Prescription.fromJson,
      );

  Future<void> createPrescription({
    required String appointmentId,
    required List<Map<String, dynamic>> items,
    DateTime? validUntil,
  }) =>
      client.post('/api/prescriptions', body: {
        'appointmentId': appointmentId,
        'items': items,
        if (validUntil != null) 'validUntil': validUntil.toIso8601String(),
      });

  Future<void> deletePrescription(String id) =>
      client.delete('/api/prescriptions/$id');

  // --- Stock --------------------------------------------------------------

  Future<StockOverview> stock({String? q, String status = 'ALL', String? category}) async {
    final res = asMap(await client.get('/api/stock', query: {
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      'status': status,
      if (category != null && category != 'ALL') 'category': category,
    }));
    return StockOverview(
      asList(res['items'], StockItem.fromJson),
      StockKpis.fromJson(asMap(res['kpis'])),
    );
  }

  Future<void> addStockItem(Map<String, dynamic> body) =>
      client.post('/api/stock', body: body);

  Future<void> patchStockItem(String id, Map<String, dynamic> body) =>
      client.patch('/api/stock/$id', body: body);

  Future<void> deleteStockItem(String id) => client.delete('/api/stock/$id');

  Future<List<StockMovement>> stockMovements(String id) async =>
      asList(await client.get('/api/stock/$id/movements'), StockMovement.fromJson);

  Future<AssistantReply> askStockAssistant(String query) async {
    final res = asMap(await client.post('/api/stock/assistant', body: {'query': query}));
    return AssistantReply(asStr(res['reply']), asStrList(res['suggestions']));
  }

  // --- Forum (analyse IA d'une photo) -------------------------------------

  Future<String> analyzePhoto({
    required String title,
    required String content,
    required String photoDataUrl,
  }) async {
    final res = asMap(await client.post('/api/forum/analyze-photo', body: {
      'title': title,
      'content': content,
      'photo': photoDataUrl,
    }, timeout: const Duration(seconds: 90)));
    return asStr(res['text']);
  }
}
