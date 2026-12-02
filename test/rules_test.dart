import 'package:flutter_test/flutter_test.dart';
import 'package:rdv_sante/models/feedback.dart';
import 'package:rdv_sante/models/forum.dart';
import 'package:rdv_sante/models/user.dart';
import 'package:rdv_sante/services/auth_provider.dart';

FeedbackItem fb({String type = FbType.complaint, String status = FbStatus.open}) => FeedbackItem(
      id: 'f1',
      userId: 'p1',
      userName: 'Patient',
      doctorId: 'd1',
      doctorName: 'Dr X',
      appointmentId: 'a1',
      type: type,
      content: 'Un contenu assez long',
      status: status,
      createdAt: '2026-01-01T00:00:00Z',
      updatedAt: '2026-01-01T00:00:00Z',
    );

void main() {
  group('feedbacks', () {
    test('validation', () {
      expect(validateFeedback(type: FbType.review, content: 'court', appointmentId: 'a'), hasLength(2));
      expect(
        validateFeedback(type: FbType.review, content: 'Très bon médecin', rating: 5, appointmentId: 'a'),
        isEmpty,
      );
      expect(
        validateFeedback(type: FbType.complaint, content: 'Attente trop longue', appointmentId: 'a'),
        contains('Le sujet est obligatoire pour une réclamation.'),
      );
    });

    test('droits : seul l\'auteur modifie, seul le médecin concerné répond', () {
      final c = fb();
      expect(c.canEdit('p1', Role.patient), isTrue);
      expect(c.canEdit('p2', Role.patient), isFalse);
      expect(c.canEdit('d1', Role.doctor), isFalse);
      expect(c.canRespond('d1', Role.doctor), isTrue);
      expect(c.canRespond('d2', Role.doctor), isFalse);
      expect(fb(status: FbStatus.inProgress).canEdit('p1', Role.patient), isFalse);
      expect(fb(type: FbType.review, status: FbStatus.closed).canEdit('p1', Role.patient), isTrue);
    });

    test('transitions de statut', () {
      expect(FbStatus.next[FbStatus.open], FbStatus.inProgress);
      expect(FbStatus.next[FbStatus.closed], isNull);
    });
  });

  group('forum', () {
    ForumReply reply(String role) => ForumReply(
          id: 'r', questionId: 'q', authorId: 'u', authorName: 'N',
          authorRole: role, content: 'x', createdAt: '', updatedAt: '',
        );
    final q = ForumQuestion(
      id: 'q', authorId: 'p1', authorName: 'P', authorRole: 'PATIENT',
      title: 'Titre', content: 'Contenu', createdAt: '', updatedAt: '',
    );

    test('une réponse de médecin clôture la question', () {
      expect(isQuestionClosed(q, [reply('PATIENT')]), isFalse);
      expect(isQuestionClosed(q, [reply('PATIENT'), reply('DOCTOR')]), isTrue);
      expect(canReply(q, [reply('DOCTOR')]), isFalse);
    });

    test('validation', () {
      expect(validateTitle('abc'), isNotNull);
      expect(validateTitle('Un titre correct'), isNull);
      expect(validateContent('court'), isNotNull);
      expect(validateReply('   '), isNotNull);
      expect(validatePhoto('data:text/html;base64,AAAA'), isNotNull);
      expect(validatePhoto('data:image/png;base64,AAAA'), isNull);
      expect(validatePhoto(null), isNull);
    });

    test('cleanText retire les caractères de contrôle', () {
      expect(cleanText('  a\u0000b\n '), 'ab');
    });
  });

  test('force du mot de passe', () {
    expect(passwordError('court'), isNotNull);
    expect(passwordError('motdepasse1'), isNotNull); // pas de majuscule
    expect(passwordError('MotDePasse'), isNotNull); // pas de chiffre
    expect(passwordError('MotDePasse1'), isNull);
  });
}
