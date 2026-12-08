import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/appointment.dart';
import '../models/medication.dart';
import '../models/schedule.dart';
import '../models/stock.dart';
import '../models/user.dart';
import '../services/feedback_store.dart';
import '../services/rdv_api.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../models/feedback.dart';

// ============================================================================
// Tableau de bord
// ============================================================================

class _DashboardData {
  _DashboardData(this.appts, this.prescriptions, this.medications, this.stock);
  final List<Appointment> appts;
  final int prescriptions;
  final int medications;
  final StockOverview? stock; // null si indisponible
}

class DoctorDashboardScreen extends StatelessWidget {
  const DoctorDashboardScreen({super.key, required this.user, required this.goTo});
  final AppUser user;
  final void Function(String id) goTo;

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return LoadView<_DashboardData>(
      load: () async {
        final res = await Future.wait<dynamic>([
          api.appointments(),
          api.prescriptions(),
          api.medications(),
          api.stock().then<dynamic>((s) => s).catchError((_) => null),
        ]);
        return _DashboardData(
          res[0] as List<Appointment>,
          (res[1] as List).length,
          (res[2] as List).length,
          res[3] as StockOverview?,
        );
      },
      builder: (context, d, reload) {
        final today = isoDate(DateTime.now());
        final upcoming = d.appts.where((a) => a.status == ApptStatus.accepted && a.date.compareTo(today) >= 0).length;
        final pending = d.appts.where((a) => a.status == ApptStatus.pending).length;
        final done = d.appts.where((a) => a.status == ApptStatus.done).length;
        final stock = d.stock;
        final fb = context.watch<FeedbackStore>().items;
        final reviews = fb.where((f) => f.isReview && f.rating != null).toList();
        final avg = reviews.isEmpty
            ? null
            : reviews.map((f) => f.rating!).reduce((a, b) => a + b) / reviews.length;
        final openComplaints =
            fb.where((f) => !f.isReview && f.status != FbStatus.closed && f.status != FbStatus.resolved).length;

        return RefreshList(onRefresh: reload, children: [
          Text('Bonjour ${user.name}', style: Theme.of(context).textTheme.titleLarge),
          const SectionTitle('Rendez-vous'),
          KpiGrid(children: [
            KpiCard(label: 'À venir', value: '$upcoming', icon: Icons.event_available, color: AppColors.green, onTap: () => goTo('appointments')),
            KpiCard(label: 'En attente', value: '$pending', icon: Icons.hourglass_top, color: AppColors.amber, onTap: () => goTo('appointments')),
            KpiCard(label: 'Clôturés', value: '$done', icon: Icons.task_alt, color: AppColors.teal, onTap: () => goTo('appointments')),
          ]),
          const SectionTitle('Ordonnances & médicaments'),
          KpiGrid(children: [
            KpiCard(label: 'Ordonnances délivrées', value: '${d.prescriptions}', icon: Icons.description, onTap: () => goTo('prescriptions')),
            KpiCard(label: 'Catalogue médicaments', value: '${d.medications}', icon: Icons.medication, onTap: () => goTo('medications')),
          ]),
          if (stock != null) ...[
            const SectionTitle('Stock'),
            KpiGrid(children: [
              KpiCard(label: 'Références en stock', value: '${stock.kpis.totalItems}', icon: Icons.inventory_2, onTap: () => goTo('stock')),
              KpiCard(
                label: 'Alertes stock & ruptures',
                value: '${stock.kpis.lowStockCount + stock.kpis.outOfStockCount}',
                icon: Icons.warning_amber,
                color: AppColors.amber,
                onTap: () => goTo('stock'),
              ),
              KpiCard(label: 'Alertes péremption', value: '${stock.kpis.expiringCount}', icon: Icons.timer_outlined, color: AppColors.danger, onTap: () => goTo('stock')),
            ]),
          ],
          const SectionTitle('Retours patients'),
          KpiGrid(children: [
            KpiCard(label: 'Note moyenne', value: avg == null ? '—' : avg.toStringAsFixed(1), icon: Icons.star, color: AppColors.amber, onTap: () => goTo('feedbacks')),
            KpiCard(label: 'Réclamations à traiter', value: '$openComplaints', icon: Icons.report_problem_outlined, color: AppColors.danger, onTap: () => goTo('feedbacks')),
          ]),
        ]);
      },
    );
  }
}

// ============================================================================
// Profil & horaires
// ============================================================================

class DoctorProfileScreen extends StatelessWidget {
  const DoctorProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Column(children: const [
          TabBar(tabs: [Tab(text: 'Profil'), Tab(text: 'Horaires')]),
          Expanded(child: TabBarView(children: [_ProfileForm(), _ScheduleEditor()])),
        ]),
      );
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm();
  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> with AutomaticKeepAliveClientMixin {
  final _specialty = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _license = TextEditingController();
  final _price = TextEditingController();
  bool _busy = false;
  bool _loaded = false;

  @override
  bool get wantKeepAlive => true;

  void _fill(DoctorProfile p) {
    if (_loaded) return;
    _loaded = true;
    // « À renseigner » est la valeur par défaut posée à l'inscription.
    String clean(String v) => v == 'À renseigner' ? '' : v;
    _specialty.text = clean(p.specialty);
    _address.text = p.address;
    _city.text = clean(p.city);
    _license.text = p.licenseNumber;
    _price.text = p.price == 0 ? '' : p.price.toString();
  }

  Future<void> _save() async {
    final price = double.tryParse(_price.text.replaceAll(',', '.'));
    if ([_specialty, _address, _city, _license].any((c) => c.text.trim().isEmpty)) {
      showSnack(context, 'Veuillez remplir tous les champs obligatoires.', error: true);
      return;
    }
    if (price == null || price < 0) {
      showSnack(context, 'Le prix de consultation est invalide.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<RdvApi>().saveDoctorProfile(
            specialty: _specialty.text.trim(),
            address: _address.text.trim(),
            city: _city.text.trim(),
            licenseNumber: _license.text.trim(),
            price: price,
          );
      if (mounted) showSnack(context, 'Profil mis à jour avec succès.');
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return LoadView<DoctorProfile>(
      load: context.read<RdvApi>().doctorProfile,
      builder: (context, profile, reload) {
        _fill(profile);
        return ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _specialty, decoration: const InputDecoration(labelText: 'Spécialité *')),
          const SizedBox(height: 12),
          TextField(controller: _license, decoration: const InputDecoration(labelText: 'N° d\'ordre / licence *')),
          const SizedBox(height: 12),
          TextField(controller: _address, decoration: const InputDecoration(labelText: 'Adresse du cabinet *')),
          const SizedBox(height: 12),
          TextField(controller: _city, decoration: const InputDecoration(labelText: 'Ville *')),
          const SizedBox(height: 12),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Prix de la consultation (DT) *'),
          ),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _save, label: 'Enregistrer', icon: Icons.save),
        ]);
      },
    );
  }
}

class _ScheduleEditor extends StatefulWidget {
  const _ScheduleEditor();
  @override
  State<_ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<_ScheduleEditor> with AutomaticKeepAliveClientMixin {
  WeeklySchedule? _s;
  bool _busy = false;

  @override
  bool get wantKeepAlive => true;

  Future<String?> _pickTime(String initial) async {
    final parts = isTime(initial) ? initial.split(':') : ['9', '0'];
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return null;
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _save() async {
    final s = _s!;
    final err = validateSchedule(s);
    if (err != null) {
      showSnack(context, err, error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await context.read<RdvApi>().saveSchedule(s);
      if (!mounted) return;
      setState(() => _s = res.schedule);
      showSnack(
        context,
        res.outsideCount > 0
            ? 'Horaires enregistrés. ${res.outsideCount} rendez-vous à venir sont hors de ces horaires.'
            : 'Horaires enregistrés.',
      );
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return LoadView<WeeklySchedule>(
      load: context.read<RdvApi>().schedule,
      builder: (context, loaded, reload) {
        final s = _s ??= loaded.copy();
        return ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<int>(
            initialValue: s.slotMinutes,
            decoration: const InputDecoration(labelText: 'Durée d\'un créneau'),
            items: [for (final m in slotDurations) DropdownMenuItem(value: m, child: Text('$m minutes'))],
            onChanged: (v) => setState(() => s.slotMinutes = v ?? 30),
          ),
          const SizedBox(height: 12),
          for (final wd in weekdayOrder)
            AppCard(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(weekdayLabel[wd]),
                    value: s.days[wd].enabled,
                    onChanged: (v) => setState(() {
                      s.days[wd].enabled = v;
                      if (v && s.days[wd].ranges.isEmpty) {
                        s.days[wd].ranges = [TimeRange('09:00', '12:00'), TimeRange('14:00', '17:00')];
                      }
                    }),
                  ),
                  if (s.days[wd].enabled) ...[
                    for (var i = 0; i < s.days[wd].ranges.length; i++)
                      Row(children: [
                        OutlinedButton(
                          onPressed: () async {
                            final t = await _pickTime(s.days[wd].ranges[i].start);
                            if (t != null) setState(() => s.days[wd].ranges[i].start = t);
                          },
                          child: Text(s.days[wd].ranges[i].start),
                        ),
                        const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('→')),
                        OutlinedButton(
                          onPressed: () async {
                            final t = await _pickTime(s.days[wd].ranges[i].end);
                            if (t != null) setState(() => s.days[wd].ranges[i].end = t);
                          },
                          child: Text(s.days[wd].ranges[i].end),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(() => s.days[wd].ranges.removeAt(i)),
                        ),
                      ]),
                    if (s.days[wd].ranges.length < maxRangesPerDay)
                      TextButton.icon(
                        onPressed: () => setState(() => s.days[wd].ranges.add(TimeRange('09:00', '12:00'))),
                        icon: const Icon(Icons.add),
                        label: const Text('Ajouter une plage'),
                      ),
                  ],
                ]),
              ),
            ),
          const SectionTitle('Congés / jours fermés'),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final d in s.daysOff)
              InputChip(label: Text(formatShortDate(d)), onDeleted: () => setState(() => s.daysOff.remove(d))),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Ajouter'),
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: now,
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 365)),
                );
                if (picked != null) {
                  final iso = isoDate(picked);
                  if (!s.daysOff.contains(iso)) setState(() => s.daysOff = [...s.daysOff, iso]..sort());
                }
              },
            ),
          ]),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _save, label: 'Enregistrer les horaires', icon: Icons.save),
        ]);
      },
    );
  }
}

// ============================================================================
// Médicaments (catalogue)
// ============================================================================

class MedicationsScreen extends StatefulWidget {
  const MedicationsScreen({super.key});
  @override
  State<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends State<MedicationsScreen> {
  String _q = '';
  int _reloadKey = 0;

  Future<void> _edit([Medication? m]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: _MedicationForm(medication: m),
      ),
    );
    if (saved == true) setState(() => _reloadKey++);
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Médicament'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            decoration: const InputDecoration(hintText: 'Rechercher', prefixIcon: Icon(Icons.search), isDense: true),
            onSubmitted: (v) => setState(() => _q = v),
            onChanged: (v) {
              if (v.isEmpty && _q.isNotEmpty) setState(() => _q = '');
            },
          ),
        ),
        Expanded(
          child: LoadView<List<Medication>>(
            key: ValueKey('$_q-$_reloadKey'),
            load: () => api.medications(q: _q),
            builder: (context, list, reload) => list.isEmpty
                ? RefreshList(onRefresh: reload, children: const [
                    SizedBox(height: 80),
                    EmptyState(icon: Icons.medication_outlined, text: 'Aucun médicament.'),
                  ])
                : RefreshList(onRefresh: reload, padding: const EdgeInsets.fromLTRB(16, 8, 16, 80), children: [
                    for (final m in list)
                      AppCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text('${m.name}${m.dosage.isNotEmpty ? ' · ${m.dosage}' : ''}'),
                          subtitle: Text([
                            if (m.genericName.isNotEmpty) m.genericName,
                            medicationForms[m.form] ?? m.form,
                            m.category,
                          ].join(' · ')),
                          trailing: m.requiresPrescription ? const Icon(Icons.assignment_late_outlined) : null,
                          onTap: () => _edit(m),
                          onLongPress: () async {
                            if (!await confirm(context, 'Supprimer', 'Supprimer « ${m.name} » du catalogue ?',
                                action: 'Supprimer', danger: true)) {
                    return;
                  }
                            try {
                              await api.deleteMedication(m.id);
                              reload();
                            } catch (e) {
                              if (context.mounted) showSnack(context, errorText(e), error: true);
                            }
                          },
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text('Appui sur une ligne pour modifier, appui long pour supprimer.',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
                    ),
                  ]),
          ),
        ),
      ]),
    );
  }
}

class _MedicationForm extends StatefulWidget {
  const _MedicationForm({this.medication});
  final Medication? medication;
  @override
  State<_MedicationForm> createState() => _MedicationFormState();
}

class _MedicationFormState extends State<_MedicationForm> {
  late final _name = TextEditingController(text: widget.medication?.name);
  late final _generic = TextEditingController(text: widget.medication?.genericName);
  late final _dosage = TextEditingController(text: widget.medication?.dosage);
  late final _category = TextEditingController(text: widget.medication?.category ?? 'Général');
  late final _maker = TextEditingController(text: widget.medication?.manufacturer);
  late final _contra = TextEditingController(text: widget.medication?.contraindications.join('\n'));
  late final _side = TextEditingController(text: widget.medication?.sideEffects.join('\n'));
  late String _form = widget.medication?.form ?? 'TABLET';
  late bool _rx = widget.medication?.requiresPrescription ?? false;
  bool _busy = false;

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      showSnack(context, 'Le nom du médicament est requis (minimum 2 caractères).', error: true);
      return;
    }
    final body = {
      'name': _name.text.trim(),
      'genericName': _generic.text.trim(),
      'form': _form,
      'dosage': _dosage.text.trim(),
      'category': _category.text.trim(),
      'manufacturer': _maker.text.trim(),
      'requiresPrescription': _rx,
      'contraindications': _contra.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
      'sideEffects': _side.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
    };
    setState(() => _busy = true);
    try {
      final api = context.read<RdvApi>();
      if (widget.medication == null) {
        await api.createMedication(body);
      } else {
        await api.updateMedication(widget.medication!.id, body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
          Text(widget.medication == null ? 'Nouveau médicament' : 'Modifier le médicament',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom *')),
          const SizedBox(height: 8),
          TextField(controller: _generic, decoration: const InputDecoration(labelText: 'Nom générique (DCI)')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _dosage, decoration: const InputDecoration(labelText: 'Dosage (500 mg)'))),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _form,
                decoration: const InputDecoration(labelText: 'Forme'),
                items: [for (final e in medicationForms.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => _form = v ?? 'TABLET'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          TextField(controller: _category, decoration: const InputDecoration(labelText: 'Catégorie')),
          const SizedBox(height: 8),
          TextField(controller: _maker, decoration: const InputDecoration(labelText: 'Fabricant')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sur ordonnance uniquement'),
            value: _rx,
            onChanged: (v) => setState(() => _rx = v),
          ),
          TextField(
            controller: _contra,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Contre-indications (une par ligne)'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _side,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Effets secondaires (un par ligne)'),
          ),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _save, label: 'Enregistrer', icon: Icons.save),
        ]),
      );
}

// ============================================================================
// Création d'une ordonnance
// ============================================================================

class _DraftItem {
  _DraftItem(this.medication);
  final Medication medication;
  final dosage = TextEditingController();
  final frequency = TextEditingController(text: '1 fois par jour');
  final days = TextEditingController(text: '7');
  final instructions = TextEditingController();
}

class CreatePrescriptionScreen extends StatefulWidget {
  const CreatePrescriptionScreen({super.key, required this.appointment});
  final Appointment appointment;
  @override
  State<CreatePrescriptionScreen> createState() => _CreatePrescriptionScreenState();
}

class _CreatePrescriptionScreenState extends State<CreatePrescriptionScreen> {
  final List<_DraftItem> _items = [];
  late DateTime _validUntil = DateTime.now().add(const Duration(days: 90));
  bool _busy = false;

  Future<void> _addMedication() async {
    final api = context.read<RdvApi>();
    final picked = await showModalBottomSheet<Medication>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _MedicationPicker(api: api),
    );
    if (picked != null) {
      setState(() => _items.add(_DraftItem(picked)..dosage.text = picked.dosage));
    }
  }

  Future<void> _save() async {
    if (_items.isEmpty) {
      showSnack(context, 'L\'ordonnance doit contenir au moins un médicament.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<RdvApi>().createPrescription(
        appointmentId: widget.appointment.id,
        validUntil: _validUntil,
        items: [
          for (final it in _items)
            {
              'medicationId': it.medication.id,
              'dosage': it.dosage.text.trim(),
              'frequency': it.frequency.text.trim(),
              'durationDays': int.tryParse(it.days.text) ?? 7,
              'instructions': it.instructions.text.trim(),
            },
        ],
      );
      if (!mounted) return;
      showSnack(context, 'Ordonnance enregistrée.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Nouvelle ordonnance')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          AppCard(
            child: ListTile(
              leading: const Icon(Icons.person),
              title: Text(widget.appointment.patientName),
              subtitle: Text('${formatShortDate(widget.appointment.date)} à ${widget.appointment.time} · ${widget.appointment.reason}'),
            ),
          ),
          const SectionTitle('Médicaments'),
          for (var i = 0; i < _items.length; i++)
            AppCard(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text(_items[i].medication.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                    IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _items.removeAt(i))),
                  ]),
                  Row(children: [
                    Expanded(child: TextField(controller: _items[i].dosage, decoration: const InputDecoration(labelText: 'Dosage', isDense: true))),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: _items[i].days,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Jours', isDense: true),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  TextField(controller: _items[i].frequency, decoration: const InputDecoration(labelText: 'Fréquence', isDense: true)),
                  const SizedBox(height: 8),
                  TextField(controller: _items[i].instructions, decoration: const InputDecoration(labelText: 'Instructions', isDense: true)),
                ]),
              ),
            ),
          OutlinedButton.icon(onPressed: _addMedication, icon: const Icon(Icons.add), label: const Text('Ajouter un médicament')),
          const SectionTitle('Validité'),
          OutlinedButton.icon(
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _validUntil,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 730)),
              );
              if (d != null) setState(() => _validUntil = d);
            },
            icon: const Icon(Icons.event),
            label: Text('Valable jusqu\'au ${formatShortDate(isoDate(_validUntil))}'),
          ),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _save, label: 'Enregistrer l\'ordonnance', icon: Icons.save),
        ]),
      );
}

class _MedicationPicker extends StatefulWidget {
  const _MedicationPicker({required this.api});
  final RdvApi api;
  @override
  State<_MedicationPicker> createState() => _MedicationPickerState();
}

class _MedicationPickerState extends State<_MedicationPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  autofocus: true,
                  decoration: const InputDecoration(hintText: 'Rechercher un médicament', prefixIcon: Icon(Icons.search)),
                  onSubmitted: (v) => setState(() => _q = v),
                ),
              ),
              Expanded(
                child: LoadView<List<Medication>>(
                  key: ValueKey(_q),
                  load: () => widget.api.medications(q: _q),
                  builder: (context, list, _) => list.isEmpty
                      ? const EmptyState(icon: Icons.medication_outlined, text: 'Aucun résultat.')
                      : ListView(children: [
                          for (final m in list)
                            ListTile(
                              title: Text(m.name),
                              subtitle: Text([m.dosage, m.genericName].where((s) => s.isNotEmpty).join(' · ')),
                              onTap: () => Navigator.pop(context, m),
                            ),
                        ]),
                ),
              ),
            ]),
          ),
        ),
      );
}
