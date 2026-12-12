import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/appointment.dart';
import '../models/schedule.dart';
import '../models/user.dart';
import '../services/rdv_api.dart';
import '../widgets/common.dart';
import 'doctor_screens.dart' show CreatePrescriptionScreen;
import 'feedback_screens.dart';
import 'meet_widgets.dart';
import 'patient_files_screen.dart' show openPatientFile;
import 'prescription_screens.dart';

// ============================================================================
// Liste des médecins
// ============================================================================

class DoctorsScreen extends StatefulWidget {
  const DoctorsScreen({super.key});
  @override
  State<DoctorsScreen> createState() => _DoctorsScreenState();
}

class _DoctorsScreenState extends State<DoctorsScreen> {
  String _q = '';
  String _specialty = 'Toutes';

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return LoadView<List<Doctor>>(
      load: api.doctors,
      builder: (context, doctors, reload) {
        final specialties = ['Toutes', ...{for (final d in doctors) d.specialty}.toList()..sort()];
        final q = _q.toLowerCase();
        final shown = doctors.where((d) {
          if (_specialty != 'Toutes' && d.specialty != _specialty) return false;
          if (q.isEmpty) return true;
          return d.name.toLowerCase().contains(q) ||
              d.specialty.toLowerCase().contains(q) ||
              d.city.toLowerCase().contains(q);
        }).toList();

        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Nom, spécialité ou ville',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final s in specialties)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: ChoiceChip(
                      label: Text(s),
                      selected: _specialty == s,
                      onSelected: (_) => setState(() => _specialty = s),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? RefreshList(
                    onRefresh: reload,
                    children: const [
                      SizedBox(height: 80),
                      EmptyState(icon: Icons.person_search, text: 'Aucun médecin trouvé.'),
                    ],
                  )
                : RefreshList(
                    onRefresh: reload,
                    children: [
                      for (final d in shown)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _DoctorCard(doctor: d),
                        ),
                    ],
                  ),
          ),
        ]);
      },
    );
  }
}

class _DoctorCard extends StatelessWidget {
  const _DoctorCard({required this.doctor});
  final Doctor doctor;

  @override
  Widget build(BuildContext context) {
    final d = doctor;
    final address = [d.address, d.city].where((s) => s.isNotEmpty).join(', ');
    void open() => Navigator.push(
        context, MaterialPageRoute(builder: (_) => BookingScreen(doctor: d)));
    return AppCard(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(builder: (context, box) {
            final narrow = box.maxWidth < 520;
            final avatar = Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFE4F5F4),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(d.initials,
                  style: const TextStyle(
                      color: AppColors.teal, fontSize: 18, fontWeight: FontWeight.w800)),
            );
            final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.tealMist,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(d.specialty,
                    style: const TextStyle(
                        color: AppColors.teal, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 8),
              Text(d.name,
                  style: const TextStyle(
                      color: AppColors.inkStrong, fontSize: 17, fontWeight: FontWeight.w800)),
              if (address.isNotEmpty) ...[
                const SizedBox(height: 6),
                InfoRow(Icons.place_outlined, address),
              ],
              const SizedBox(height: 6),
              Row(children: [
                if (d.ratingAvg != null) ...[
                  RatingStars(d.ratingAvg!, size: 17),
                  const SizedBox(width: 6),
                  Text('${d.ratingAvg!.toStringAsFixed(1)} (${d.ratingCount})',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ] else
                  const Text('Pas encore d\'avis',
                      style: TextStyle(color: AppColors.muted, fontSize: 13)),
              ]),
            ]);
            final action = Column(
              crossAxisAlignment: narrow ? CrossAxisAlignment.start : CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(formatPrice(d.price),
                    style: const TextStyle(
                        color: AppColors.inkStrong, fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                FilledButton(onPressed: open, child: const Text('Prendre rendez-vous')),
              ],
            );
            if (narrow) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  avatar,
                  const SizedBox(width: 16),
                  Expanded(child: info),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: action),
                ]),
              ]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              avatar,
              const SizedBox(width: 22),
              Expanded(child: info),
              const SizedBox(width: 22),
              SizedBox(width: 200, child: action),
            ]);
          }),
        ),
      ),
    );
  }
}

// ============================================================================
// Sélecteur de créneau (date + heure), partagé par la réservation et la modification
// ============================================================================

class SlotPicker extends StatelessWidget {
  const SlotPicker({
    super.key,
    required this.schedule,
    required this.date,
    required this.time,
    required this.onDate,
    required this.onTime,
  });
  final WeeklySchedule schedule;
  final String? date;
  final String? time;
  final ValueChanged<String> onDate;
  final ValueChanged<String> onTime;

  @override
  Widget build(BuildContext context) {
    final dates = upcomingWorkingDates(schedule, 14);
    // Garde la date déjà choisie visible même si elle sort de la fenêtre.
    final isos = dates.map(isoDate).toList();
    if (date != null && !isos.contains(date) && slotsForDate(schedule, date!).isNotEmpty) {
      isos.insert(0, date!);
    }
    if (isos.isEmpty) {
      return const Text('Ce médecin n\'a aucun créneau disponible prochainement.');
    }
    final slots = date == null ? <String>[] : slotsForDate(schedule, date!);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Date'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final iso in isos)
          ChoiceChip(
            label: Text(_chipDate(iso)),
            selected: date == iso,
            onSelected: (_) => onDate(iso),
          ),
      ]),
      const SectionTitle('Heure'),
      if (date == null)
        const Text('Choisissez d\'abord une date.')
      else if (slots.isEmpty)
        const Text('Aucun créneau ce jour-là.')
      else
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in slots)
            ChoiceChip(label: Text(t), selected: time == t, onSelected: (_) => onTime(t)),
        ]),
    ]);
  }

  String _chipDate(String iso) {
    final d = DateTime.parse(iso);
    const days = ['dim.', 'lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.'];
    return '${days[jsWeekday(d)]} ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }
}

// ============================================================================
// Réservation
// ============================================================================

class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, required this.doctor});
  final Doctor doctor;
  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  String? _date;
  String? _time;
  String _mode = ApptMode.onSite;
  final _reason = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    final reason = _reason.text.trim();
    if (_date == null || _time == null) {
      showSnack(context, 'Choisissez une date et une heure.', error: true);
      return;
    }
    if (reason.length < 5 || reason.length > 500) {
      showSnack(context, 'Le motif doit contenir entre 5 et 500 caractères.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<RdvApi>().createAppointment(
            doctorId: widget.doctor.id, date: _date!, time: _time!, reason: reason, mode: _mode);
      if (!mounted) return;
      showSnack(context, 'Demande de rendez-vous envoyée.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.doctor;
    return Scaffold(
      appBar: AppBar(title: const Text('Prendre rendez-vous')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AppCard(
          child: ListTile(
            leading: CircleAvatar(child: Text(d.initials)),
            title: Text(d.name),
            subtitle: Text('${d.specialty} · ${d.city}\n${formatPrice(d.price)}'),
            isThreeLine: true,
          ),
        ),
        SlotPicker(
          schedule: d.schedule,
          date: _date,
          time: _time,
          onDate: (v) => setState(() {
            _date = v;
            _time = null;
          }),
          onTime: (v) => setState(() => _time = v),
        ),
        const SectionTitle('Type de rendez-vous'),
        ModeSelector(value: _mode, onChanged: (v) => setState(() => _mode = v)),
        const SectionTitle('Motif de la consultation'),
        TextField(
          controller: _reason,
          maxLines: 3,
          maxLength: 500,
          decoration: const InputDecoration(hintText: 'Décrivez brièvement votre besoin'),
        ),
        const SizedBox(height: 12),
        BusyButton(busy: _busy, onPressed: _submit, label: 'Envoyer la demande', icon: Icons.event_available),
      ]),
    );
  }
}

// ============================================================================
// Liste des rendez-vous (patient et médecin)
// ============================================================================

class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key, required this.user});
  final AppUser user;
  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  String _filter = 'Tous';

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return LoadView<List<Appointment>>(
      load: api.appointments,
      builder: (context, all, reload) {
        final shown = _filter == 'Tous' ? all : all.where((a) => a.status == _filter).toList();
        return Column(children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final s in ['Tous', ...ApptStatus.all])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(s == 'Tous'
                          ? 'Tous (${all.length})'
                          : '$s (${all.where((a) => a.status == s).length})'),
                      selected: _filter == s,
                      onSelected: (_) => setState(() => _filter = s),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? RefreshList(onRefresh: reload, children: const [
                    SizedBox(height: 80),
                    EmptyState(icon: Icons.event_busy, text: 'Aucun rendez-vous.'),
                  ])
                : RefreshList(onRefresh: reload, children: [
                    for (final a in shown)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _AppointmentCard(
                          appt: a,
                          user: widget.user,
                          onTap: () async {
                            await Navigator.push(context, MaterialPageRoute(
                              builder: (_) => AppointmentDetailScreen(appt: a, user: widget.user),
                            ));
                            reload();
                          },
                        ),
                      ),
                  ]),
          ),
        ]);
      },
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({required this.appt, required this.user, required this.onTap});
  final Appointment appt;
  final AppUser user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppCard(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(user.isDoctor ? appt.patientName : appt.doctorName,
                      style: const TextStyle(
                          color: AppColors.inkStrong, fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                ApptStatusChip(appt.status),
              ]),
              if (!user.isDoctor)
                Text(appt.specialty,
                    style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              InfoRow(Icons.calendar_today, '${formatDateFr(appt.date)} à ${appt.time}'),
              InfoRow(Icons.notes, appt.reason),
              const SizedBox(height: 4),
              Row(children: [
                ModeTag(appt),
                const Spacer(),
                if (appt.isVideo && appt.status == ApptStatus.accepted) JoinCallButton(appt: appt),
              ]),
            ]),
          ),
        ),
      );
}

// ============================================================================
// Détail d'un rendez-vous
// ============================================================================

class AppointmentDetailScreen extends StatefulWidget {
  const AppointmentDetailScreen({super.key, required this.appt, required this.user});
  final Appointment appt;
  final AppUser user;
  @override
  State<AppointmentDetailScreen> createState() => _AppointmentDetailScreenState();
}

class _AppointmentDetailScreenState extends State<AppointmentDetailScreen> {
  late Appointment _a = widget.appt;
  bool _busy = false;
  int _presKey = 0;

  bool get _doctor => widget.user.isDoctor;

  Future<bool> _patch(Map<String, dynamic> body, String okMessage) async {
    setState(() => _busy = true);
    try {
      final next = await context.read<RdvApi>().patchAppointment(_a.id, body);
      if (!mounted) return true;
      setState(() => _a = next);
      showSnack(context, okMessage);
      return true;
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Médecin : ajoute / modifie le lien Google Meet.
  Future<void> _meetLink() async {
    final next = await askMeetLink(context, _a);
    if (next != null && mounted) {
      setState(() => _a = next);
      showSnack(context, 'Lien Google Meet enregistré.');
    }
  }

  /// Médecin : accepte, puis propose d'ajouter le lien si c'est une visio.
  Future<void> _accept() async {
    final ok = await _patch({'status': ApptStatus.accepted}, 'Rendez-vous accepté.');
    if (ok && mounted && _a.isVideo) await _meetLink();
  }

  Future<void> _cancel() async {
    final why = await promptText(context, 'Annuler le rendez-vous', hint: 'Motif (facultatif)');
    if (why == null) return;
    await _patch({'status': ApptStatus.cancelled, 'cancelReason': why.trim()}, 'Rendez-vous annulé.');
  }

  Future<void> _edit() async {
    final updated = await Navigator.push<Appointment>(
        context, MaterialPageRoute(builder: (_) => EditAppointmentScreen(appt: _a)));
    if (updated != null && mounted) setState(() => _a = updated);
  }

  Future<void> _notes() async {
    final text = await promptText(context, 'Notes de consultation',
        initial: _a.notes, maxLength: 2000, hint: 'Compte rendu, observations…');
    if (text == null) return;
    await _patch({'notes': text}, 'Notes enregistrées.');
  }

  Future<void> _prescribe() async {
    final created = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => CreatePrescriptionScreen(appointment: _a)));
    if (created == true && mounted) {
      setState(() {
        _presKey++;
        _a = _a.copyWith(status: ApptStatus.done);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    final actions = <Widget>[];

    if (_doctor) {
      if (a.status == ApptStatus.pending) {
        actions.addAll([
          FilledButton.icon(
            onPressed: _busy ? null : _accept,
            icon: const Icon(Icons.check),
            label: const Text('Accepter'),
          ),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    if (await confirm(context, 'Refuser', 'Refuser ce rendez-vous ?', action: 'Refuser', danger: true)) {
                      _patch({'status': ApptStatus.refused}, 'Rendez-vous refusé.');
                    }
                  },
            icon: const Icon(Icons.close),
            label: const Text('Refuser'),
          ),
        ]);
      }
      if (a.isVideo && a.status == ApptStatus.accepted) {
        actions.addAll([
          JoinCallButton(appt: a),
          OutlinedButton.icon(
            onPressed: _busy ? null : _meetLink,
            icon: const Icon(Icons.add_link),
            label: Text(a.hasMeetUrl ? 'Modifier le lien Meet' : 'Ajouter le lien Meet'),
          ),
        ]);
      }
      if (a.status == ApptStatus.accepted) {
        actions.add(FilledButton.icon(
          onPressed: _busy ? null : () => _patch({'status': ApptStatus.done}, 'Consultation terminée.'),
          icon: const Icon(Icons.task_alt),
          label: const Text('Marquer comme terminé'),
        ));
      }
      if (a.canViewPatientFile) {
        actions.add(OutlinedButton.icon(
          onPressed: () => openPatientFile(context,
              user: widget.user, patientId: a.patientId, patientName: a.patientName),
          icon: const Icon(Icons.folder_shared),
          label: const Text('Fiche patient'),
        ));
      }
      if (a.status == ApptStatus.accepted || a.status == ApptStatus.done) {
        actions.addAll([
          OutlinedButton.icon(onPressed: _busy ? null : _notes, icon: const Icon(Icons.edit_note), label: const Text('Notes')),
          OutlinedButton.icon(onPressed: _busy ? null : _prescribe, icon: const Icon(Icons.description), label: const Text('Nouvelle ordonnance')),
        ]);
      }
    } else {
      // Visio acceptée : rejoindre la réunion Google Meet
      if (a.isVideo && a.status == ApptStatus.accepted) actions.add(JoinCallButton(appt: a));
      // En attente : modifier + annuler. Accepté : annuler seulement.
      // Refusé / annulé / terminé : aucune action.
      if (a.canPatientEdit) {
        actions.add(FilledButton.icon(
            onPressed: _busy ? null : _edit,
            icon: const Icon(Icons.edit_calendar),
            label: const Text('Modifier')));
      }
      if (a.canPatientCancel) {
        actions.add(OutlinedButton.icon(
            onPressed: _busy ? null : _cancel,
            icon: const Icon(Icons.event_busy),
            label: const Text('Annuler')));
      }
      if (a.status == ApptStatus.done || a.status == ApptStatus.accepted) {
        actions.add(OutlinedButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => FeedbackFormScreen(initialAppointment: a),
          )),
          icon: const Icon(Icons.rate_review),
          label: Text(a.status == ApptStatus.done ? 'Avis / réclamation' : 'Réclamation'),
        ));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Rendez-vous')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AppCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(_doctor ? a.patientName : a.doctorName,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                ),
                ApptStatusChip(a.status),
              ]),
              if (!_doctor) Text(a.specialty),
              const Divider(height: 24),
              InfoRow(Icons.calendar_today, formatDateFr(a.date)),
              InfoRow(Icons.schedule, a.time),
              InfoRow(a.isVideo ? Icons.videocam_outlined : Icons.location_on_outlined,
                  a.isVideo ? 'Visioconférence (Google Meet)' : 'Sur place'),
              if (a.isVideo && a.status == ApptStatus.accepted && !a.hasMeetUrl)
                InfoRow(Icons.hourglass_empty,
                    _doctor
                        ? 'Ajoutez le lien Meet pour que le patient puisse rejoindre.'
                        : 'Le médecin n\'a pas encore ajouté le lien de la réunion.'),
              InfoRow(Icons.notes, a.reason),
              if (a.cancelReason != null && a.cancelReason!.isNotEmpty)
                InfoRow(Icons.info_outline, 'Motif d\'annulation : ${a.cancelReason}'),
              if (a.notes.isNotEmpty) ...[
                const SectionTitle('Notes du médecin'),
                Text(a.notes),
              ],
            ]),
          ),
        ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
        if (a.status == ApptStatus.done || a.status == ApptStatus.accepted) ...[
          const SectionTitle('Ordonnances'),
          KeyedSubtree(
            key: ValueKey(_presKey),
            child: AppointmentPrescriptions(appointmentId: a.id, user: widget.user),
          ),
        ],
      ]),
    );
  }
}

// ============================================================================
// Modification d'un rendez-vous (patient)
// ============================================================================

class EditAppointmentScreen extends StatefulWidget {
  const EditAppointmentScreen({super.key, required this.appt});
  final Appointment appt;
  @override
  State<EditAppointmentScreen> createState() => _EditAppointmentScreenState();
}

class _EditAppointmentScreenState extends State<EditAppointmentScreen> {
  late String _date = widget.appt.date;
  late String _time = widget.appt.time;
  late String _mode = widget.appt.mode;
  late final _reason = TextEditingController(text: widget.appt.reason);
  bool _busy = false;

  Future<void> _save() async {
    final reason = _reason.text.trim();
    if (reason.length < 5 || reason.length > 500) {
      showSnack(context, 'Le motif doit contenir entre 5 et 500 caractères.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final next = await context.read<RdvApi>().patchAppointment(widget.appt.id, {
        'date': _date,
        'time': _time,
        'reason': reason,
        'mode': _mode,
      });
      if (!mounted) return;
      showSnack(context, 'Rendez-vous modifié.');
      Navigator.pop(context, next);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return Scaffold(
      appBar: AppBar(title: const Text('Modifier le rendez-vous')),
      body: LoadView<List<Doctor>>(
        load: api.doctors,
        builder: (context, doctors, _) {
          final doc = doctors.where((d) => d.id == widget.appt.doctorId).firstOrNull;
          if (doc == null) {
            return const ErrorView(message: 'Médecin introuvable.');
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('Avec ${doc.name} · ${doc.specialty}'),
            SlotPicker(
              schedule: doc.schedule,
              date: _date,
              time: _time,
              onDate: (v) => setState(() {
                _date = v;
                _time = '';
              }),
              onTime: (v) => setState(() => _time = v),
            ),
            const SectionTitle('Type de rendez-vous'),
            ModeSelector(value: _mode, onChanged: (v) => setState(() => _mode = v)),
            const SectionTitle('Motif'),
            TextField(controller: _reason, maxLines: 3, maxLength: 500),
            const SizedBox(height: 12),
            BusyButton(
              busy: _busy,
              onPressed: _time.isEmpty ? null : _save,
              label: 'Enregistrer',
              icon: Icons.save,
            ),
          ]);
        },
      ),
    );
  }
}
