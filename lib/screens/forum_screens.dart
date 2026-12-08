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
        'AI' => StatusChip('IA', color: Colors.purple.shade700),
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

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ForumStore>();
    final q = _q.toLowerCase();
    final list = store.list().where((s) {
      if (_filter == 'OPEN' && s.closed) return false;
      if (_filter == 'CLOSED' && !s.closed) return false;
      if (_filter == 'MINE' && s.question.authorId != widget.user.id) return false;
      if (q.isEmpty) return true;
      return s.question.title.toLowerCase().contains(q) || s.question.content.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      floatingActionButton: canAskQuestion(widget.user)
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ForumFormScreen(user: widget.user))),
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
                          onTap: () => Navigator.push(context, MaterialPageRoute(
                            builder: (_) => ForumQuestionScreen(questionId: s.question.id, user: widget.user),
                          )),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text(s.question.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
                                if (s.question.photo != null) const Icon(Icons.photo, size: 18),
                                const SizedBox(width: 6),
                                StatusChip(s.closed ? 'Clôturée' : 'Ouverte', color: s.closed ? AppColors.subtle : AppColors.green),
                              ]),
                              const SizedBox(height: 4),
                              Text(s.question.content, maxLines: 2, overflow: TextOverflow.ellipsis),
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
  const ForumQuestionScreen({super.key, required this.questionId, required this.user});
  final String questionId;
  final AppUser user;
  @override
  State<ForumQuestionScreen> createState() => _ForumQuestionScreenState();
}

class _ForumQuestionScreenState extends State<ForumQuestionScreen> {
  final _reply = TextEditingController();
  bool _busy = false;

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
      return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.search_off, text: 'Question introuvable.'));
    }
    final replies = store.replies(q.id);
    final closed = isQuestionClosed(q, replies);
    final bytes = _photoBytes(q.photo);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Question'),
        actions: [
          if (canEditQuestion(q, u))
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ForumFormScreen(user: u, questionId: q.id))),
            ),
          if (canDeleteQuestion(q, u))
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Supprimer', 'Supprimer cette question et ses réponses ?', action: 'Supprimer', danger: true)) return;
                await _run(() => store.deleteQuestion(u, q.id));
                if (mounted) Navigator.pop(context);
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
            const SizedBox(height: 12),
            Text(q.content),
            if (bytes != null) ...[
              const SizedBox(height: 12),
              ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(bytes, fit: BoxFit.cover)),
              if (canRequestAiAnalysis(q, u)) ...[
                const SizedBox(height: 8),
                if (q.aiAnalysis == 'done')
                  const Text('Analyse de l\'IA ajoutée ci-dessous.', style: TextStyle(fontSize: 12))
                else
                  BusyButton(
                    busy: _busy,
                    icon: Icons.auto_awesome,
                    label: q.aiAnalysis == 'failed' ? 'Relancer l\'analyse IA' : 'Analyser la photo (IA)',
                    onPressed: () => _run(() => store.analyzePhoto(u, q.id), ok: 'Analyse ajoutée.'),
                  ),
              ],
            ],
            if (closed && q.closedBy != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Clôturée suite à la réponse de ${q.closedBy}.', style: const TextStyle(fontStyle: FontStyle.italic)),
              ),
            SectionTitle('Réponses (${replies.length})'),
            if (replies.isEmpty) const Text('Aucune réponse pour le moment.'),
            for (final r in replies)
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
  const ForumFormScreen({super.key, required this.user, this.questionId});
  final AppUser user;
  final String? questionId;
  @override
  State<ForumFormScreen> createState() => _ForumFormScreenState();
}

class _ForumFormScreenState extends State<ForumFormScreen> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  String? _photo; // data URL courante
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
        final q = await store.createQuestion(widget.user, title: _title.text, content: _content.text, photo: _photo);
        if (!mounted) return;
        Navigator.pushReplacement(context, MaterialPageRoute(
          builder: (_) => ForumQuestionScreen(questionId: q.id, user: widget.user),
        ));
      } else {
        await store.updateQuestion(widget.user, widget.questionId!,
            title: _title.text, content: _content.text, photo: _photoChanged ? (_photo ?? '') : null);
        if (mounted) Navigator.pop(context);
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
      appBar: AppBar(title: Text(widget.questionId == null ? 'Poser une question' : 'Modifier la question')),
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
        const SectionTitle('Photo (facultatif)'),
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
