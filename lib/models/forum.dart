import '../core/json_util.dart';
import 'user.dart';

/// Forum patients — port de lib/forum/*. Comme dans l'application d'origine,
/// les données du forum sont stockées localement (appareil) ; seule l'analyse
/// de photo par l'IA passe par le serveur.

class ForumLimits {
  static const titleMin = 5, titleMax = 150;
  static const contentMin = 10, contentMax = 5000;
  static const replyMin = 1, replyMax = 2000;
  static const aiReplyMax = 4000;
  static const photoMaxChars = 2000000;
}

/// Catégories proposées à l'auteur d'une question (filtrables dans la liste).
const forumCategories = <String>[
  'Dermatologie',
  'Cardiologie',
  'Pédiatrie',
  'Dentaire',
  'Ophtalmologie',
  'Traumatologie',
  'Autre',
];

/// Niveau d'urgence déduit du texte de l'IA (mots-clés d'alerte).
bool aiMentionsEmergency(String text) =>
    RegExp(r'samu|urgences?\b|\b190\b|imm[ée]diatement', caseSensitive: false).hasMatch(text);

const aiAuthorId = 'assistant-ia';
const aiAuthorName = 'Assistant IA';

/// Retire les caractères de contrôle invisibles et les espaces en bord.
String cleanText(String v) => v
    .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'), '')
    .trim();

class ForumQuestion {
  ForumQuestion({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorRole,
    required this.title,
    required this.content,
    this.photo,
    this.aiAnalysis,
    this.category,
    required this.createdAt,
    required this.updatedAt,
    this.isClosed = false,
    this.closedAt,
    this.closedBy,
  });

  final String id, authorId, authorName;
  final String authorRole; // PATIENT | DOCTOR
  String title, content;
  String? photo; // data URL
  String? aiAnalysis; // pending | failed | done
  String? category;
  final String createdAt;
  String updatedAt;
  bool isClosed;
  String? closedAt, closedBy;

  factory ForumQuestion.fromJson(Map<String, dynamic> j) => ForumQuestion(
        id: asStr(j['id']),
        authorId: asStr(j['author_id']),
        authorName: asStr(j['author_name']),
        authorRole: asStr(j['author_role'], 'PATIENT'),
        title: asStr(j['title']),
        content: asStr(j['content']),
        photo: j['photo'] == null ? null : asStr(j['photo']),
        aiAnalysis: j['ai_analysis'] == null ? null : asStr(j['ai_analysis']),
        category: j['category'] == null ? null : asStr(j['category']),
        createdAt: asStr(j['created_at']),
        updatedAt: asStr(j['updated_at']),
        isClosed: asBool(j['isClosed']),
        closedAt: j['closedAt'] == null ? null : asStr(j['closedAt']),
        closedBy: j['closedBy'] == null ? null : asStr(j['closedBy']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'author_id': authorId,
        'author_name': authorName,
        'author_role': authorRole,
        'title': title,
        'content': content,
        'photo': photo,
        'ai_analysis': aiAnalysis,
        'category': category,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'isClosed': isClosed,
        'closedAt': closedAt,
        'closedBy': closedBy,
      };
}

class ForumReply {
  ForumReply({
    required this.id,
    required this.questionId,
    required this.authorId,
    required this.authorName,
    required this.authorRole,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.validatedBy,
  });

  final String id, questionId, authorId, authorName;
  final String authorRole; // PATIENT | DOCTOR | AI
  String content;
  final String createdAt;
  String updatedAt;
  /// Nom du médecin qui a confirmé la réponse de l'IA (null = non validée).
  String? validatedBy;

  bool get isAi => authorRole == 'AI';
  bool get isDoctor => authorRole == 'DOCTOR';

  factory ForumReply.fromJson(Map<String, dynamic> j) => ForumReply(
        id: asStr(j['id']),
        questionId: asStr(j['question_id']),
        authorId: asStr(j['author_id']),
        authorName: asStr(j['author_name']),
        authorRole: asStr(j['author_role'], 'PATIENT'),
        content: asStr(j['content']),
        createdAt: asStr(j['created_at']),
        updatedAt: asStr(j['updated_at']),
        validatedBy: j['validated_by'] == null ? null : asStr(j['validated_by']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'question_id': questionId,
        'author_id': authorId,
        'author_name': authorName,
        'author_role': authorRole,
        'content': content,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'validated_by': validatedBy,
      };
}

// --- Validation -----------------------------------------------------------

String? validateTitle(String raw) {
  final t = cleanText(raw);
  if (t.isEmpty) return 'Le titre est obligatoire.';
  if (t.length < ForumLimits.titleMin) {
    return 'Le titre doit contenir au moins ${ForumLimits.titleMin} caractères.';
  }
  if (t.length > ForumLimits.titleMax) {
    return 'Le titre ne doit pas dépasser ${ForumLimits.titleMax} caractères.';
  }
  return null;
}

String? validateContent(String raw) {
  final t = cleanText(raw);
  if (t.isEmpty) return 'La question est obligatoire.';
  if (t.length < ForumLimits.contentMin) {
    return 'La question doit contenir au moins ${ForumLimits.contentMin} caractères.';
  }
  if (t.length > ForumLimits.contentMax) {
    return 'La question ne doit pas dépasser ${ForumLimits.contentMax} caractères.';
  }
  return null;
}

String? validatePhoto(String? v) {
  if (v == null || v.isEmpty) return null;
  if (!RegExp(r'^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/]+=*$').hasMatch(v)) {
    return 'La photo doit être une image JPEG, PNG ou WebP.';
  }
  if (v.length > ForumLimits.photoMaxChars) return 'La photo est trop volumineuse.';
  return null;
}

String? validateReply(String raw) {
  final t = cleanText(raw);
  if (t.length < ForumLimits.replyMin) return 'La réponse ne peut pas être vide.';
  if (t.length > ForumLimits.replyMax) {
    return 'La réponse ne doit pas dépasser ${ForumLimits.replyMax} caractères.';
  }
  return null;
}

// --- Permissions ----------------------------------------------------------
// Les patients posent les questions ; patients et médecins répondent. Dès
// qu'un médecin répond, la question est clôturée : plus personne ne répond.

bool canAskQuestion(AppUser u) => u.role == Role.patient;

bool isQuestionClosed(ForumQuestion q, List<ForumReply> replies) =>
    q.isClosed || replies.any((r) => r.isDoctor);

bool canReply(ForumQuestion q, List<ForumReply> replies) =>
    !isQuestionClosed(q, replies);

bool canEditQuestion(ForumQuestion q, AppUser u) =>
    q.authorId == u.id && !q.isClosed;

bool canDeleteQuestion(ForumQuestion q, AppUser u) =>
    q.authorId == u.id || u.role == Role.doctor;

bool canEditReply(ForumReply r, AppUser u) => !r.isAi && r.authorId == u.id;

bool canDeleteReply(ForumReply r, AppUser u) =>
    r.authorId == u.id || u.role == Role.doctor;

bool canRequestAiAnalysis(ForumQuestion q, AppUser u) =>
    q.photo != null && q.authorId == u.id;
