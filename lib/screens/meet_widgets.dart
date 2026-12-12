import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme.dart';
import '../models/appointment.dart';
import '../services/rdv_api.dart';
import '../widgets/common.dart';

const _meetNewUrl = 'https://meet.google.com/new';

/// Ouvre un lien dans le navigateur / l'application Google Meet.
Future<void> openExternal(BuildContext context, String url) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) showSnack(context, 'Impossible d\'ouvrir le lien.', error: true);
}

/// Choix « Sur place » / « Visioconférence » (réservation et modification).
class ModeSelector extends StatelessWidget {
  const ModeSelector({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: _ModeOption(
              icon: Icons.location_on_outlined,
              label: 'Sur place',
              subtitle: 'Au cabinet',
              selected: value == ApptMode.onSite,
              onTap: () => onChanged(ApptMode.onSite),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ModeOption(
              icon: Icons.videocam_outlined,
              label: 'Visioconférence',
              subtitle: 'Google Meet',
              selected: value == ApptMode.video,
              onTap: () => onChanged(ApptMode.video),
            ),
          ),
        ]),
        if (value == ApptMode.video)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Le médecin vous enverra le lien de la réunion Google Meet une fois le rendez-vous accepté.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ),
      ]);
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label, subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? AppColors.tealMist : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected ? AppColors.teal : AppColors.border, width: selected ? 1.6 : 1),
          ),
          child: Row(children: [
            Icon(icon, color: selected ? AppColors.teal : AppColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: selected ? AppColors.tealDark : AppColors.ink)),
                Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ]),
            ),
          ]),
        ),
      );
}

/// Petite étiquette « Sur place » / « Visioconférence ».
class ModeTag extends StatelessWidget {
  const ModeTag(this.appt, {super.key});
  final Appointment appt;

  @override
  Widget build(BuildContext context) {
    final video = appt.isVideo;
    final color = video ? AppColors.teal : AppColors.muted;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(video ? Icons.videocam_outlined : Icons.location_on_outlined, size: 14, color: color),
      const SizedBox(width: 5),
      Text(video ? 'Visioconférence' : 'Sur place',
          style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600)),
    ]);
  }
}

/// Bouton « Join Call » : ouvre la réunion Google Meet.
/// Désactivé tant que le médecin n'a pas ajouté le lien.
class JoinCallButton extends StatelessWidget {
  const JoinCallButton({super.key, required this.appt, this.style});
  final Appointment appt;
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: appt.hasMeetUrl ? 'Rejoindre la réunion Google Meet' : 'Lien Meet pas encore disponible',
        child: FilledButton.icon(
          style: style,
          onPressed: appt.hasMeetUrl ? () => openExternal(context, appt.meetUrl!) : null,
          icon: const Icon(Icons.videocam, size: 18),
          label: const Text('Join Call'),
        ),
      );
}

/// Médecin : crée / colle le lien Google Meet d'un rendez-vous en visio.
/// Renvoie le rendez-vous mis à jour, ou null si l'utilisateur ferme la fenêtre.
Future<Appointment?> askMeetLink(BuildContext context, Appointment appt) {
  final api = context.read<RdvApi>();
  final controller = TextEditingController(text: appt.meetUrl ?? '');
  String? error;
  var busy = false;

  return showDialog<Appointment>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Lien Google Meet'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Visioconférence avec ${appt.patientName} :\n'
                '1. créez une réunion Google Meet,\n'
                '2. collez ici son lien. Le patient la rejoindra avec « Join Call ».'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => openExternal(ctx, _meetNewUrl),
              icon: const Icon(Icons.add_link),
              label: const Text('Créer une réunion Meet'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Lien Meet',
                hintText: 'https://meet.google.com/abc-defg-hij',
                errorText: error,
                border: const OutlineInputBorder(),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Plus tard')),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    final url = controller.text.trim();
                    if (!isMeetUrl(url)) {
                      setState(() => error = 'Lien invalide. Exemple : https://meet.google.com/abc-defg-hij');
                      return;
                    }
                    setState(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      final next = await api.patchAppointment(appt.id, {'meetUrl': url});
                      if (ctx.mounted) Navigator.pop(ctx, next);
                    } catch (e) {
                      setState(() {
                        busy = false;
                        error = errorText(e);
                      });
                    }
                  },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    ),
  );
}
