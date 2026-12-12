import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/json_util.dart';
import '../models/patient_record.dart';
import '../models/user.dart';
import 'rdv_api.dart';

/// Dossier médical du patient connecté : « hors-ligne d'abord ».
/// Les modifications sont enregistrées sur l'appareil, puis envoyées au
/// serveur (`PUT /api/patient/record`) pour que le médecin puisse les consulter.
class PatientRecordStore extends ChangeNotifier {
  PatientRecordStore(this._api, this._prefs);

  final RdvApi _api;
  final SharedPreferences _prefs;

  AppUser? _user;
  PatientRecord? record;
  bool syncing = false;

  /// Dernier message d'erreur de synchronisation (null = tout va bien).
  String? lastError;

  String get _key => 'patient_record_${_user?.id}';

  /// À appeler à la connexion / au changement d'utilisateur.
  Future<void> bind(AppUser? user) async {
    if (_user?.id == user?.id) return;
    _user = user;
    record = null;
    lastError = null;
    if (user != null && !user.isDoctor) {
      final raw = _prefs.getString(_key);
      if (raw != null) {
        try {
          record = PatientRecord.fromJson(asMap(jsonDecode(raw)));
        } catch (_) {}
      }
      notifyListeners();
      sync();
    } else {
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    final r = record;
    if (r == null) return;
    await _prefs.setString(_key, jsonEncode(r.toJson(withLocalFlags: true)));
  }

  /// Valide, enregistre localement puis synchronise.
  Future<void> save(PatientRecord r) async {
    final errors = validateRecord(r);
    if (errors.isNotEmpty) throw ApiException(errors.join('\n'), 400);
    if (r.hasChronic == false) {
      r.chronicDiseases = [];
      r.otherChronic = '';
    }
    if (r.hadSurgeries == false) r.surgeries = [];
    r.updatedAt = DateTime.now().toUtc().toIso8601String();
    r.pending = true;
    record = r;
    await _persist();
    notifyListeners();
    sync().catchError((_) {});
  }

  Future<void> sync() async {
    if (_user == null || _user!.isDoctor || syncing) return;
    syncing = true;
    lastError = null;
    notifyListeners();
    try {
      final local = record;
      if (local != null && local.pending) {
        await _api.savePatientRecord(local);
        local.pending = false;
      } else {
        // Rien en attente : on récupère la version du serveur (fait foi).
        final remote = await _api.patientRecord();
        if (remote != null) record = remote;
      }
    } on ApiException catch (e) {
      // Pas de réseau ou endpoint absent : le dossier reste sur l'appareil.
      if (!e.isNetwork && e.status != 404 && e.status != 405) lastError = e.message;
    } finally {
      syncing = false;
      await _persist();
      notifyListeners();
    }
  }
}
