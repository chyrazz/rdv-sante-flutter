import '../core/json_util.dart';
import 'user.dart';

/// Règles partagées (port de lib/feedbacks/rules.ts) : le serveur fait foi,
/// ici elles ne servent qu'à l'affichage.

class FbType {
  static const review = 'REVIEW';
  static const complaint = 'COMPLAINT';
}

class FbStatus {
  static const open = 'OPEN';
  static const inProgress = 'IN_PROGRESS';
  static const resolved = 'RESOLVED';
  static const closed = 'CLOSED';

  static const next = {
    open: inProgress,
    inProgress: resolved,
    resolved: closed,
  };

  static String label(String s) => switch (s) {
        open => 'Ouverte',
        inProgress => 'En cours',
        resolved => 'Résolue',
        closed => 'Clôturée',
        _ => s,
      };
}

class FeedbackItem {
  FeedbackItem({
    required this.id,
    required this.userId,
    required this.userName,
    required this.doctorId,
    required this.doctorName,
    required this.appointmentId,
    required this.type,
    this.rating,
    this.subject,
    required this.content,
    this.response,
    this.status = FbStatus.open,
    required this.createdAt,
    required this.updatedAt,
    this.pending = false,
  });

  final String id; // UUID client = clientId en base
  final String userId, userName, doctorId, doctorName, appointmentId, type;
  int? rating;
  String? subject;
  String content;
  String? response;
  String status;
  final String createdAt;
  String updatedAt;

  /// true = modification pas encore envoyée au serveur.
  bool pending;

  bool get isReview => type == FbType.review;

  factory FeedbackItem.fromJson(Map<String, dynamic> j) => FeedbackItem(
        id: asStr(j['id']),
        userId: asStr(j['user_id']),
        userName: asStr(j['user_name']),
        doctorId: asStr(j['doctor_id']),
        doctorName: asStr(j['doctor_name']),
        appointmentId: asStr(j['appointment_id']),
        type: asStr(j['type'], FbType.review),
        rating: j['rating'] == null ? null : asInt(j['rating']),
        subject: j['subject'] == null ? null : asStr(j['subject']),
        content: asStr(j['content']),
        response: j['response'] == null ? null : asStr(j['response']),
        status: asStr(j['status'], FbStatus.open),
        createdAt: asStr(j['created_at']),
        updatedAt: asStr(j['updated_at']),
        pending: asStr(j['syncStatus']) == 'pending',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'user_name': userName,
        'doctor_id': doctorId,
        'doctor_name': doctorName,
        'appointment_id': appointmentId,
        'type': type,
        'rating': rating,
        'subject': subject,
        'content': content,
        'response': response,
        'status': status,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'syncStatus': pending ? 'pending' : 'synced',
      };

  // --- Règles ---------------------------------------------------------------

  bool canView(String uid, Role role) =>
      role == Role.doctor ? doctorId == uid : userId == uid;

  bool canEdit(String uid, Role role) {
    if (role != Role.patient || userId != uid) return false;
    return isReview || status == FbStatus.open;
  }

  bool canDelete(String uid, Role role) => canEdit(uid, role);

  bool canRespond(String uid, Role role) =>
      role == Role.doctor && doctorId == uid;

  bool canManageStatus(String uid, Role role) =>
      !isReview && canRespond(uid, role);
}

/// Validation d'un nouveau feedback ; renvoie la liste des erreurs.
List<String> validateFeedback({
  required String type,
  required String content,
  int? rating,
  String? subject,
  String? appointmentId,
}) {
  final errors = <String>[];
  if (content.trim().length < 10) {
    errors.add('Le contenu doit contenir au moins 10 caractères.');
  }
  if (type == FbType.review && (rating == null || rating < 1 || rating > 5)) {
    errors.add('La note doit être comprise entre 1 et 5.');
  }
  if (type == FbType.complaint && (subject == null || subject.trim().isEmpty)) {
    errors.add('Le sujet est obligatoire pour une réclamation.');
  }
  if (appointmentId == null || appointmentId.isEmpty) {
    errors.add('Choisissez un rendez-vous.');
  }
  return errors;
}
