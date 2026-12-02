import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user.dart';
import '../services/auth_provider.dart';
import '../services/feedback_store.dart';
import '../widgets/common.dart';
import 'doctor_screens.dart';
import 'feedback_screens.dart';
import 'forum_screens.dart';
import 'patient_screens.dart';
import 'prescription_screens.dart';
import 'stock_screens.dart';

class _Section {
  const _Section(this.id, this.title, this.icon, this.build);
  final String id;
  final String title;
  final IconData icon;
  final Widget Function(BuildContext, AppUser, void Function(String id) goTo) build;
}

/// Cadre commun : menu latéral différent pour le patient et le médecin
/// (équivalent de components/Sidebar.tsx).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});
  final AppUser user;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  List<_Section> get _sections => widget.user.isDoctor
      ? [
          _Section('dashboard', 'Tableau de bord', Icons.dashboard_outlined,
              (c, u, go) => DoctorDashboardScreen(user: u, goTo: go)),
          _Section('profile', 'Profil & horaires', Icons.badge_outlined,
              (c, u, go) => const DoctorProfileScreen()),
          _Section('appointments', 'Rendez-vous patients', Icons.event_note_outlined,
              (c, u, go) => AppointmentsScreen(user: u)),
          _Section('prescriptions', 'Ordonnances', Icons.description_outlined,
              (c, u, go) => PrescriptionsScreen(user: u)),
          _Section('medications', 'Médicaments', Icons.medication_outlined,
              (c, u, go) => const MedicationsScreen()),
          _Section('stock', 'Gestion du stock', Icons.inventory_2_outlined,
              (c, u, go) => const StockScreen()),
          _Section('feedbacks', 'Réclamations & feedback', Icons.rate_review_outlined,
              (c, u, go) => FeedbackHomeScreen(user: u)),
          _Section('forum', 'Forum patients', Icons.forum_outlined,
              (c, u, go) => ForumListScreen(user: u)),
        ]
      : [
          _Section('doctors', 'Médecins', Icons.search,
              (c, u, go) => const DoctorsScreen()),
          _Section('appointments', 'Mes rendez-vous', Icons.event_note_outlined,
              (c, u, go) => AppointmentsScreen(user: u)),
          _Section('prescriptions', 'Mes ordonnances', Icons.description_outlined,
              (c, u, go) => PrescriptionsScreen(user: u)),
          _Section('feedbacks', 'Mes réclamations & feedback', Icons.rate_review_outlined,
              (c, u, go) => FeedbackHomeScreen(user: u)),
          _Section('forum', 'Forum patients', Icons.forum_outlined,
              (c, u, go) => ForumListScreen(user: u)),
        ];

  void _goTo(String id) {
    final i = _sections.indexWhere((s) => s.id == id);
    if (i >= 0) setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    final current = sections[_index];
    final fb = context.watch<FeedbackStore>();

    return Scaffold(
      appBar: AppBar(
        title: Text(current.title),
        actions: [
          if (fb.syncing)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(children: [
            ListTile(
              leading: CircleAvatar(
                child: Text(widget.user.name.isEmpty ? '?' : widget.user.name[0].toUpperCase()),
              ),
              title: Text(widget.user.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(widget.user.isDoctor ? 'Espace médecin' : 'Espace patient'),
            ),
            const Divider(),
            Expanded(
              child: ListView(children: [
                for (var i = 0; i < sections.length; i++)
                  ListTile(
                    leading: Icon(sections[i].icon),
                    title: Text(sections[i].title),
                    selected: i == _index,
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _index = i);
                    },
                  ),
              ]),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Se déconnecter'),
              onTap: () async {
                Navigator.pop(context);
                if (await confirm(context, 'Déconnexion', 'Se déconnecter de RDV Santé ?',
                    action: 'Se déconnecter')) {
                  if (context.mounted) await context.read<AuthProvider>().logout();
                }
              },
            ),
          ]),
        ),
      ),
      body: KeyedSubtree(
        key: ValueKey('${widget.user.id}-${current.id}'),
        child: current.build(context, widget.user, _goTo),
      ),
    );
  }
}
