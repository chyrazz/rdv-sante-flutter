import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/appointment.dart';
import '../models/feedback.dart';
import '../models/user.dart';
import '../services/feedback_store.dart';
import '../services/rdv_api.dart';
import '../widgets/common.dart';

Color _fbStatusColor(String s) => switch (s) {
      FbStatus.open => Colors.orange.shade800,
      FbStatus.inProgress => Colors.blue.shade700,
      FbStatus.resolved => Colors.green.shade700,
      _ => Colors.grey.shade700,
    };

// ============================================================================
// Accueil : tableau de bord + liste
// ============================================================================

class FeedbackHomeScreen extends StatelessWidget {
  const FeedbackHomeScreen({super.key, required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          floatingActionButton: user.isDoctor
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FeedbackFormScreen())),
                  icon: const Icon(Icons.add),
                  label: const Text('Nouveau'),
                ),
          body: Column(children: [
            const TabBar(tabs: [Tab(text: 'Tableau de bord'), Tab(text: 'Liste')]),
            Expanded(
              child: TabBarView(children: [
                _FeedbackDashboard(user: user),
                _FeedbackList(user: user),
              ]),
            ),
          ]),
        ),
      );
}

class _FeedbackDashboard extends StatelessWidget {
  const _FeedbackDashboard({required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FeedbackStore>();
    final items = store.items;
    final reviews = items.where((f) => f.isReview && f.rating != null).toList();
    final complaints = items.where((f) => !f.isReview).toList();
    final avg = reviews.isEmpty ? 0.0 : reviews.map((f) => f.rating!).reduce((a, b) => a + b) / reviews.length;
    final waiting = items.where((f) => f.pending).length;

    return RefreshList(onRefresh: store.sync, children: [
      if (waiting > 0)
        Card(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: ListTile(
            leading: const Icon(Icons.sync),
            title: Text('$waiting élément(s) en attente de synchronisation'),
            subtitle: const Text('Envoyés automatiquement dès que le serveur est joignable.'),
          ),
        ),
      if (store.lastError != null)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(store.lastError!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      const SizedBox(height: 8),
      KpiGrid(children: [
        KpiCard(label: 'Avis', value: '${reviews.length}', icon: Icons.star_outline, color: Colors.amber.shade800),
        KpiCard(label: 'Note moyenne', value: reviews.isEmpty ? '—' : avg.toStringAsFixed(1), icon: Icons.star, color: Colors.amber.shade800),
        KpiCard(label: 'Réclamations', value: '${complaints.length}', icon: Icons.report_problem_outlined, color: Colors.red.shade700),
        KpiCard(
          label: 'Réclamations ouvertes',
          value: '${complaints.where((f) => f.status == FbStatus.open || f.status == FbStatus.inProgress).length}',
          icon: Icons.pending_actions,
          color: Colors.orange.shade800,
        ),
      ]),
      const SectionTitle('Répartition des notes'),
      for (var star = 5; star >= 1; star--)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            SizedBox(width: 28, child: Text('$star ★')),
            Expanded(
              child: LinearProgressIndicator(
                value: reviews.isEmpty ? 0 : reviews.where((f) => f.rating == star).length / reviews.length,
                minHeight: 10,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            SizedBox(width: 32, child: Text('${reviews.where((f) => f.rating == star).length}', textAlign: TextAlign.end)),
          ]),
        ),
      const SectionTitle('Réclamations par statut'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final s in [FbStatus.open, FbStatus.inProgress, FbStatus.resolved, FbStatus.closed])
          StatusChip('${FbStatus.label(s)} : ${complaints.where((f) => f.status == s).length}', color: _fbStatusColor(s)),
      ]),
    ]);
  }
}

class _FeedbackList extends StatefulWidget {
  const _FeedbackList({required this.user});
  final AppUser user;
  @override
  State<_FeedbackList> createState() => _FeedbackListState();
}

class _FeedbackListState extends State<_FeedbackList> {
  String _type = 'ALL';

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FeedbackStore>();
    final list = store.sorted.where((f) => _type == 'ALL' || f.type == _type).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'ALL', label: Text('Tous')),
            ButtonSegment(value: FbType.review, label: Text('Avis')),
            ButtonSegment(value: FbType.complaint, label: Text('Réclamations')),
          ],
          selected: {_type},
          onSelectionChanged: (s) => setState(() => _type = s.first),
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? RefreshList(onRefresh: store.sync, children: const [
                SizedBox(height: 60),
                EmptyState(icon: Icons.rate_review_outlined, text: 'Aucun avis ni réclamation.'),
              ])
            : RefreshList(onRefresh: store.sync, padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
                for (final f in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => FeedbackDetailScreen(id: f.id, user: widget.user),
                        )),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Icon(f.isReview ? Icons.star : Icons.report_problem_outlined, size: 18),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  widget.user.isDoctor ? f.userName : 'Dr ${f.doctorName.replaceFirst(RegExp(r'^Dr\.?\s*', caseSensitive: false), '')}',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                              if (f.pending) const Icon(Icons.sync, size: 16),
                              if (!f.isReview) ...[
                                const SizedBox(width: 6),
                                StatusChip(FbStatus.label(f.status), color: _fbStatusColor(f.status)),
                              ],
                            ]),
                            if (f.isReview && f.rating != null) RatingStars(f.rating!.toDouble()),
                            if (!f.isReview && (f.subject ?? '').isNotEmpty)
                              Text(f.subject!, style: const TextStyle(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            Text(f.content, maxLines: 2, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Text(formatShortDate(f.createdAt), style: Theme.of(context).textTheme.bodySmall),
                            if ((f.response ?? '').isNotEmpty)
                              const Padding(padding: EdgeInsets.only(top: 4), child: Text('✔ Répondu', style: TextStyle(fontSize: 12))),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
      ),
    ]);
  }
}

// ============================================================================
// Détail
// ============================================================================

class FeedbackDetailScreen extends StatefulWidget {
  const FeedbackDetailScreen({super.key, required this.id, required this.user});
  final String id;
  final AppUser user;
  @override
  State<FeedbackDetailScreen> createState() => _FeedbackDetailScreenState();
}

class _FeedbackDetailScreenState extends State<FeedbackDetailScreen> {
  final _response = TextEditingController();
  bool _busy = false;
  bool _initialized = false;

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
    final store = context.watch<FeedbackStore>();
    final f = store.byId(widget.id);
    final u = widget.user;
    if (f == null) {
      return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.search_off, text: 'Introuvable (peut-être supprimé).'));
    }
    final nextStatus = FbStatus.next[f.status];
    if (!_initialized) {
      _response.text = f.response ?? '';
      _initialized = true;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(f.isReview ? 'Avis' : 'Réclamation'),
        actions: [
          if (f.canEdit(u.id, u.role))
            IconButton(
              tooltip: 'Modifier',
              icon: const Icon(Icons.edit),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FeedbackFormScreen(feedbackId: f.id))),
            ),
          if (f.canDelete(u.id, u.role))
            IconButton(
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Supprimer', 'Supprimer définitivement ?', action: 'Supprimer', danger: true)) return;
                await store.remove(f.id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(u.isDoctor ? f.userName : f.doctorName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                ),
                if (!f.isReview) StatusChip(FbStatus.label(f.status), color: _fbStatusColor(f.status)),
              ]),
              Text(formatDateTimeFr(f.createdAt), style: Theme.of(context).textTheme.bodySmall),
              if (f.pending)
                const Padding(padding: EdgeInsets.only(top: 6), child: Text('⟳ En attente de synchronisation', style: TextStyle(fontSize: 12))),
              const Divider(height: 24),
              if (f.isReview && f.rating != null) RatingStars(f.rating!.toDouble(), size: 24),
              if (!f.isReview && (f.subject ?? '').isNotEmpty)
                Text(f.subject!, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(f.content),
            ]),
          ),
        ),
        const SectionTitle('Réponse du médecin'),
        if ((f.response ?? '').isNotEmpty)
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(padding: const EdgeInsets.all(16), child: Text(f.response!)),
          )
        else if (!f.canRespond(u.id, u.role))
          const Text('Pas encore de réponse.'),
        if (f.canRespond(u.id, u.role)) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _response,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Votre réponse'),
          ),
          const SizedBox(height: 8),
          BusyButton(
            busy: _busy,
            icon: Icons.reply,
            label: 'Envoyer la réponse',
            onPressed: () => _run(() => store.respond(f.id, response: _response.text), ok: 'Réponse enregistrée.'),
          ),
        ],
        if (f.canManageStatus(u.id, u.role) && nextStatus != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _run(() => store.respond(f.id, status: nextStatus), ok: 'Statut : ${FbStatus.label(nextStatus)}'),
            icon: const Icon(Icons.arrow_forward),
            label: Text('Passer à « ${FbStatus.label(nextStatus)} »'),
          ),
        ],
      ]),
    );
  }
}

// ============================================================================
// Formulaire (création / modification, patient)
// ============================================================================

class FeedbackFormScreen extends StatefulWidget {
  const FeedbackFormScreen({super.key, this.initialAppointment, this.feedbackId});
  final Appointment? initialAppointment;
  final String? feedbackId;
  @override
  State<FeedbackFormScreen> createState() => _FeedbackFormScreenState();
}

class _FeedbackFormScreenState extends State<FeedbackFormScreen> {
  String _type = FbType.review;
  Appointment? _appt;
  int _rating = 0;
  final _subject = TextEditingController();
  final _content = TextEditingController();
  bool _busy = false;

  FeedbackItem? get _editing =>
      widget.feedbackId == null ? null : context.read<FeedbackStore>().byId(widget.feedbackId!);

  @override
  void initState() {
    super.initState();
    _appt = widget.initialAppointment;
    if (widget.initialAppointment != null && widget.initialAppointment!.status != ApptStatus.done) {
      _type = FbType.complaint; // un avis n'est possible qu'après la consultation
    }
    final f = widget.feedbackId == null ? null : context.read<FeedbackStore>().byId(widget.feedbackId!);
    if (f != null) {
      _type = f.type;
      _rating = f.rating ?? 0;
      _subject.text = f.subject ?? '';
      _content.text = f.content;
    }
  }

  Future<void> _save() async {
    final store = context.read<FeedbackStore>();
    setState(() => _busy = true);
    try {
      if (_editing != null) {
        await store.edit(_editing!.id,
            content: _content.text, rating: _rating == 0 ? null : _rating, subject: _subject.text);
      } else {
        if (_appt == null) {
          showSnack(context, 'Choisissez un rendez-vous.', error: true);
          return;
        }
        await store.create(
          type: _type,
          appointmentId: _appt!.id,
          doctorId: _appt!.doctorId,
          doctorName: _appt!.doctorName,
          content: _content.text,
          rating: _rating == 0 ? null : _rating,
          subject: _subject.text,
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.feedbackId != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Modifier' : 'Nouveau retour')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!editing) ...[
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: FbType.review, label: Text('Avis'), icon: Icon(Icons.star)),
              ButtonSegment(value: FbType.complaint, label: Text('Réclamation'), icon: Icon(Icons.report_problem_outlined)),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              if (_type == FbType.review && _appt != null && _appt!.status != ApptStatus.done) _appt = null;
            }),
          ),
          const SectionTitle('Rendez-vous concerné'),
          if (widget.initialAppointment != null)
            Card(child: ListTile(
              title: Text(widget.initialAppointment!.doctorName),
              subtitle: Text('${formatShortDate(widget.initialAppointment!.date)} à ${widget.initialAppointment!.time}'),
            ))
          else
            FutureBuilder<List<Appointment>>(
              future: context.read<RdvApi>().appointments(),
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) return const LinearProgressIndicator();
                if (snap.hasError) return Text(errorText(snap.error!));
                final eligible = (snap.data ?? []).where((a) {
                  if (_type == FbType.review) return a.status == ApptStatus.done;
                  return a.status != ApptStatus.refused && a.status != ApptStatus.cancelled;
                }).toList();
                if (eligible.isEmpty) {
                  return Text(_type == FbType.review
                      ? 'Aucune consultation terminée : un avis n\'est possible qu\'après la consultation.'
                      : 'Aucun rendez-vous concerné.');
                }
                return DropdownButtonFormField<String>(
                  key: ValueKey('appt-$_type'),
                  initialValue: eligible.any((a) => a.id == _appt?.id) ? _appt!.id : null,
                  isExpanded: true,
                  hint: const Text('Choisir…'),
                  items: [
                    for (final a in eligible)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text('${a.doctorName} · ${formatShortDate(a.date)} ${a.time}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (id) => setState(() => _appt = eligible.firstWhere((a) => a.id == id)),
                );
              },
            ),
        ],
        if (_type == FbType.review) ...[
          const SectionTitle('Note'),
          RatingStars(_rating.toDouble(), size: 36, onChanged: (v) => setState(() => _rating = v)),
        ] else ...[
          const SectionTitle('Sujet'),
          TextField(controller: _subject, decoration: const InputDecoration(hintText: 'Objet de la réclamation')),
        ],
        const SectionTitle('Message'),
        TextField(
          controller: _content,
          maxLines: 5,
          decoration: const InputDecoration(hintText: 'Au moins 10 caractères'),
        ),
        const SizedBox(height: 16),
        BusyButton(busy: _busy, onPressed: _save, label: 'Enregistrer', icon: Icons.save),
        const SizedBox(height: 8),
        const Text(
          'Fonctionne hors-ligne : votre retour est enregistré sur l\'appareil puis envoyé dès que possible.',
          style: TextStyle(fontSize: 12),
        ),
      ]),
    );
  }
}
