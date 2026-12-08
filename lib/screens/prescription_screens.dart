import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../models/appointment.dart';
import '../models/medication.dart';
import '../models/user.dart';
import '../services/rdv_api.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'doctor_screens.dart' show CreatePrescriptionScreen;

/// Liste des ordonnances : celles du patient, ou celles émises par le médecin.
class PrescriptionsScreen extends StatelessWidget {
  const PrescriptionsScreen({super.key, required this.user});
  final AppUser user;

  Future<void> _newPrescription(BuildContext context, VoidCallback reload) async {
    final api = context.read<RdvApi>();
    try {
      final appts = (await api.appointments())
          .where((a) => a.status == ApptStatus.accepted || a.status == ApptStatus.done)
          .toList();
      if (!context.mounted) return;
      if (appts.isEmpty) {
        showSnack(context, 'Aucune consultation acceptée ou terminée.', error: true);
        return;
      }
      final chosen = await showModalBottomSheet<Appointment>(
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
            const ListTile(title: Text('Pour quelle consultation ?', style: TextStyle(fontWeight: FontWeight.bold))),
            for (final a in appts)
              ListTile(
                title: Text(a.patientName),
                subtitle: Text('${formatShortDate(a.date)} à ${a.time} · ${a.reason}', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: ApptStatusChip(a.status),
                onTap: () => Navigator.pop(ctx, a),
              ),
          ]),
        ),
      );
      if (chosen == null || !context.mounted) return;
      final created = await Navigator.push<bool>(
          context, MaterialPageRoute(builder: (_) => CreatePrescriptionScreen(appointment: chosen)));
      if (created == true) reload();
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return LoadView<List<Prescription>>(
      load: () => api.prescriptions(),
      builder: (context, list, reload) => Scaffold(
        floatingActionButton: user.isDoctor
            ? FloatingActionButton.extended(
                onPressed: () => _newPrescription(context, reload),
                icon: const Icon(Icons.add),
                label: const Text('Ordonnance'),
              )
            : null,
        body: list.isEmpty
            ? RefreshList(onRefresh: reload, children: const [
                SizedBox(height: 80),
                EmptyState(icon: Icons.description_outlined, text: 'Aucune ordonnance.'),
              ])
            : RefreshList(onRefresh: reload, children: [
                for (final p in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PrescriptionCard(prescription: p, user: user, onChanged: reload),
                  ),
                const SizedBox(height: 70),
              ]),
      ),
    );
  }
}

/// Ordonnances d'un rendez-vous (dans le détail du rendez-vous).
class AppointmentPrescriptions extends StatelessWidget {
  const AppointmentPrescriptions({super.key, required this.appointmentId, required this.user});
  final String appointmentId;
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return FutureBuilder<List<Prescription>>(
      future: api.prescriptions(appointmentId: appointmentId),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) return Text(errorText(snap.error!));
        final list = snap.data ?? [];
        if (list.isEmpty) return const Text('Aucune ordonnance pour ce rendez-vous.');
        return Column(children: [
          for (final p in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PrescriptionCard(prescription: p, user: user, onChanged: () {}),
            ),
        ]);
      },
    );
  }
}

class PrescriptionCard extends StatelessWidget {
  const PrescriptionCard({super.key, required this.prescription, required this.user, required this.onChanged});
  final Prescription prescription;
  final AppUser user;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = prescription;
    return AppCard(
      child: ExpansionTile(
        shape: const Border(),
        title: Text(user.isDoctor ? p.patientName : 'Dr ${p.doctorName.replaceFirst(RegExp(r'^Dr\.?\s*', caseSensitive: false), '')}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('Émise le ${formatShortDate(p.issuedAt)}'
            '${p.validUntil != null ? ' · valable jusqu\'au ${formatShortDate(p.validUntil!)}' : ''}'),
        trailing: StatusChip(
          p.status == 'ACTIVE' ? 'Active' : (p.status == 'EXPIRED' ? 'Expirée' : 'Annulée'),
          color: p.status == 'ACTIVE' ? AppColors.green : AppColors.subtle,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final it in p.items)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.medication_outlined),
              title: Text('${it.medicationName}${it.dosage.isNotEmpty ? ' · ${it.dosage}' : ''}'),
              subtitle: Text([
                if (it.frequency.isNotEmpty) it.frequency,
                if (it.durationDays != null) '${it.durationDays} jours',
                if (it.instructions.isNotEmpty) it.instructions,
              ].join(' · ')),
            ),
          Row(children: [
            TextButton.icon(
              onPressed: () => printPrescription(p),
              icon: const Icon(Icons.print),
              label: const Text('Imprimer / PDF'),
            ),
            const Spacer(),
            if (user.isDoctor)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                onPressed: () async {
                  if (!await confirm(context, 'Supprimer', 'Supprimer cette ordonnance ?',
                      action: 'Supprimer', danger: true)) {
                    return;
                  }
                  try {
                    await context.read<RdvApi>().deletePrescription(p.id);
                    onChanged();
                  } catch (e) {
                    if (context.mounted) showSnack(context, errorText(e), error: true);
                  }
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Supprimer'),
              ),
          ]),
        ],
      ),
    );
  }
}

/// Génère le PDF de l'ordonnance (équivalent de PrescriptionPrintModal).
Future<void> printPrescription(Prescription p) async {
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    build: (ctx) => [
      pw.Text('ORDONNANCE', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4),
      pw.Text('RDV Santé'),
      pw.Divider(),
      pw.Text('Médecin : ${p.doctorName}'),
      pw.Text('Patient : ${p.patientName}'),
      pw.Text('Date : ${formatShortDate(p.issuedAt)}'),
      if (p.validUntil != null) pw.Text('Valable jusqu\'au : ${formatShortDate(p.validUntil!)}'),
      pw.SizedBox(height: 16),
      for (var i = 0; i < p.items.length; i++)
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('${i + 1}. ${p.items[i].medicationName}'
                '${p.items[i].dosage.isNotEmpty ? ' - ${p.items[i].dosage}' : ''}',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.Text([
              if (p.items[i].frequency.isNotEmpty) p.items[i].frequency,
              if (p.items[i].durationDays != null) 'pendant ${p.items[i].durationDays} jours',
            ].join(', ')),
            if (p.items[i].instructions.isNotEmpty) pw.Text(p.items[i].instructions),
          ]),
        ),
    ],
  ));
  await Printing.layoutPdf(onLayout: (_) async => doc.save(), name: 'ordonnance-${p.id}.pdf');
}
