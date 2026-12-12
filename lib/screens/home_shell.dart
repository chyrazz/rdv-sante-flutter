import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/user.dart';
import '../services/auth_provider.dart';
import '../services/feedback_store.dart';
import '../widgets/common.dart';
import 'doctor_appointments_screen.dart';
import 'doctor_dashboard_screen.dart';
import 'doctor_screens.dart';
import 'feedback_screens.dart';
import 'forum_screens.dart';
import 'patient_files_screen.dart';
import 'patient_record_screens.dart';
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
              (c, u, go) => DoctorAppointmentsScreen(user: u)),
          _Section('patients', 'Dossiers des patients', Icons.folder_shared_outlined,
              (c, u, go) => PatientFilesScreen(user: u)),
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
          _Section('record', 'Mon dossier médical', Icons.folder_shared_outlined,
              (c, u, go) => PatientRecordScreen(user: u)),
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

  Future<void> _logout() async {
    if (await confirm(context, 'Déconnexion', 'Se déconnecter de RDV Santé ?',
        action: 'Se déconnecter')) {
      if (mounted) await context.read<AuthProvider>().logout();
    }
  }

  Widget _nav(List<_Section> sections, {VoidCallback? afterSelect}) => _SideNav(
        user: widget.user,
        titles: [for (final s in sections) s.title],
        icons: [for (final s in sections) s.icon],
        index: _index,
        onSelect: (i) {
          setState(() => _index = i);
          afterSelect?.call();
        },
        onLogout: _logout,
      );

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    final current = sections[_index];
    final fb = context.watch<FeedbackStore>();
    final wide = MediaQuery.of(context).size.width >= 900;

    final content = KeyedSubtree(
      key: ValueKey('${widget.user.id}-${current.id}'),
      child: current.build(context, widget.user, _goTo),
    );

    if (wide) {
      // Grand écran : barre latérale fixe de 260 px + contenu centré (1100 px max).
      return Scaffold(
        body: Row(children: [
          SizedBox(width: 260, child: _nav(sections)),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1148),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 8),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                          current.title,
                          style: const TextStyle(
                              color: AppColors.inkStrong,
                              fontSize: 28,
                              height: 1.2,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (fb.syncing)
                        const SizedBox(
                            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ]),
                  ),
                  Expanded(child: content),
                ]),
              ),
            ),
          ),
        ]),
      );
    }

    // Mobile / fenêtre étroite : barre du haut + tiroir.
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
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        child: Builder(builder: (ctx) => _nav(sections, afterSelect: () => Navigator.pop(ctx))),
      ),
      body: content,
    );
  }
}

/// Barre latérale (équivalent de components/Sidebar.tsx) : logo, liens,
/// pied de page avec l'utilisateur et la déconnexion.
class _SideNav extends StatelessWidget {
  const _SideNav({
    required this.user,
    required this.titles,
    required this.icons,
    required this.index,
    required this.onSelect,
    required this.onLogout,
  });
  final AppUser user;
  final List<String> titles;
  final List<IconData> icons;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final space = user.isDoctor ? 'Espace médecin' : 'Espace patient';
    return Material(
      color: Colors.white,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(right: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 26, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset('assets/med.png', width: 44, height: 44),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('RDV Santé',
                        style: TextStyle(
                            color: AppColors.inkStrong, fontSize: 16, fontWeight: FontWeight.w800)),
                    Text(space,
                        style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  ]),
                ),
              ]),
              const SizedBox(height: 34),
              Expanded(
                child: ListView(padding: EdgeInsets.zero, children: [
                  for (var i = 0; i < titles.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _NavItem(
                        title: titles[i],
                        icon: icons[i],
                        active: i == index,
                        onTap: () => onSelect(i),
                      ),
                    ),
                ]),
              ),
              const Divider(),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: AppColors.tealSoft,
                    child: Text(
                      user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
                      style: const TextStyle(
                          color: AppColors.teal, fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.ink, fontWeight: FontWeight.w600, fontSize: 14)),
                      Text(space,
                          style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onLogout,
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('Se déconnecter'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.subtle,
                  side: const BorderSide(color: AppColors.inputBorder),
                  minimumSize: const Size(0, 42),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.title, required this.icon, required this.active, required this.onTap});
  final String title;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: active ? AppColors.tealSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          hoverColor: const Color(0xFFF1F5F9),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Icon(icon, size: 22, color: active ? AppColors.teal : AppColors.subtle),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: active ? AppColors.teal : AppColors.subtle,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}
