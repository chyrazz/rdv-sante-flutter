import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/api_client.dart';
import '../core/json_util.dart';
import '../models/forum.dart';
import '../models/user.dart';
import 'rdv_api.dart';

class ForumException implements Exception {
  ForumException(this.message);
  final String message;
  @override
  String toString() => message;
}

class QuestionSummary {
  QuestionSummary(this.question, this.replies);
  final ForumQuestion question;
  final List<ForumReply> replies;

  bool get hasDoctorReply => replies.any((r) => r.isDoctor);
  bool get closed => isQuestionClosed(question, replies);
}

/// Forum stocké sur l'appareil (comme l'application d'origine, qui utilise
/// IndexedDB). Seule l'analyse de photo par l'IA appelle le serveur.
class ForumStore extends ChangeNotifier {
  ForumStore(this._api, this._prefs) {
    _load();
  }

  final RdvApi _api;
  final SharedPreferences _prefs;
  static const _uuid = Uuid();
  static const _qKey = 'forum_questions';
  static const _rKey = 'forum_replies';

  List<ForumQuestion> _questions = [];
  List<ForumReply> _replies = [];

  // Analyses IA en cours / dernières erreurs (par id de question).
  final Set<String> _analyzing = {};
  final Map<String, String> _aiErrors = {};

  bool isAnalyzing(String questionId) => _analyzing.contains(questionId);
  String? aiError(String questionId) => _aiErrors[questionId];

  void _load() {
    try {
      _questions = asList(jsonDecode(_prefs.getString(_qKey) ?? '[]'), ForumQuestion.fromJson);
      _replies = asList(jsonDecode(_prefs.getString(_rKey) ?? '[]'), ForumReply.fromJson);
    } catch (_) {}
  }

  Future<void> _save() async {
    await _prefs.setString(_qKey, jsonEncode(_questions.map((q) => q.toJson()).toList()));
    await _prefs.setString(_rKey, jsonEncode(_replies.map((r) => r.toJson()).toList()));
    notifyListeners();
  }

  String get _now => DateTime.now().toUtc().toIso8601String();

  // --- Lecture ---------------------------------------------------------------

  List<QuestionSummary> list() {
    final out = _questions
        .map((q) => QuestionSummary(q, _replies.where((r) => r.questionId == q.id).toList()))
        .toList()
      ..sort((a, b) => b.question.createdAt.compareTo(a.question.createdAt));
    return out;
  }

  ForumQuestion? question(String id) {
    for (final q in _questions) {
      if (q.id == id) return q;
    }
    return null;
  }

  /// Fil : la réponse de l'IA d'abord, puis les autres par date.
  List<ForumReply> replies(String questionId) => _replies
      .where((r) => r.questionId == questionId)
      .toList()
    ..sort((a, b) {
      final ai = (b.isAi ? 1 : 0) - (a.isAi ? 1 : 0);
      return ai != 0 ? ai : a.createdAt.compareTo(b.createdAt);
    });

  // --- Questions -------------------------------------------------------------

  Future<ForumQuestion> createQuestion(AppUser u,
      {required String title, required String content, String? photo, String? category}) async {
    if (!canAskQuestion(u)) {
      throw ForumException('Seuls les patients peuvent poser une question.');
    }
    _assertValid([validateTitle(title), validateContent(content), validatePhoto(photo)]);
    final t = _now;
    final q = ForumQuestion(
      id: _uuid.v4(),
      authorId: u.id,
      authorName: u.name,
      authorRole: u.role.code,
      title: cleanText(title),
      content: cleanText(content),
      photo: (photo == null || photo.isEmpty) ? null : photo,
      aiAnalysis: (photo == null || photo.isEmpty) ? null : 'pending',
      category: forumCategories.contains(category) ? category : null,
      createdAt: t,
      updatedAt: t,
    );
    _questions.add(q);
    await _save();
    // Photo jointe : l'IA répond automatiquement, sa réponse est épinglée en tête du fil.
    if (q.aiAnalysis == 'pending') _autoAnalyze(u, q.id);
    return q;
  }

  /// [photo] : null = inchangée, '' = retirée, sinon nouvelle photo.
  Future<ForumQuestion> updateQuestion(AppUser u, String id,
      {required String title, required String content, String? photo, String? category}) async {
    final q = question(id);
    if (q == null) throw ForumException('Question introuvable.');
    if (!canEditQuestion(q, u)) {
      throw ForumException(q.isClosed
          ? 'Cette question est clôturée et ne peut plus être modifiée.'
          : 'Vous ne pouvez modifier que vos propres questions.');
    }
    _assertValid([validateTitle(title), validateContent(content), validatePhoto(photo)]);
    q.title = cleanText(title);
    q.content = cleanText(content);
    q.category = forumCategories.contains(category) ? category : null;
    q.updatedAt = _now;
    if (photo != null) {
      final next = photo.isEmpty ? null : photo;
      if (next != q.photo) {
        // La réponse de l'IA ne correspond plus à la photo.
        _replies.removeWhere((r) => r.questionId == id && r.isAi);
        q.photo = next;
        q.aiAnalysis = next == null ? null : 'pending';
      }
    }
    await _save();
    if (q.aiAnalysis == 'pending') _autoAnalyze(u, q.id);
    return q;
  }

  Future<void> deleteQuestion(AppUser u, String id) async {
    final q = question(id);
    if (q == null) throw ForumException('Question introuvable.');
    if (!canDeleteQuestion(q, u)) {
      throw ForumException('Vous ne pouvez pas supprimer cette question.');
    }
    _questions.removeWhere((x) => x.id == id);
    _replies.removeWhere((r) => r.questionId == id);
    await _save();
  }

  // --- Réponses --------------------------------------------------------------

  Future<ForumReply> reply(AppUser u, String questionId, String content) async {
    _assertValid([validateReply(content)]);
    final q = question(questionId);
    if (q == null) throw ForumException('Question introuvable.');
    final existing = replies(questionId);
    if (!canReply(q, existing)) {
      throw ForumException(
          'Cette question est clôturée suite à la réponse d\'un médecin. Aucune autre réponse ne peut être ajoutée.');
    }
    final t = _now;
    final r = ForumReply(
      id: _uuid.v4(),
      questionId: questionId,
      authorId: u.id,
      authorName: u.name,
      authorRole: u.role.code,
      content: cleanText(content),
      createdAt: t,
      updatedAt: t,
    );
    _replies.add(r);
    if (u.role == Role.doctor) {
      q
        ..isClosed = true
        ..closedAt = t
        ..closedBy = u.name
        ..updatedAt = t;
    }
    await _save();
    return r;
  }

  Future<void> updateReply(AppUser u, String id, String content) async {
    final r = _replies.where((x) => x.id == id).firstOrNull;
    if (r == null) throw ForumException('Réponse introuvable.');
    if (!canEditReply(r, u)) {
      throw ForumException('Vous ne pouvez modifier que vos propres réponses.');
    }
    _assertValid([validateReply(content)]);
    r
      ..content = cleanText(content)
      ..updatedAt = _now;
    await _save();
  }

  Future<void> deleteReply(AppUser u, String id) async {
    final r = _replies.where((x) => x.id == id).firstOrNull;
    if (r == null) throw ForumException('Réponse introuvable.');
    if (!canDeleteReply(r, u)) {
      throw ForumException('Vous ne pouvez pas supprimer cette réponse.');
    }
    _replies.removeWhere((x) => x.id == id);
    await _save();
  }

  /// Un médecin confirme (ou retire sa confirmation de) la réponse de l'IA.
  Future<void> toggleAiValidation(AppUser u, String replyId) async {
    if (u.role != Role.doctor) {
      throw ForumException('Seul un médecin peut valider la réponse de l\'IA.');
    }
    final r = _replies.where((x) => x.id == replyId && x.isAi).firstOrNull;
    if (r == null) throw ForumException('Réponse introuvable.');
    r.validatedBy = r.validatedBy == null ? u.name : null;
    await _save();
  }

  // --- Analyse de la photo par l'IA ------------------------------------------

  /// Lance l'analyse en arrière-plan (sans bloquer l'écran) ; les erreurs sont
  /// conservées dans [aiError] et affichées dans le fil.
  void _autoAnalyze(AppUser u, String questionId) {
    unawaited(analyzePhoto(u, questionId).catchError((_) {}));
  }

  /// Relance l'analyse d'une question restée « pending » (ex. coupure réseau).
  void resumePendingAnalysis(AppUser u, String questionId) {
    final q = question(questionId);
    if (q != null && q.aiAnalysis == 'pending' && canRequestAiAnalysis(q, u)) {
      _autoAnalyze(u, questionId);
    }
  }

  /// Envoie la photo au serveur et enregistre le résultat comme réponse de l'IA,
  /// épinglée en tête du fil de discussion.
  Future<void> analyzePhoto(AppUser u, String questionId) async {
    final q = question(questionId);
    if (q == null) throw ForumException('Question introuvable.');
    if (!canRequestAiAnalysis(q, u)) {
      throw ForumException('Seul l\'auteur de la question peut demander l\'analyse de sa photo.');
    }
    if (_analyzing.contains(questionId)) return; // déjà en cours
    _analyzing.add(questionId);
    _aiErrors.remove(questionId);
    notifyListeners();
    try {
      final text = await _api.analyzePhoto(
        title: q.title,
        content: q.content,
        photoDataUrl: q.photo!,
      );
      final clean = cleanText(text);
      if (clean.isEmpty) throw ForumException('L\'analyse de l\'IA est vide.');
      if (question(questionId) == null) return; // question supprimée entre-temps
      _replies.removeWhere((r) => r.questionId == questionId && r.isAi);
      final t = _now;
      _replies.add(ForumReply(
        id: _uuid.v4(),
        questionId: questionId,
        authorId: aiAuthorId,
        authorName: aiAuthorName,
        authorRole: 'AI',
        content: clean.length > ForumLimits.aiReplyMax
            ? clean.substring(0, ForumLimits.aiReplyMax)
            : clean,
        createdAt: t,
        updatedAt: t,
      ));
      q.aiAnalysis = 'done';
      await _save();
    } on ApiException catch (e) {
      q.aiAnalysis = 'failed';
      _aiErrors[questionId] = e.message;
      await _save();
      throw ForumException(e.message);
    } on ForumException catch (e) {
      q.aiAnalysis = 'failed';
      _aiErrors[questionId] = e.message;
      await _save();
      rethrow;
    } finally {
      _analyzing.remove(questionId);
      notifyListeners();
    }
  }

  void _assertValid(List<String?> errors) {
    final e = errors.whereType<String>().toList();
    if (e.isNotEmpty) throw ForumException(e.join('\n'));
  }
}
