import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/appointment.dart';
import '../models/user.dart';
import '../services/rdv_api.dart';
import '../widgets/common.dart';
import 'meet_widgets.dart';
import 'patient_files_screen.dart' show initialsOf, openPatientFile;
import 'patient_screens.dart' show AppointmentDetailScreen;

/// « Rendez-vous patients » côté médecin : onglets À venir / Passés,
/// recherche, tri par date, et une carte par rendez-vous avec ses actions.
class DoctorAppointmentsScreen extends StatefulWidget {
  const DoctorAppointmentsScreen({super.key, required this.user});
  final AppUser user;

  @override
  State<DoctorAppointmentsScreen> createState() => _DoctorAppointmentsScreenState();
}

class _DoctorAppointmentsScreenState extends State<DoctorAppointmentsScreen> {
  bool _upcoming = true;
  bool _ascending = true; // À venir : le plus proche d'abord
  String _query = '';
  String? _busyId;

  void _selectTab(bool upcoming) => setState(() {
        _upcoming = upcoming;
        _ascending = upcoming; // Passés : le plus récent d'abord
      });

  List<Appointment> _visible(List<Appointment> all) {
    final q = _query.trim().toLowerCase();
    final list = all.where((a) {
      if (_upcoming ? !a.isActive : !a.isClosed) return false;
      if (q.isEmpty) return true;
      return a.patientName.toLowerCase().contains(q) ||
          a.reason.toLowerCase().contains(q) ||
          a.date.contains(q) ||
          formatShortDate(a.date).contains(q) ||
          a.status.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) => _ascending ? a.dateTime.compareTo(b.dateTime) : b.dateTime.compareTo(a.dateTime));
    return list;
  }

  Future<bool> _setStatus(
      Appointment a, String status, String okMessage, Future<void> Function() reload) async {
    setState(() => _busyId = a.id);
    try {
      await context.read<RdvApi>().patchAppointment(a.id, {'status': status});
      if (!mounted) return true;
      showSnack(context, okMessage);
      await reload();
      return true;
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  /// Ajoute / modifie le lien Google Meet d'une visio acceptée.
  Future<void> _meetLink(Appointment a, Future<void> Function() reload) async {
    final next = await askMeetLink(context, a);
    if (next != null && mounted) {
      showSnack(context, 'Lien Google Meet enregistré.');
      await reload();
    }
  }

  /// Accepte ; pour une visio, propose aussitôt d'ajouter le lien Meet.
  Future<void> _accept(Appointment a, Future<void> Function() reload) async {
    final ok = await _setStatus(a, ApptStatus.accepted, 'Rendez-vous accepté.', reload);
    if (ok && a.isVideo && mounted) await _meetLink(a, reload);
  }

  Future<void> _refuse(Appointment a, Future<void> Function() reload) async {
    final ok = await confirm(context, 'Refuser le rendez-vous',
        'Refuser la demande de ${a.patientName} ?',
        action: 'Refuser', danger: true);
    if (ok && mounted) await _setStatus(a, ApptStatus.refused, 'Rendez-vous refusé.', reload);
  }

  Future<void> _open(Appointment a, Future<void> Function() reload) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => AppointmentDetailScreen(appt: a, user: widget.user)));
    await reload();
  }

  void _openRecord(Appointment a) => openPatientFile(context,
      user: widget.user, patientId: a.patientId, patientName: a.patientName);

  @override
  Widget build(BuildContext context) {
    return LoadView<List<Appointment>>(
      load: context.read<RdvApi>().appointments,
      builder: (context, all, reload) {
        final upcomingCount = all.where((a) => a.isActive).length;
        final shown = _visible(all);

        return RefreshList(
          onRefresh: reload,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: Text('Gérez les demandes et les rendez-vous de vos patients.',
                  style: TextStyle(color: AppColors.muted, fontSize: 14.5)),
            ),
            _Toolbar(
              upcoming: _upcoming,
              upcomingCount: upcomingCount,
              ascending: _ascending,
              onTab: _selectTab,
              onQuery: (v) => setState(() => _query = v),
              onSort: () => setState(() => _ascending = !_ascending),
            ),
            const SizedBox(height: 14),
            if (shown.isEmpty)
              EmptyState(
                icon: _query.trim().isNotEmpty ? Icons.search_off : Icons.event_available_outlined,
                text: _query.trim().isNotEmpty
                    ? 'Aucun rendez-vous ne correspond à votre recherche.'
                    : _upcoming
                        ? 'Aucun rendez-vous à venir.'
                        : 'Aucun rendez-vous passé.',
              )
            else
              for (final a in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _DoctorApptCard(
                    appt: a,
                    busy: _busyId == a.id,
                    onOpen: () => _open(a, reload),
                    onAccept: () => _accept(a, reload),
                    onMeetLink: () => _meetLink(a, reload),
                    onRefuse: () => _refuse(a, reload),
                    onDone: () => _setStatus(a, ApptStatus.done, 'Consultation terminée.', reload),
                    onRecord: () => _openRecord(a),
                  ),
                ),
          ],
        );
      },
    );
  }
}

// ----------------------------------------------------------------------------
// Barre d'outils : onglets + recherche + tri
// ----------------------------------------------------------------------------

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.upcoming,
    required this.upcomingCount,
    required this.ascending,
    required this.onTab,
    required this.onQuery,
    required this.onSort,
  });
  final bool upcoming, ascending;
  final int upcomingCount;
  final ValueChanged<bool> onTab;
  final ValueChanged<String> onQuery;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    final tabs = _Tabs(upcoming: upcoming, count: upcomingCount, onTab: onTab);
    final search = TextField(
      onChanged: onQuery,
      decoration: InputDecoration(
        hintText: 'Rechercher un patient, un motif…',
        prefixIcon: const Icon(Icons.search, size: 20),
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: AppColors.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: AppColors.inputBorder),
        ),
      ),
    );
    final sort = Tooltip(
      message: ascending ? 'Du plus proche au plus lointain' : 'Du plus récent au plus ancien',
      child: OutlinedButton(
        onPressed: onSort,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(46, 46),
          padding: EdgeInsets.zero,
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Icon(ascending ? Icons.arrow_upward : Icons.arrow_downward, size: 20),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 640
          ? Row(children: [
              tabs,
              const Spacer(),
              SizedBox(width: 300, child: search),
              const SizedBox(width: 10),
              sort,
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              tabs,
              const SizedBox(height: 10),
              Row(children: [Expanded(child: search), const SizedBox(width: 10), sort]),
            ]),
    );
  }
}

/// Onglets « À venir (n) » / « Passés » dans une pastille arrondie.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.upcoming, required this.count, required this.onTab});
  final bool upcoming;
  final int count;
  final ValueChanged<bool> onTab;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: AppColors.tealMist,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _Tab(
            selected: upcoming,
            onTap: () => onTab(true),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('À venir'),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                      color: AppColors.teal, borderRadius: BorderRadius.circular(10)),
                  child: Text('$count',
                      style: const TextStyle(
                          color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ],
            ]),
          ),
          const SizedBox(width: 4),
          _Tab(selected: !upcoming, onTap: () => onTab(false), child: const Text('Passés')),
        ]),
      );
}

class _Tab extends StatelessWidget {
  const _Tab({required this.selected, required this.onTap, required this.child});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: selected ? AppColors.teal : Colors.transparent),
            ),
            child: DefaultTextStyle(
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.tealDark : AppColors.subtle,
              ),
              child: child,
            ),
          ),
        ),
      );
}

// ----------------------------------------------------------------------------
// Carte d'un rendez-vous
// ----------------------------------------------------------------------------

class _DoctorApptCard extends StatelessWidget {
  const _DoctorApptCard({
    required this.appt,
    required this.busy,
    required this.onOpen,
    required this.onAccept,
    required this.onRefuse,
    required this.onDone,
    required this.onRecord,
    required this.onMeetLink,
  });
  final Appointment appt;
  final bool busy;
  final VoidCallback onOpen, onAccept, onRefuse, onDone, onRecord, onMeetLink;

  Widget _meta(IconData icon, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: AppColors.muted),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
      ]);

  List<Widget> _actions() {
    final compact = ButtonStyle(
      minimumSize: WidgetStateProperty.all(const Size(0, 36)),
      padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 14)),
      textStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
    );
    return [
      if (appt.status == ApptStatus.pending)
        FilledButton(
            style: compact, onPressed: busy ? null : onAccept, child: const Text('Accepter')),
      // Visio acceptée : rejoindre Meet, ou ajouter le lien s'il manque
      if (appt.isVideo && appt.status == ApptStatus.accepted)
        if (appt.hasMeetUrl)
          JoinCallButton(appt: appt, style: compact)
        else
          OutlinedButton.icon(
            style: compact,
            onPressed: busy ? null : onMeetLink,
            icon: const Icon(Icons.add_link, size: 16),
            label: const Text('Lien Meet'),
          ),
      if (appt.status == ApptStatus.accepted)
        FilledButton(
            style: compact, onPressed: busy ? null : onDone, child: const Text('Terminer')),
      if (appt.canViewPatientFile)
        OutlinedButton.icon(
          style: compact,
          onPressed: onRecord,
          icon: const Icon(Icons.folder_shared_outlined, size: 16),
          label: const Text('Fiche patient'),
        ),
      if (appt.status == ApptStatus.pending)
        TextButton(
          style: compact.merge(ButtonStyle(
              foregroundColor: WidgetStateProperty.all(AppColors.danger))),
          onPressed: busy ? null : onRefuse,
          child: const Text('Refuser'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final info = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      CircleAvatar(
        radius: 24,
        backgroundColor: AppColors.tealSoft,
        child: Text(initialsOf(appt.patientName),
            style: const TextStyle(
                color: AppColors.teal, fontWeight: FontWeight.w800, fontSize: 15)),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(appt.patientName,
                style: const TextStyle(
                    color: AppColors.inkStrong, fontSize: 16.5, fontWeight: FontWeight.w700)),
            ApptStatusChip(appt.status),
          ]),
          const SizedBox(height: 3),
          Text(appt.reason,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.subtle, fontSize: 14)),
          const SizedBox(height: 6),
          Wrap(spacing: 14, runSpacing: 4, children: [
            _meta(Icons.calendar_today_outlined, formatShortDate(appt.date)),
            _meta(Icons.schedule, appt.time),
            ModeTag(appt),
          ]),
        ]),
      ),
    ]);

    final actions = _actions();

    return AppCard(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(builder: (context, box) {
            if (actions.isEmpty) return info;
            final buttons = Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions);
            if (box.maxWidth >= 640) {
              return Row(children: [
                Expanded(child: info),
                const SizedBox(width: 16),
                buttons,
              ]);
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              info,
              const SizedBox(height: 12),
              Padding(padding: const EdgeInsets.only(left: 62), child: buttons),
            ]);
          }),
        ),
      ),
    );
  }
}
