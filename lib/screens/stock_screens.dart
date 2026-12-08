import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/stock.dart';
import '../services/rdv_api.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

const _statusFilters = {
  'ALL': 'Tous',
  'IN_STOCK': 'En stock',
  'LOW_STOCK': 'Stock bas',
  'OUT_OF_STOCK': 'Rupture',
  'EXPIRING': 'Péremption',
};

Color _stockColor(String status) => switch (status) {
      'IN_STOCK' => AppColors.green,
      'LOW_STOCK' => AppColors.amber,
      'OUT_OF_STOCK' => AppColors.danger,
      _ => Colors.grey,
    };

String _stockLabel(String status) => switch (status) {
      'IN_STOCK' => 'En stock',
      'LOW_STOCK' => 'Stock bas',
      'OUT_OF_STOCK' => 'Rupture',
      _ => status,
    };

const _movementLabel = {
  'IN': 'Entrée',
  'OUT': 'Sortie',
  'ADJUSTMENT': 'Ajustement',
  'EXPIRED': 'Périmé',
};

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});
  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  String _q = '';
  String _status = 'ALL';
  int _key = 0;

  void _refresh() => setState(() => _key++);

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return Scaffold(
      floatingActionButton: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        FloatingActionButton.small(
          heroTag: 'stock-chat',
          tooltip: 'Assistant stock',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StockAssistantScreen())),
          child: const Icon(Icons.smart_toy_outlined),
        ),
        const SizedBox(height: 10),
        FloatingActionButton.extended(
          heroTag: 'stock-add',
          onPressed: () async {
            final ok = await showModalBottomSheet<bool>(
              context: context,
              isScrollControlled: true,
              builder: (_) => Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
                child: const _AddStockForm(),
              ),
            );
            if (ok == true) _refresh();
          },
          icon: const Icon(Icons.add),
          label: const Text('Article'),
        ),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            decoration: const InputDecoration(hintText: 'Nom, catégorie, lot, emplacement', prefixIcon: Icon(Icons.search), isDense: true),
            onSubmitted: (v) => setState(() {
              _q = v;
              _key++;
            }),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final e in _statusFilters.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _status == e.key,
                    onSelected: (_) => setState(() {
                      _status = e.key;
                      _key++;
                    }),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: LoadView<StockOverview>(
            key: ValueKey('$_q-$_status-$_key'),
            load: () => api.stock(q: _q, status: _status),
            builder: (context, data, reload) => RefreshList(
              onRefresh: reload,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 150),
              children: [
                KpiGrid(children: [
                  KpiCard(label: 'Références', value: '${data.kpis.totalItems}', icon: Icons.inventory_2),
                  KpiCard(label: 'Quantité totale', value: '${data.kpis.totalQuantity}', icon: Icons.numbers),
                  KpiCard(label: 'Stock bas / ruptures', value: '${data.kpis.lowStockCount + data.kpis.outOfStockCount}', icon: Icons.warning_amber, color: AppColors.amber),
                  KpiCard(label: 'Péremption', value: '${data.kpis.expiringCount}', icon: Icons.timer_outlined, color: AppColors.danger),
                ]),
                const SizedBox(height: 12),
                if (data.items.isEmpty)
                  const EmptyState(icon: Icons.inventory_2_outlined, text: 'Aucun article dans le stock.')
                else
                  for (final item in data.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _StockCard(item: item, onChanged: reload),
                    ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _StockCard extends StatelessWidget {
  const _StockCard({required this.item, required this.onChanged});
  final StockItem item;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final m = item.medication;
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          final changed = await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            builder: (_) => Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
              child: _StockActions(item: item),
            ),
          );
          if (changed == true) onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text('${m.name}${m.dosage.isNotEmpty ? ' · ${m.dosage}' : ''}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              ),
              StatusChip(_stockLabel(item.status), color: _stockColor(item.status)),
            ]),
            const SizedBox(height: 4),
            Text('${item.quantity} ${item.unit}(s) · seuil ${item.lowStockThreshold}'),
            if (item.location.isNotEmpty) InfoRow(Icons.place_outlined, item.location),
            if (item.expirationStatus != 'OK' && item.nearestExpiration != null)
              InfoRow(
                Icons.timer_outlined,
                '${item.expirationStatus == 'EXPIRED' ? 'Périmé' : 'Expire bientôt'} : ${formatShortDate(item.nearestExpiration!)}',
              ),
          ]),
        ),
      ),
    );
  }
}

// --- Actions sur un article --------------------------------------------------------

class _StockActions extends StatefulWidget {
  const _StockActions({required this.item});
  final StockItem item;
  @override
  State<_StockActions> createState() => _StockActionsState();
}

class _StockActionsState extends State<_StockActions> {
  String _action = 'IN';
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  final _batch = TextEditingController();
  late final _threshold = TextEditingController(text: '${widget.item.lowStockThreshold}');
  late final _location = TextEditingController(text: widget.item.location);
  bool _busy = false;

  Future<void> _run(Future<void> Function(RdvApi api) job, String ok) async {
    setState(() => _busy = true);
    try {
      await job(context.read<RdvApi>());
      if (!mounted) return;
      showSnack(context, ok);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return SafeArea(
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
        Text(item.medication.name, style: Theme.of(context).textTheme.titleLarge),
        Text('${item.quantity} ${item.unit}(s) en stock'),
        if (item.batches.isNotEmpty) ...[
          const SectionTitle('Lots'),
          for (final b in item.batches)
            Text('• ${b.batchNumber} : ${b.quantity}${b.expiresAt != null ? ' (exp. ${formatShortDate(b.expiresAt!)})' : ''}'),
        ],
        const SectionTitle('Mouvement de stock'),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            for (final e in _movementLabel.entries) ButtonSegment(value: e.key, label: Text(e.value, style: const TextStyle(fontSize: 12))),
          ],
          selected: {_action},
          onSelectionChanged: (s) => setState(() => _action = s.first),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _qty,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: _action == 'ADJUSTMENT' ? 'Nouvelle quantité totale' : 'Quantité'),
        ),
        const SizedBox(height: 8),
        TextField(controller: _batch, decoration: const InputDecoration(labelText: 'N° de lot (facultatif)')),
        const SizedBox(height: 8),
        TextField(controller: _reason, decoration: const InputDecoration(labelText: 'Motif (facultatif)')),
        const SizedBox(height: 8),
        BusyButton(
          busy: _busy,
          icon: Icons.swap_vert,
          label: 'Enregistrer le mouvement',
          onPressed: () {
            final n = int.tryParse(_qty.text);
            if (n == null || n < 0 || (_action != 'ADJUSTMENT' && n == 0)) {
              showSnack(context, 'Quantité invalide.', error: true);
              return;
            }
            _run((api) => api.patchStockItem(item.id, {
                  'action': _action,
                  'movementQuantity': n,
                  'reason': _reason.text.trim(),
                  if (_batch.text.trim().isNotEmpty) 'batchNumber': _batch.text.trim(),
                }), 'Mouvement enregistré.');
          },
        ),
        const SectionTitle('Paramètres'),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _threshold,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Seuil d\'alerte'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _location, decoration: const InputDecoration(labelText: 'Emplacement'))),
        ]),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run((api) => api.patchStockItem(item.id, {
                    'lowStockThreshold': int.tryParse(_threshold.text) ?? item.lowStockThreshold,
                    'location': _location.text.trim(),
                  }), 'Paramètres enregistrés.'),
          icon: const Icon(Icons.tune),
          label: const Text('Enregistrer les paramètres'),
        ),
        const Divider(height: 32),
        Row(children: [
          TextButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MovementsScreen(item: item))),
            icon: const Icon(Icons.history),
            label: const Text('Historique'),
          ),
          const Spacer(),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: _busy
                ? null
                : () async {
                    if (!await confirm(context, 'Supprimer', 'Supprimer « ${item.medication.name} » du stock ?',
                        action: 'Supprimer', danger: true)) {
                    return;
                  }
                    _run((api) => api.deleteStockItem(item.id), 'Article supprimé.');
                  },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Supprimer'),
          ),
        ]),
      ]),
    );
  }
}

class MovementsScreen extends StatelessWidget {
  const MovementsScreen({super.key, required this.item});
  final StockItem item;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Historique · ${item.medication.name}')),
        body: LoadView<List<StockMovement>>(
          load: () => context.read<RdvApi>().stockMovements(item.id),
          builder: (context, list, reload) => list.isEmpty
              ? RefreshList(onRefresh: reload, children: const [SizedBox(height: 80), EmptyState(icon: Icons.history, text: 'Aucun mouvement.')])
              : RefreshList(onRefresh: reload, children: [
                  for (final m in list)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(m.type == 'IN' ? Icons.add_circle_outline : (m.type == 'ADJUSTMENT' ? Icons.tune : Icons.remove_circle_outline)),
                        title: Text('${_movementLabel[m.type] ?? m.type} · ${m.quantity}'),
                        subtitle: Text([formatDateTimeFr(m.createdAt), if (m.batchNumber.isNotEmpty) 'lot ${m.batchNumber}', if (m.reason.isNotEmpty) m.reason].join(' · ')),
                      ),
                    ),
                ]),
        ),
      );
}

// --- Ajout d'un article --------------------------------------------------------------

class _AddStockForm extends StatefulWidget {
  const _AddStockForm();
  @override
  State<_AddStockForm> createState() => _AddStockFormState();
}

class _AddStockFormState extends State<_AddStockForm> {
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _qty = TextEditingController(text: '0');
  final _threshold = TextEditingController(text: '5');
  final _unit = TextEditingController(text: 'boîte');
  final _location = TextEditingController();
  final _batch = TextEditingController();
  DateTime? _expires;
  bool _busy = false;

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      showSnack(context, 'Veuillez nommer l\'article / médicament.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<RdvApi>().addStockItem({
        'name': _name.text.trim(),
        if (_category.text.trim().isNotEmpty) 'category': _category.text.trim(),
        'quantity': int.tryParse(_qty.text) ?? 0,
        'lowStockThreshold': int.tryParse(_threshold.text) ?? 5,
        'unit': _unit.text.trim(),
        'location': _location.text.trim(),
        if (_batch.text.trim().isNotEmpty) 'batchNumber': _batch.text.trim(),
        if (_expires != null) 'expiresAt': _expires!.toIso8601String(),
      });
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
          Text('Ajouter un article', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom *')),
          const SizedBox(height: 8),
          TextField(controller: _category, decoration: const InputDecoration(labelText: 'Catégorie')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantité'))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _threshold, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Seuil'))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _unit, decoration: const InputDecoration(labelText: 'Unité'))),
          ]),
          const SizedBox(height: 8),
          TextField(controller: _location, decoration: const InputDecoration(labelText: 'Emplacement')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _batch, decoration: const InputDecoration(labelText: 'N° de lot'))),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                  context: context,
                  initialDate: now.add(const Duration(days: 365)),
                  firstDate: now.subtract(const Duration(days: 365)),
                  lastDate: now.add(const Duration(days: 3650)),
                );
                if (d != null) setState(() => _expires = d);
              },
              icon: const Icon(Icons.event),
              label: Text(_expires == null ? 'Péremption' : formatShortDate(_expires!.toIso8601String())),
            ),
          ]),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _save, label: 'Ajouter', icon: Icons.add),
        ]),
      );
}

// --- Assistant stock (chatbot) -----------------------------------------------------------

class _ChatMsg {
  _ChatMsg(this.text, this.fromUser);
  final String text;
  final bool fromUser;
}

class StockAssistantScreen extends StatefulWidget {
  const StockAssistantScreen({super.key});
  @override
  State<StockAssistantScreen> createState() => _StockAssistantScreenState();
}

class _StockAssistantScreenState extends State<StockAssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatMsg> _msgs = [
    _ChatMsg('Bonjour ! Posez-moi une question sur le stock de votre cabinet : ruptures, péremptions, emplacements, résumé global…', false),
  ];
  List<String> _suggestions = const [
    'Quels sont les articles en rupture ?',
    'Quels produits vont bientôt périmer ?',
    'Fais-moi un résumé du stock',
  ];
  bool _busy = false;

  Future<void> _ask(String text) async {
    final q = text.trim();
    if (q.isEmpty || _busy) return;
    setState(() {
      _msgs.add(_ChatMsg(q, true));
      _busy = true;
      _input.clear();
    });
    _scrollDown();
    try {
      final res = await context.read<RdvApi>().askStockAssistant(q);
      if (!mounted) return;
      setState(() {
        _msgs.add(_ChatMsg(res.reply, false));
        if (res.suggestions.isNotEmpty) _suggestions = res.suggestions;
      });
    } catch (e) {
      if (mounted) setState(() => _msgs.add(_ChatMsg('Erreur : ${errorText(e)}', false)));
    } finally {
      if (mounted) setState(() => _busy = false);
      _scrollDown();
    }
  }

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Assistant stock')),
      body: Column(children: [
        Expanded(
          child: ListView(controller: _scroll, padding: const EdgeInsets.all(12), children: [
            for (final m in _msgs)
              Align(
                alignment: m.fromUser ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(12),
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
                  decoration: BoxDecoration(
                    color: m.fromUser ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  // Le serveur renvoie du Markdown léger (**gras**, *italique*) : on l'affiche en texte brut.
                  child: SelectableText(m.text.replaceAll('**', '').replaceAll('*', '')),
                ),
              ),
            if (_busy) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
          ]),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final s in _suggestions)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ActionChip(label: Text(s), onPressed: () => _ask(s)),
                ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _ask,
                  decoration: const InputDecoration(hintText: 'Votre question…', isDense: true),
                ),
              ),
              IconButton.filled(onPressed: () => _ask(_input.text), icon: const Icon(Icons.send)),
            ]),
          ),
        ),
      ]),
    );
  }
}
