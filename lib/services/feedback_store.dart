import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/api_client.dart';
import '../core/json_util.dart';
import '../models/feedback.dart';
import '../models/user.dart';
import 'rdv_api.dart';

/// « Hors-ligne d'abord » (comme lib/feedbacks/service.ts) : les écritures vont
/// d'abord dans le stockage local, puis [sync] les envoie à l'API et récupère
/// la version du serveur, qui fait foi.
class FeedbackStore extends ChangeNotifier {
  FeedbackStore(this._api, this._prefs);

  final RdvApi _api;
  final SharedPreferences _prefs;
  static const _uuid = Uuid();

  AppUser? _user;
  List<FeedbackItem> items = [];
  List<String> _deleted = []; // suppressions à envoyer
  bool syncing = false;
  String? lastError;

  String get _itemsKey => 'feedbacks_${_user?.id}';
  String get _deletedKey => 'feedbacks_deleted_${_user?.id}';

  /// À appeler après la connexion (ou au changement d'utilisateur).
  Future<void> bind(AppUser? user) async {
    if (_user?.id == user?.id) return;
    _user = user;
    items = [];
    _deleted = [];
    if (user != null) {
      final raw = _prefs.getString(_itemsKey);
      if (raw != null) {
        try {
          items = asList(jsonDecode(raw), FeedbackItem.fromJson);
        } catch (_) {}
      }
      _deleted = _prefs.getStringList(_deletedKey) ?? [];
    }
    notifyListeners();
    if (user != null) sync();
  }

  Future<void> _save() async {
    await _prefs.setString(_itemsKey, jsonEncode(items.map((f) => f.toJson()).toList()));
    await _prefs.setStringList(_deletedKey, _deleted);
  }

  FeedbackItem? byId(String id) {
    for (final f in items) {
      if (f.id == id) return f;
    }
    return null;
  }

  List<FeedbackItem> get sorted =>
      [...items]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  // --- Écritures (locales, puis synchronisation) ----------------------------

  Future<FeedbackItem> create({
    required String type,
    required String appointmentId,
    required String doctorId,
    required String doctorName,
    required String content,
    int? rating,
    String? subject,
  }) async {
    final u = _user!;
    final errors = validateFeedback(
      type: type,
      content: content,
      rating: rating,
      subject: subject,
      appointmentId: appointmentId,
    );
    if (errors.isNotEmpty) throw ApiException(errors.join('\n'), 400);
    if (type == FbType.review &&
        items.any((f) => f.isReview && f.appointmentId == appointmentId)) {
      throw ApiException('Un avis existe déjà pour ce rendez-vous.', 409);
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final fb = FeedbackItem(
      id: _uuid.v4(),
      userId: u.id,
      userName: u.name,
      doctorId: doctorId,
      doctorName: doctorName,
      appointmentId: appointmentId,
      type: type,
      rating: type == FbType.review ? rating : null,
      subject: type == FbType.complaint ? subject?.trim() : null,
      content: content.trim(),
      createdAt: now,
      updatedAt: now,
      pending: true,
    );
    items.add(fb);
    await _save();
    notifyListeners();
    _syncInBackground();
    return fb;
  }

  /// Le patient modifie son avis / sa réclamation.
  Future<void> edit(String id, {String? content, int? rating, String? subject}) async {
    final f = byId(id);
    if (f == null) return;
    final next = (
      content: content ?? f.content,
      rating: rating ?? f.rating,
      subject: subject ?? f.subject,
    );
    final errors = validateFeedback(
      type: f.type,
      content: next.content,
      rating: next.rating,
      subject: next.subject,
      appointmentId: f.appointmentId,
    );
    if (errors.isNotEmpty) throw ApiException(errors.join('\n'), 400);
    f.content = next.content.trim();
    if (f.isReview) {
      f.rating = next.rating;
    } else {
      f.subject = next.subject?.trim();
    }
    _touch(f);
    await _save();
    notifyListeners();
    _syncInBackground();
  }

  /// Le médecin répond et/ou fait avancer le statut d'une réclamation.
  Future<void> respond(String id, {String? response, String? status}) async {
    final f = byId(id);
    if (f == null) return;
    if (response != null) {
      if (response.trim().length < 3) throw ApiException('Réponse trop courte.', 400);
      f.response = response.trim();
    }
    if (status != null && status != f.status) {
      if (f.isReview || FbStatus.next[f.status] != status) {
        throw ApiException('Transition interdite.', 409);
      }
      f.status = status;
    }
    _touch(f);
    await _save();
    notifyListeners();
    _syncInBackground();
  }

  Future<void> remove(String id) async {
    final f = byId(id);
    if (f == null) return;
    items.remove(f);
    if (!f.pending) _deleted.add(id); // jamais envoyé = rien à supprimer côté serveur
    await _save();
    notifyListeners();
    _syncInBackground();
  }

  void _touch(FeedbackItem f) {
    f.updatedAt = DateTime.now().toUtc().toIso8601String();
    f.pending = true;
  }

  // --- Synchronisation -------------------------------------------------------

  void _syncInBackground() {
    sync().catchError((_) {});
  }

  Future<void> sync() async {
    if (_user == null || syncing) return;
    syncing = true;
    lastError = null;
    notifyListeners();
    try {
      // 1. suppressions
      for (final id in [..._deleted]) {
        try {
          await _api.client.delete('/api/feedbacks/$id');
          _deleted.remove(id);
        } on ApiException catch (e) {
          if (e.isNetwork) rethrow;
          _deleted.remove(id); // 404/403 : plus rien à faire
        }
      }
      // 2. créations / modifications en attente
      for (final f in items.where((f) => f.pending).toList()) {
        try {
          final res = await _api.client.put('/api/feedbacks/${f.id}', body: {
            'type': f.type,
            'rating': f.rating,
            'subject': f.subject,
            'content': f.content,
            'appointment_id': f.appointmentId,
            'response': f.response,
            'status': f.status,
          });
          final saved = FeedbackItem.fromJson(asMap(res));
          final i = items.indexWhere((x) => x.id == f.id);
          if (i >= 0) items[i] = saved;
        } on ApiException catch (e) {
          if (e.isNetwork) rethrow;
          // Refus du serveur (règle métier) : on abandonne la modification locale.
          lastError = e.message;
          items.removeWhere((x) => x.id == f.id && f.createdAt == x.createdAt && e.status == 400);
          f.pending = false;
        }
      }
      // 3. version du serveur (fait foi), en gardant ce qui reste en attente
      final remote = asList(await _api.client.get('/api/feedbacks'), FeedbackItem.fromJson);
      final pending = items.where((f) => f.pending).toList();
      items = [
        ...remote.where((r) => !pending.any((p) => p.id == r.id)),
        ...pending,
      ];
    } on ApiException catch (e) {
      if (!e.isNetwork) lastError = e.message;
    } finally {
      syncing = false;
      await _save();
      notifyListeners();
    }
  }
}
