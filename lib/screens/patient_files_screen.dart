import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/appointment.dart';
import '../models/appointment_stats.dart';
import '../models/user.dart';
import '../services/rdv_api.dart';
import '../widgets/common.dart';
import 'patient_record_screens.dart' show PatientRecordTab;
import 'patient_screens.dart' show AppointmentDetailScreen;

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// Ouvre la fiche d'un patient (onglets « Fiche patient » et « Rendez-vous »).
void openPatientFile(BuildContext context,
        {required AppUser user, required String patientId, required String patientName, int tab = 0}) =>
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PatientFileScreen(
            user: user, patientId: patientId, patientName: patientName, initialTab: tab),
      ),
    );

// ============================================================================
// Rubrique « Dossiers des patients » : liste des patients du médecin
// ============================================================================

class PatientFilesScreen extends StatefulWidget {
  const PatientFilesScreen({super.key, required this.user});
  final AppUser user;

  @override
  State<PatientFilesScreen> createState() => _PatientFilesScreenState();
}

class _PatientFilesScreenState extends State<PatientFilesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) => LoadView<List<Appointment>>(
        load: context.read<RdvApi>().appointments,
        builder: (context, all, reload) {
          final q = _query.trim().toLowerCase();
          final patients = summarizePatients(all)
              .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
              .toList();

          return RefreshList(
            onRefresh: reload,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: Text(
                  'Les patients qui ont pris rendez-vous chez vous : leur fiche médicale et leurs rendez-vous.',
                  style: TextStyle(color: AppColors.muted, fontSize: 14.5),
                ),
              ),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Rechercher un patient…',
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
              ),
              const SizedBox(height: 14),
              if (patients.isEmpty)
                EmptyState(
                  icon: q.isEmpty ? Icons.folder_off_outlined : Icons.search_off,
                  text: q.isEmpty
                      ? 'Aucun dossier patient pour le moment.'
                      : 'Aucun patient ne correspond à votre recherche.',
                )
              else
                for (final p in patients)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _PatientCard(
                      patient: p,
                      onTap: () => openPatientFile(context,
                          user: widget.user, patientId: p.id, patientName: p.name),
                    ),
                  ),
            ],
          );
        },
      );
}

class _PatientCard extends StatelessWidget {
  const _PatientCard({required this.patient, required this.onTap});
  final PatientSummary patient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final last = patient.latest;
    return AppCard(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.tealSoft,
              child: Text(initialsOf(patient.name),
                  style: const TextStyle(
                      color: AppColors.teal, fontWeight: FontWeight.w800, fontSize: 15)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(patient.name,
                    style: const TextStyle(
                        color: AppColors.inkStrong, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  '${patient.total} rendez-vous · dernier : ${formatShortDate(last.date)} à ${last.time}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ]),
            ),
            ApptStatusChip(last.status),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ]),
        ),
      ),
    );
  }
}

// ============================================================================
// Un patient : fiche médicale + rendez-vous pris chez ce médecin
// ============================================================================

class PatientFileScreen extends StatelessWidget {
  const PatientFileScreen({
    super.key,
    required this.user,
    required this.patientId,
    required this.patientName,
    this.initialTab = 0,
  });
  final AppUser user;
  final String patientId, patientName;
  final int initialTab;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        initialIndex: initialTab,
        child: Scaffold(
          appBar: AppBar(
            title: Text(patientName),
            bottom: const TabBar(tabs: [
              Tab(text: 'Fiche patient'),
              Tab(text: 'Rendez-vous'),
            ]),
          ),
          body: TabBarView(children: [
            PatientRecordTab(patientId: patientId),
            _PatientAppointmentsTab(user: user, patientId: patientId),
          ]),
        ),
      );
}

class _PatientAppointmentsTab extends StatelessWidget {
  const _PatientAppointmentsTab({required this.user, required this.patientId});
  final AppUser user;
  final String patientId;

  @override
  Widget build(BuildContext context) => LoadView<List<Appointment>>(
        load: () async {
          final all = await context.read<RdvApi>().appointments();
          return all.where((a) => a.patientId == patientId).toList()
            ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
        },
        builder: (context, list, reload) => list.isEmpty
            ? RefreshList(onRefresh: reload, children: const [
                SizedBox(height: 60),
                EmptyState(icon: Icons.event_busy, text: 'Aucun rendez-vous.'),
              ])
            : RefreshList(onRefresh: reload, children: [
                for (final a in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () async {
                          await Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => AppointmentDetailScreen(appt: a, user: user)));
                          reload();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(
                                child: Text('${formatShortDate(a.date)} à ${a.time}',
                                    style: const TextStyle(
                                        color: AppColors.inkStrong,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700)),
                              ),
                              ApptStatusChip(a.status),
                            ]),
                            const SizedBox(height: 6),
                            InfoRow(Icons.notes, a.reason),
                            if (a.notes.trim().isNotEmpty)
                              InfoRow(Icons.edit_note, 'Notes : ${a.notes}'),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
      );
}
