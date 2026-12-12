import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/theme.dart';
import '../models/patient_record.dart';
import '../models/user.dart';
import '../services/patient_record_store.dart';
import '../services/rdv_api.dart';
import '../widgets/common.dart';

const _uuid = Uuid();

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// ============================================================================
// Patient : « Mon dossier médical » (formulaire)
// ============================================================================

class PatientRecordScreen extends StatefulWidget {
  const PatientRecordScreen({super.key, required this.user});
  final AppUser user;

  @override
  State<PatientRecordScreen> createState() => _PatientRecordScreenState();
}

class _PatientRecordScreenState extends State<PatientRecordScreen> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _height = TextEditingController();
  final _weight = TextEditingController();
  final _otherChronic = TextEditingController();
  final _allergies = TextEditingController();
  final _meds = TextEditingController();
  final _family = TextEditingController();
  final _emName = TextEditingController();
  final _emPhone = TextEditingController();

  String _birthDate = '';
  String _sex = '';
  String _blood = '';
  String _smoker = '';
  bool? _hasChronic;
  bool? _hadSurgeries;
  final Set<String> _chronic = {};
  List<Surgery> _surgeries = [];

  bool _busy = false;
  bool _dirty = false;
  late final PatientRecordStore _store;

  @override
  void initState() {
    super.initState();
    _store = context.read<PatientRecordStore>();
    _fill(_store.record);
    _store.addListener(_onStore);
    _store.sync(); // récupère la version du serveur si rien n'est en attente
  }

  @override
  void dispose() {
    _store.removeListener(_onStore);
    for (final c in [
      _first, _last, _phone, _height, _weight, _otherChronic, //
      _allergies, _meds, _family, _emName, _emPhone,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Le serveur a renvoyé une version : on remplit le formulaire si l'utilisateur
  /// n'a encore rien modifié.
  void _onStore() {
    if (!_dirty && !_busy && mounted) setState(() => _fill(_store.record));
  }

  void _fill(PatientRecord? r) {
    if (r == null) {
      // Pré-remplissage à partir du nom du compte.
      if (_first.text.isEmpty && _last.text.isEmpty) {
        final parts = widget.user.name.trim().split(RegExp(r'\s+'));
        _first.text = parts.first;
        _last.text = parts.length > 1 ? parts.sublist(1).join(' ') : '';
      }
      return;
    }
    _first.text = r.firstName;
    _last.text = r.lastName;
    _phone.text = r.phone;
    _height.text = r.heightCm == null ? '' : _num(r.heightCm!);
    _weight.text = r.weightKg == null ? '' : _num(r.weightKg!);
    _otherChronic.text = r.otherChronic;
    _allergies.text = r.allergies;
    _meds.text = r.currentMedications;
    _family.text = r.familyHistory;
    _emName.text = r.emergencyName;
    _emPhone.text = r.emergencyPhone;
    _birthDate = r.birthDate;
    _sex = r.sex;
    _blood = r.bloodGroup;
    _smoker = r.smoker;
    _hasChronic = r.hasChronic;
    _hadSurgeries = r.hadSurgeries;
    _chronic
      ..clear()
      ..addAll(r.chronicDiseases);
    _surgeries = [
      for (final s in r.surgeries) Surgery(id: s.id, name: s.name, date: s.date, notes: s.notes),
    ];
  }

  static String _num(double v) => v % 1 == 0 ? v.toInt().toString() : v.toString();

  void _touch(VoidCallback fn) => setState(() {
        _dirty = true;
        fn();
      });

  PatientRecord _build() => PatientRecord(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        birthDate: _birthDate,
        sex: _sex,
        phone: _phone.text.trim(),
        bloodGroup: _blood,
        heightCm: double.tryParse(_height.text.replaceAll(',', '.')),
        weightKg: double.tryParse(_weight.text.replaceAll(',', '.')),
        hasChronic: _hasChronic,
        chronicDiseases: kChronicDiseases.where(_chronic.contains).toList(),
        otherChronic: _otherChronic.text.trim(),
        allergies: _allergies.text.trim(),
        currentMedications: _meds.text.trim(),
        hadSurgeries: _hadSurgeries,
        surgeries: [
          for (final s in _surgeries) Surgery(id: s.id, name: s.name.trim(), date: s.date, notes: s.notes.trim()),
        ],
        familyHistory: _family.text.trim(),
        smoker: _smoker,
        emergencyName: _emName.text.trim(),
        emergencyPhone: _emPhone.text.trim(),
      );

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_birthDate) ?? DateTime(now.year - 30, 1, 1);
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 120),
      lastDate: now,
      helpText: 'Date de naissance',
    );
    if (d != null) _touch(() => _birthDate = _iso(d));
  }

  Future<void> _save() async {
    final rec = _build();
    setState(() => _busy = true);
    try {
      await _store.save(rec);
      if (!mounted) return;
      setState(() => _dirty = false);
      showSnack(context, 'Dossier médical enregistré.');
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<PatientRecordStore>();
    final draft = _build();
    final age = draft.age;
    final saved = store.record;

    return ListView(padding: const EdgeInsets.all(16), children: [
      // --- En-tête : avancement + état de synchronisation
      AppCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Ce dossier est partagé avec vos médecins.',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.inkStrong)),
            const SizedBox(height: 4),
            const Text(
              'Plus il est complet, mieux votre médecin peut vous soigner. '
              'Seuls les médecins avec qui vous avez un rendez-vous peuvent le consulter.',
              style: TextStyle(color: AppColors.muted, fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: draft.completion,
                    minHeight: 8,
                    backgroundColor: AppColors.slateSoft,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text('${(draft.completion * 100).round()} %',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 10),
            if (store.syncing)
              const StatusChip('Synchronisation…', color: AppColors.teal)
            else if (saved == null)
              const StatusChip('Pas encore enregistré', color: AppColors.muted)
            else if (saved.pending)
              const StatusChip('Enregistré sur l\'appareil · en attente d\'envoi',
                  color: AppColors.amber, background: AppColors.amberSoft)
            else
              const StatusChip('Synchronisé avec le serveur',
                  color: AppColors.green, background: AppColors.greenSoft),
            if (store.lastError != null) ...[
              const SizedBox(height: 8),
              Text(store.lastError!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
          ]),
        ),
      ),

      // --- Identité
      const SectionTitle('Identité'),
      _section([
        _twoCols(
          TextField(
              controller: _first,
              onChanged: (_) => _touch(() {}),
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Prénom *')),
          TextField(
              controller: _last,
              onChanged: (_) => _touch(() {}),
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nom *')),
        ),
        _gap,
        _twoCols(
          _DateField(
            label: 'Date de naissance *',
            value: _birthDate,
            onTap: _pickBirth,
            helper: age == null ? null : '$age ans',
          ),
          TextField(
              controller: _phone,
              onChanged: (_) => _touch(() {}),
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Téléphone')),
        ),
        _gap,
        const _Label('Sexe'),
        Wrap(spacing: 8, children: [
          for (final o in const [('F', 'Femme'), ('M', 'Homme')])
            ChoiceChip(
              label: Text(o.$2),
              selected: _sex == o.$1,
              onSelected: (v) => _touch(() => _sex = v ? o.$1 : ''),
            ),
        ]),
      ]),

      // --- Informations physiques
      const SectionTitle('Informations physiques'),
      _section([
        const _Label('Groupe sanguin'),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final g in kBloodGroups)
            ChoiceChip(
              label: Text(g),
              selected: _blood == g,
              onSelected: (v) => _touch(() => _blood = v ? g : ''),
            ),
        ]),
        _gap,
        _twoCols(
          TextField(
              controller: _height,
              onChanged: (_) => _touch(() {}),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Taille (cm)')),
          TextField(
              controller: _weight,
              onChanged: (_) => _touch(() {}),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Poids (kg)')),
        ),
        if (draft.bmi != null) ...[
          _gap,
          Text('IMC : ${draft.bmi!.toStringAsFixed(1)}',
              style: const TextStyle(color: AppColors.muted, fontSize: 13.5)),
        ],
        _gap,
        const _Label('Tabagisme'),
        Wrap(spacing: 8, children: [
          for (final o in const [('NO', 'Non-fumeur'), ('FORMER', 'Ancien fumeur'), ('YES', 'Fumeur')])
            ChoiceChip(
              label: Text(o.$2),
              selected: _smoker == o.$1,
              onSelected: (v) => _touch(() => _smoker = v ? o.$1 : ''),
            ),
        ]),
      ]),

      // --- Maladies chroniques
      const SectionTitle('Maladies chroniques'),
      _section([
        const _Label('Avez-vous une ou plusieurs maladies chroniques ?'),
        _YesNo(value: _hasChronic, onChanged: (v) => _touch(() => _hasChronic = v)),
        if (_hasChronic == true) ...[
          _gap,
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final d in kChronicDiseases)
              FilterChip(
                label: Text(d),
                selected: _chronic.contains(d),
                onSelected: (v) => _touch(() => v ? _chronic.add(d) : _chronic.remove(d)),
              ),
          ]),
          _gap,
          TextField(
            controller: _otherChronic,
            onChanged: (_) => _touch(() {}),
            decoration: const InputDecoration(
              labelText: 'Autre(s) maladie(s)',
              helperText: 'Séparez-les par une virgule',
            ),
          ),
        ],
      ]),

      // --- Opérations
      const SectionTitle('Opérations chirurgicales'),
      _section([
        const _Label('Avez-vous déjà été opéré(e) ?'),
        _YesNo(
          value: _hadSurgeries,
          onChanged: (v) => _touch(() {
            _hadSurgeries = v;
            if (v && _surgeries.isEmpty) _surgeries.add(Surgery(id: _uuid.v4()));
          }),
        ),
        if (_hadSurgeries == true) ...[
          _gap,
          for (final s in _surgeries)
            _SurgeryTile(
              key: ValueKey(s.id),
              surgery: s,
              onChanged: () => _touch(() {}),
              onDelete: () => _touch(() => _surgeries.removeWhere((x) => x.id == s.id)),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _touch(() => _surgeries.add(Surgery(id: _uuid.v4()))),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter une opération'),
            ),
          ),
        ],
      ]),

      // --- Allergies / traitements / famille
      const SectionTitle('Allergies et traitements'),
      _section([
        TextField(
          controller: _allergies,
          onChanged: (_) => _touch(() {}),
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Allergies',
            helperText: 'Médicaments, aliments, latex… (écrivez « Aucune » si aucune)',
          ),
        ),
        _gap,
        TextField(
          controller: _meds,
          onChanged: (_) => _touch(() {}),
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Traitements en cours',
            helperText: 'Médicaments pris actuellement, avec la dose si possible',
          ),
        ),
        _gap,
        TextField(
          controller: _family,
          onChanged: (_) => _touch(() {}),
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Antécédents familiaux',
            helperText: 'Diabète, cancer, maladie cardiaque chez vos proches…',
          ),
        ),
      ]),

      // --- Contact d'urgence
      const SectionTitle('Personne à prévenir en cas d\'urgence'),
      _section([
        _twoCols(
          TextField(
              controller: _emName,
              onChanged: (_) => _touch(() {}),
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nom')),
          TextField(
              controller: _emPhone,
              onChanged: (_) => _touch(() {}),
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Téléphone')),
        ),
      ]),

      const SizedBox(height: 16),
      BusyButton(
        busy: _busy,
        onPressed: _dirty || saved == null ? _save : null,
        label: 'Enregistrer mon dossier',
        icon: Icons.save,
      ),
      const SizedBox(height: 24),
    ]);
  }

  static const _gap = SizedBox(height: 12);

  Widget _section(List<Widget> children) => AppCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      );

  /// Deux champs côte à côte (empilés sur écran étroit).
  Widget _twoCols(Widget a, Widget b) => LayoutBuilder(
        builder: (context, box) => box.maxWidth < 420
            ? Column(children: [a, const SizedBox(height: 12), b])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: a),
                const SizedBox(width: 12),
                Expanded(child: b),
              ]),
      );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(
                color: AppColors.subtle, fontSize: 13.5, fontWeight: FontWeight.w600)),
      );
}

class _YesNo extends StatelessWidget {
  const _YesNo({required this.value, required this.onChanged});
  final bool? value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, children: [
        ChoiceChip(
            label: const Text('Oui'), selected: value == true, onSelected: (_) => onChanged(true)),
        ChoiceChip(
            label: const Text('Non'), selected: value == false, onSelected: (_) => onChanged(false)),
      ]);
}

/// Champ date en lecture seule : un tap ouvre le calendrier.
class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.value, required this.onTap, this.helper});
  final String label;
  final String value;
  final VoidCallback onTap;
  final String? helper;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            suffixIcon: const Icon(Icons.calendar_today, size: 18),
          ),
          child: Text(
            value.isEmpty ? 'Choisir une date' : formatShortDate(value),
            style: TextStyle(color: value.isEmpty ? AppColors.muted : AppColors.ink),
          ),
        ),
      );
}

class _SurgeryTile extends StatefulWidget {
  const _SurgeryTile(
      {super.key, required this.surgery, required this.onChanged, required this.onDelete});
  final Surgery surgery;
  final VoidCallback onChanged;
  final VoidCallback onDelete;

  @override
  State<_SurgeryTile> createState() => _SurgeryTileState();
}

class _SurgeryTileState extends State<_SurgeryTile> {
  late final _name = TextEditingController(text: widget.surgery.name);
  late final _notes = TextEditingController(text: widget.surgery.notes);

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(widget.surgery.date) ?? now,
      firstDate: DateTime(1920),
      lastDate: now,
      helpText: 'Date de l\'opération',
    );
    if (d != null) {
      setState(() => widget.surgery.date = _iso(d));
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(children: [
              TextField(
                controller: _name,
                onChanged: (v) {
                  widget.surgery.name = v;
                  widget.onChanged();
                },
                decoration: const InputDecoration(labelText: 'Opération (ex. appendicite) *'),
              ),
              const SizedBox(height: 10),
              _DateField(label: 'Date de l\'opération *', value: widget.surgery.date, onTap: _pickDate),
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                onChanged: (v) {
                  widget.surgery.notes = v;
                  widget.onChanged();
                },
                decoration: const InputDecoration(labelText: 'Précisions (hôpital, complications…)'),
              ),
            ]),
          ),
          IconButton(
            tooltip: 'Supprimer',
            onPressed: widget.onDelete,
            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
          ),
        ]),
      );
}

// ============================================================================
// Médecin : consultation de la fiche d'un patient (lecture seule)
// ============================================================================

/// Contenu « fiche patient » (lecture seule), chargé depuis le serveur.
class PatientRecordTab extends StatelessWidget {
  const PatientRecordTab({super.key, required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context) => LoadView<PatientRecord?>(
        load: () => context.read<RdvApi>().doctorViewPatientRecord(patientId),
        builder: (context, record, reload) => record == null
            ? RefreshList(onRefresh: reload, children: const [
                SizedBox(height: 60),
                EmptyState(
                  icon: Icons.folder_off_outlined,
                  text: 'Ce patient n\'a pas encore rempli sa fiche médicale.',
                ),
              ])
            : RefreshList(onRefresh: reload, children: [PatientRecordView(record: record)]),
      );
}

/// Présentation lisible d'un dossier (utilisée par le médecin).
class PatientRecordView extends StatelessWidget {
  const PatientRecordView({super.key, required this.record});
  final PatientRecord record;

  static String _smokerLabel(String s) => switch (s) {
        'NO' => 'Non-fumeur',
        'FORMER' => 'Ancien fumeur',
        'YES' => 'Fumeur',
        _ => '',
      };

  @override
  Widget build(BuildContext context) {
    final r = record;
    final age = r.age;
    final chronic = r.allChronic;

    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: 140,
                child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13.5))),
            Expanded(
              child: Text(value.trim().isEmpty ? 'Non renseigné' : value,
                  style: TextStyle(
                      fontSize: 14.5,
                      color: value.trim().isEmpty ? AppColors.muted : AppColors.ink)),
            ),
          ]),
        );

    Widget card(String title, List<Widget> children) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionTitle(title),
          AppCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
            ),
          ),
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AppCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.tealSoft,
              child: Text(
                r.fullName.isEmpty ? '?' : r.fullName[0].toUpperCase(),
                style: const TextStyle(
                    color: AppColors.teal, fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.fullName,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.inkStrong)),
                Text([
                  if (age != null) '$age ans',
                  if (r.sex == 'F') 'Femme',
                  if (r.sex == 'M') 'Homme',
                  if (r.bloodGroup.isNotEmpty) 'Groupe ${r.bloodGroup}',
                ].join(' · '),
                    style: const TextStyle(color: AppColors.muted)),
              ]),
            ),
          ]),
        ),
      ),
      if (r.allergies.trim().isNotEmpty && r.allergies.trim().toLowerCase() != 'aucune') ...[
        const SizedBox(height: 8),
        AppCard(
          color: AppColors.dangerSoft,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.warning_amber_rounded, color: AppColors.danger),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Allergies : ${r.allergies}',
                    style: const TextStyle(
                        color: AppColors.danger, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ),
      ],
      card('Identité', [
        row('Date de naissance',
            r.birthDate.isEmpty ? '' : '${formatShortDate(r.birthDate)}${age == null ? '' : ' ($age ans)'}'),
        row('Téléphone', r.phone),
        row('Taille', r.heightCm == null ? '' : '${r.heightCm!.toStringAsFixed(r.heightCm! % 1 == 0 ? 0 : 1)} cm'),
        row('Poids', r.weightKg == null ? '' : '${r.weightKg!.toStringAsFixed(r.weightKg! % 1 == 0 ? 0 : 1)} kg'),
        if (r.bmi != null) row('IMC', r.bmi!.toStringAsFixed(1)),
        row('Tabagisme', _smokerLabel(r.smoker)),
      ]),
      card('Maladies chroniques', [
        if (r.hasChronic == null)
          const Text('Non renseigné', style: TextStyle(color: AppColors.muted))
        else if (chronic.isEmpty)
          const Text('Aucune maladie chronique déclarée.')
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in chronic) StatusChip(c, color: AppColors.teal),
          ]),
      ]),
      card('Opérations chirurgicales', [
        if (r.hadSurgeries == null)
          const Text('Non renseigné', style: TextStyle(color: AppColors.muted))
        else if (r.surgeries.isEmpty)
          const Text('Aucune opération déclarée.')
        else
          for (final s in r.surgeries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.healing_outlined, size: 18, color: AppColors.teal),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(s.date.isEmpty ? 'Date inconnue' : formatShortDate(s.date),
                        style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    if (s.notes.trim().isNotEmpty)
                      Text(s.notes, style: const TextStyle(fontSize: 13.5)),
                  ]),
                ),
              ]),
            ),
      ]),
      card('Traitements et antécédents', [
        row('Allergies', r.allergies),
        row('Traitements en cours', r.currentMedications),
        row('Antécédents familiaux', r.familyHistory),
      ]),
      card('Contact d\'urgence', [
        row('Nom', r.emergencyName),
        row('Téléphone', r.emergencyPhone),
      ]),
      if (r.updatedAt.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text('Dernière mise à jour : ${formatDateTimeFr(r.updatedAt)}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
        ),
    ]);
  }
}
