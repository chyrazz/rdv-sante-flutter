import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/forum.dart';
import '../models/user.dart';
import '../services/forum_store.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

Uint8List? _photoBytes(String? dataUrl) {
  if (dataUrl == null) return null;
  final i = dataUrl.indexOf(',');
  if (i < 0) return null;
  try {
    return base64Decode(dataUrl.substring(i + 1));
  } catch (_) {
    return null;
  }
}

class _AuthorBadge extends StatelessWidget {
  const _AuthorBadge(this.role);
  final String role;
  @override
  Widget build(BuildContext context) => switch (role) {
        'DOCTOR' => StatusChip('Médecin', color: AppColors.teal),
        'AI' => StatusChip('IA', color: AppColors.ai),
        _ => const SizedBox.shrink(),
      };
}

// ============================================================================
// Liste des questions
// ============================================================================

class ForumListScreen extends StatefulWidget {
  const ForumListScreen({super.key, required this.user});
  final AppUser user;
  @override
  State<ForumListScreen> createState() => _ForumListScreenState();
}

class _ForumListScreenState extends State<ForumListScreen> {
  String _q = '';
  String _filter = 'ALL'; // ALL | OPEN | CLOSED | MINE
  String? _category; // null = toutes
  String _sort = 'RECENT'; // RECENT | UNANSWERED | REPLIES

  /// Ouvre [builder] dans un panneau latéral à droite (écran large) ou une popup
  /// centrée (écran étroit) : la liste reste visible, plus de page plein écran.
  Future<void> _overlay(WidgetBuilder builder, {bool dismissible = true}) {
    final side = MediaQuery.of(context).size.width >= 900;
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: dismissible,
      barrierLabel: 'Fermer',
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (c, _, __) => side
          ? Align(
              alignment: Alignment.centerRight,
              child: Material(
                color: Colors.white,
                elevation: 16,
                child: SizedBox(width: 540, height: double.infinity, child: builder(c)),
              ),
            )
          : _PopupFrame(child: builder(c)),
      transitionBuilder: (c, anim, _, child) => side
          ? SlideTransition(
              position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                  .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
              child: child,
            )
          : FadeTransition(opacity: anim, child: child),
    );
  }

  Future<void> _popupQuestion(String id) => _overlay(
        (dctx) => ForumQuestionScreen(
          questionId: id,
          user: widget.user,
          onClose: () => Navigator.pop(dctx),
          onEdit: (qid) {
            Navigator.pop(dctx);
            _popupForm(qid);
          },
        ),
      );

  Future<void> _popupForm([String? editId]) => _overlay(
        (dctx) => ForumFormScreen(
          user: widget.user,
          questionId: editId,
          onCancel: () => Navigator.pop(dctx),
          onDone: (qid) {
            Navigator.pop(dctx);
            _popupQuestion(qid);
          },
        ),
        dismissible: false,
      );

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ForumStore>();
    final q = _q.toLowerCase();
    final list = store.list().where((s) {
      if (_filter == 'OPEN' && s.closed) return false;
      if (_filter == 'CLOSED' && !s.closed) return false;
      if (_filter == 'MINE' && s.question.authorId != widget.user.id) return false;
      if (_category != null && s.question.category != _category) return false;
      if (q.isEmpty) return true;
      return s.question.title.toLowerCase().contains(q) || s.question.content.toLowerCase().contains(q);
    }).toList();
    if (_sort == 'UNANSWERED') {
      list.sort((a, b) {
        final c = (a.replies.isEmpty ? 0 : 1) - (b.replies.isEmpty ? 0 : 1);
        return c != 0 ? c : b.question.createdAt.compareTo(a.question.createdAt);
      });
    } else if (_sort == 'REPLIES') {
      list.sort((a, b) => b.replies.length.compareTo(a.replies.length));
    }

    return Scaffold(
      floatingActionButton: canAskQuestion(widget.user)
          ? FloatingActionButton.extended(
              onPressed: () => _popupForm(),
              icon: const Icon(Icons.add),
              label: const Text('Question'),
            )
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            decoration: const InputDecoration(hintText: 'Rechercher une question', prefixIcon: Icon(Icons.search), isDense: true),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                value: _category,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Catégorie', isDense: true),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Toutes les catégories')),
                  for (final c in forumCategories) DropdownMenuItem<String?>(value: c, child: Text(c)),
                ],
                onChanged: (v) => setState(() => _category = v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _sort,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Trier par', isDense: true),
                items: const [
                  DropdownMenuItem(value: 'RECENT', child: Text('Plus récentes')),
                  DropdownMenuItem(value: 'UNANSWERED', child: Text('Sans réponse d\'abord')),
                  DropdownMenuItem(value: 'REPLIES', child: Text('Plus de réponses')),
                ],
                onChanged: (v) => setState(() => _sort = v ?? 'RECENT'),
              ),
            ),
          ]),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final e in {'ALL': 'Toutes', 'OPEN': 'Ouvertes', 'CLOSED': 'Clôturées', 'MINE': 'Mes questions'}.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: ChoiceChip(label: Text(e.value), selected: _filter == e.key, onSelected: (_) => setState(() => _filter = e.key)),
                ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(icon: Icons.forum_outlined, text: 'Aucune question pour le moment.')
              : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 90), children: [
                  for (final s in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _popupQuestion(s.question.id),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text(s.question.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
                                if (s.replies.any((r) => r.isAi)) ...[
                                  const Icon(Icons.push_pin, size: 16, color: AppColors.ai),
                                  const SizedBox(width: 4),
                                ],
                                if (s.question.photo != null) const Icon(Icons.photo, size: 18),
                                const SizedBox(width: 6),
                                StatusChip(s.closed ? 'Clôturée' : 'Ouverte', color: s.closed ? AppColors.subtle : AppColors.green),
                              ]),
                              const SizedBox(height: 4),
                              Text(s.question.content, maxLines: 2, overflow: TextOverflow.ellipsis),
                              if (s.question.category != null || s.replies.any((r) => r.isAi && r.validatedBy != null)) ...[
                                const SizedBox(height: 6),
                                Wrap(spacing: 6, runSpacing: 4, children: [
                                  if (s.question.category != null)
                                    StatusChip(s.question.category!, color: AppColors.muted),
                                  if (s.replies.any((r) => r.isAi && r.validatedBy != null))
                                    StatusChip('IA validée', color: AppColors.green),
                                ]),
                              ],
                              const SizedBox(height: 6),
                              Row(children: [
                                Text('${s.question.authorName} · ${formatShortDate(s.question.createdAt)}', style: Theme.of(context).textTheme.bodySmall),
                                const Spacer(),
                                const Icon(Icons.chat_bubble_outline, size: 14),
                                const SizedBox(width: 4),
                                Text('${s.replies.length}'),
                                if (s.hasDoctorReply) ...[const SizedBox(width: 6), StatusChip('Réponse médecin', color: AppColors.teal)],
                              ]),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}

// ============================================================================
// Fil de discussion
// ============================================================================

class ForumQuestionScreen extends StatefulWidget {
  const ForumQuestionScreen({super.key, required this.questionId, required this.user, this.onClose, this.onEdit});
  final String questionId;
  final AppUser user;
  /// Si fournis, l'écran est affiché dans le panneau latéral (pas en plein écran).
  final VoidCallback? onClose;
  final void Function(String id)? onEdit;
  @override
  State<ForumQuestionScreen> createState() => _ForumQuestionScreenState();
}

class _ForumQuestionScreenState extends State<ForumQuestionScreen> {
  final _reply = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Photo pas encore analysée (ex. coupure réseau juste après la publication) : on relance l'IA.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ForumStore>().resumePendingAnalysis(widget.user, widget.questionId);
    });
  }

  Future<void> _run(Future<void> Function() job, {String? ok}) async {
    setState(() => _busy = true);
    try {
      await job();
      if (mounted && ok != null) showSnack(context, ok);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ForumStore>();
    final q = store.question(widget.questionId);
    final u = widget.user;
    if (q == null) {
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: widget.onClose == null,
          leading: widget.onClose == null ? null : IconButton(icon: const Icon(Icons.close), onPressed: widget.onClose),
        ),
        body: const EmptyState(icon: Icons.search_off, text: 'Question introuvable.'),
      );
    }
    final replies = store.replies(q.id);
    final closed = isQuestionClosed(q, replies);
    final bytes = _photoBytes(q.photo);
    // La réponse de l'IA est épinglée en tête ; les autres réponses suivent.
    final aiReply = replies.where((r) => r.isAi).firstOrNull;
    final others = replies.where((r) => !r.isAi).toList();
    final analyzing = store.isAnalyzing(q.id);
    final canAnalyze = canRequestAiAnalysis(q, u);
    final showAiBox = aiReply != null ||
        (q.photo != null && canAnalyze && (analyzing || q.aiAnalysis == 'failed' || q.aiAnalysis == 'pending'));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Question'),
        automaticallyImplyLeading: widget.onClose == null,
        leading: widget.onClose == null ? null : IconButton(icon: const Icon(Icons.close), onPressed: widget.onClose),
        actions: [
          if (canEditQuestion(q, u))
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => widget.onEdit != null
                  ? widget.onEdit!(q.id)
                  : Navigator.push(context, MaterialPageRoute(builder: (_) => ForumFormScreen(user: u, questionId: q.id))),
            ),
          if (canDeleteQuestion(q, u))
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Supprimer', 'Supprimer cette question et ses réponses ?', action: 'Supprimer', danger: true)) return;
                await _run(() => store.deleteQuestion(u, q.id));
                if (!mounted) return;
                if (widget.onClose != null) {
                  widget.onClose!();
                } else {
                  Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(q.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Row(children: [
              Text('${q.authorName} · ${formatDateTimeFr(q.createdAt)}', style: Theme.of(context).textTheme.bodySmall),
              const Spacer(),
              StatusChip(closed ? 'Clôturée' : 'Ouverte', color: closed ? AppColors.subtle : AppColors.green),
            ]),
            if (q.category != null) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: StatusChip(q.category!, color: AppColors.muted)),
            ],
            const SizedBox(height: 12),
            Text(q.content),
            if (bytes != null) ...[
              const SizedBox(height: 12),
              ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(bytes, fit: BoxFit.cover)),
            ],
            if (closed && q.closedBy != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Clôturée suite à la réponse de ${q.closedBy}.', style: const TextStyle(fontStyle: FontStyle.italic)),
              ),
            if (showAiBox)
              _PinnedAiCard(
                reply: aiReply,
                analyzing: analyzing || (aiReply == null && q.aiAnalysis == 'pending'),
                error: store.aiError(q.id),
                canRetry: canAnalyze && !analyzing,
                onRetry: () => _run(() => store.analyzePhoto(u, q.id)),
                canValidate: u.isDoctor && aiReply != null,
                onValidate: aiReply == null ? null : () => _run(() => store.toggleAiValidation(u, aiReply.id)),
                onDelete: (aiReply != null && canDeleteReply(aiReply, u))
                    ? () async {
                        if (await confirm(context, 'Supprimer', 'Supprimer la réponse de l\'IA ?',
                            action: 'Supprimer', danger: true)) {
                          _run(() => store.deleteReply(u, aiReply.id));
                        }
                      }
                    : null,
              ),
            SectionTitle('Réponses (${others.length})'),
            if (others.isEmpty) const Text('Aucune réponse pour le moment.'),
            for (final r in others)
              AppCard(
                margin: const EdgeInsets.only(bottom: 8),
                color: r.isDoctor ? Colors.teal.withValues(alpha: 0.08) : null,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(r.authorName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      _AuthorBadge(r.authorRole),
                      const Spacer(),
                      Text(formatDateTimeFr(r.createdAt), style: Theme.of(context).textTheme.bodySmall),
                    ]),
                    const SizedBox(height: 6),
                    SelectableText(r.content),
                    if (canEditReply(r, u) || canDeleteReply(r, u))
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        if (canEditReply(r, u))
                          TextButton(
                            onPressed: () async {
                              final text = await promptText(context, 'Modifier la réponse', initial: r.content, maxLength: ForumLimits.replyMax);
                              if (text != null) _run(() => store.updateReply(u, r.id, text));
                            },
                            child: const Text('Modifier'),
                          ),
                        if (canDeleteReply(r, u))
                          TextButton(
                            onPressed: () async {
                              if (await confirm(context, 'Supprimer', 'Supprimer cette réponse ?', action: 'Supprimer', danger: true)) {
                                _run(() => store.deleteReply(u, r.id));
                              }
                            },
                            child: const Text('Supprimer'),
                          ),
                      ]),
                  ]),
                ),
              ),
          ]),
        ),
        if (!closed)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _reply,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: u.isDoctor ? 'Votre réponse (clôture la question)' : 'Votre réponse…',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton.filled(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (u.isDoctor &&
                              !await confirm(context, 'Répondre', 'Votre réponse clôturera la question : plus personne ne pourra répondre ensuite.')) {
                            return;
                          }
                          await _run(() async {
                            await store.reply(u, q.id, _reply.text);
                            _reply.clear();
                          });
                        },
                  icon: const Icon(Icons.send),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ============================================================================
// Formulaire question (patient)
// ============================================================================

class ForumFormScreen extends StatefulWidget {
  const ForumFormScreen({super.key, required this.user, this.questionId, this.onDone, this.onCancel});
  final AppUser user;
  final String? questionId;
  /// Si fournis, le formulaire est affiché dans le panneau latéral.
  final void Function(String questionId)? onDone;
  final VoidCallback? onCancel;
  @override
  State<ForumFormScreen> createState() => _ForumFormScreenState();
}

class _ForumFormScreenState extends State<ForumFormScreen> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  String? _photo; // data URL courante
  String? _category;
  bool _photoChanged = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.questionId != null) {
      final q = context.read<ForumStore>().question(widget.questionId!);
      if (q != null) {
        _title.text = q.title;
        _content.text = q.content;
        _photo = q.photo;
        _category = q.category;
      }
    }
  }

  Future<void> _pick() async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 80);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final name = file.name.toLowerCase();
      final mime = name.endsWith('.png') ? 'image/png' : (name.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      final url = 'data:$mime;base64,${base64Encode(bytes)}';
      final err = validatePhoto(url);
      if (err != null) {
        if (mounted) showSnack(context, err, error: true);
        return;
      }
      setState(() {
        _photo = url;
        _photoChanged = true;
      });
    } catch (e) {
      if (mounted) showSnack(context, 'Impossible de charger la photo.', error: true);
    }
  }

  Future<void> _save() async {
    final store = context.read<ForumStore>();
    setState(() => _busy = true);
    try {
      if (widget.questionId == null) {
        final q = await store.createQuestion(widget.user, title: _title.text, content: _content.text, photo: _photo, category: _category);
        if (!mounted) return;
        if (widget.onDone != null) {
          widget.onDone!(q.id);
        } else {
          Navigator.pushReplacement(context, MaterialPageRoute(
            builder: (_) => ForumQuestionScreen(questionId: q.id, user: widget.user),
          ));
        }
      } else {
        await store.updateQuestion(widget.user, widget.questionId!,
            title: _title.text, content: _content.text, photo: _photoChanged ? (_photo ?? '') : null, category: _category);
        if (!mounted) return;
        if (widget.onDone != null) {
          widget.onDone!(widget.questionId!);
        } else {
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _photoBytes(_photo);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.questionId == null ? 'Poser une question' : 'Modifier la question'),
        automaticallyImplyLeading: widget.onCancel == null,
        leading: widget.onCancel == null ? null : IconButton(icon: const Icon(Icons.close), onPressed: widget.onCancel),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _title,
          maxLength: ForumLimits.titleMax,
          decoration: const InputDecoration(labelText: 'Titre'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _content,
          maxLines: 6,
          maxLength: ForumLimits.contentMax,
          decoration: const InputDecoration(labelText: 'Votre question'),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          value: _category,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Catégorie (facultatif)'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Aucune')),
            for (final c in forumCategories) DropdownMenuItem<String?>(value: c, child: Text(c)),
          ],
          onChanged: (v) => setState(() => _category = v),
        ),
        const SectionTitle('Photo (facultatif)'),
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.aiSoft,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.aiBorder),
          ),
          child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.auto_awesome, size: 18, color: AppColors.ai),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Ajoutez une photo : l\'IA l\'analyse automatiquement et sa réponse est épinglée en haut de la discussion.',
                style: TextStyle(fontSize: 13, color: AppColors.ink),
              ),
            ),
          ]),
        ),
        if (bytes != null)
          Stack(children: [
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(bytes, height: 200, width: double.infinity, fit: BoxFit.cover)),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton.filled(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  _photo = null;
                  _photoChanged = true;
                }),
              ),
            ),
          ])
        else
          OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.add_a_photo), label: const Text('Ajouter une photo')),
        const SizedBox(height: 16),
        BusyButton(busy: _busy, onPressed: _save, label: 'Publier', icon: Icons.send),
      ]),
    );
  }
}


// ============================================================================
// Réponse de l'IA épinglée
// ============================================================================

class _PinnedAiCard extends StatelessWidget {
  const _PinnedAiCard({
    required this.reply,
    required this.analyzing,
    required this.error,
    required this.canRetry,
    required this.onRetry,
    this.onDelete,
    this.canValidate = false,
    this.onValidate,
  });
  final ForumReply? reply;
  final bool analyzing;
  final String? error;
  final bool canRetry;
  final VoidCallback onRetry;
  final VoidCallback? onDelete;
  final bool canValidate;
  final VoidCallback? onValidate;

  @override
  Widget build(BuildContext context) {
    final r = reply;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.aiSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.aiBorder, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.push_pin, size: 18, color: AppColors.ai),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              'Réponse de l\'IA · épinglée',
              style: TextStyle(color: AppColors.ai, fontWeight: FontWeight.w800, fontSize: 14.5),
            ),
          ),
          if (r != null)
            Text(formatDateTimeFr(r.createdAt), style: Theme.of(context).textTheme.bodySmall),
        ]),
        const SizedBox(height: 10),
        if (analyzing)
          const Row(children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ai),
            ),
            SizedBox(width: 10),
            Expanded(child: Text('L\'IA analyse votre photo…')),
          ])
        else if (r != null) ...[
          if (aiMentionsEmergency(r.content))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFECDCA)),
              ),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber_rounded, size: 20, color: AppColors.danger),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Signes d\'alerte : en cas de doute ou d\'aggravation, appelez le SAMU (190) ou rendez-vous aux urgences.',
                    style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ]),
            ),
          SelectableText(r.content),
          if (r.validatedBy != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              const Icon(Icons.verified, size: 18, color: AppColors.green),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Analyse confirmée par ${r.validatedBy}',
                    style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ]),
          ],
          if (canValidate)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onValidate,
                icon: Icon(r.validatedBy == null ? Icons.verified_outlined : Icons.undo, size: 18),
                label: Text(r.validatedBy == null ? 'Confirmer cette analyse' : 'Retirer ma confirmation'),
              ),
            ),
          const SizedBox(height: 10),
          const Text(
            'Réponse générée automatiquement à titre indicatif : elle ne remplace pas l\'avis d\'un médecin.',
            style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: AppColors.muted),
          ),
          if (onDelete != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onDelete, child: const Text('Supprimer')),
            ),
        ] else ...[
          Text(
            error ?? 'L\'analyse n\'a pas pu être réalisée.',
            style: const TextStyle(color: AppColors.danger),
          ),
          if (canRetry) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Relancer l\'analyse'),
            ),
          ],
        ],
      ]),
    );
  }
}


/// Cadre de la fenêtre popup du forum (coins arrondis, taille bornée).
class _PopupFrame extends StatelessWidget {
  const _PopupFrame({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 640, maxHeight: size.height * 0.9, minHeight: size.height * 0.6),
        child: SizedBox(width: 640, height: size.height * 0.9, child: child),
      ),
    );
  }
}
