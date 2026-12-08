import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/appointment.dart';

// --- Formats ---------------------------------------------------------------

String formatDateFr(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return DateFormat('EEEE d MMMM yyyy', 'fr').format(d.toLocal());
}

String formatShortDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return DateFormat('dd/MM/yyyy', 'fr').format(d.toLocal());
}

String formatDateTimeFr(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return DateFormat('dd/MM/yyyy HH:mm', 'fr').format(d.toLocal());
}

String formatPrice(num v) => '${v.toStringAsFixed(v % 1 == 0 ? 0 : 2)} DT';

String errorText(Object e) =>
    e is ApiException ? e.message : e.toString().replaceFirst('Exception: ', '');

// --- Feedback utilisateur ---------------------------------------------------

void showSnack(BuildContext context, String message, {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? scheme.error : null,
    ));
}

Future<bool> confirm(BuildContext context, String title, String message,
    {String action = 'Confirmer', bool danger = false}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return res ?? false;
}

/// Boîte de saisie d'un texte (motif, note…). null = annulé.
Future<String?> promptText(BuildContext context, String title,
    {String hint = '', String initial = '', int maxLength = 500, bool multiline = true}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: maxLength,
        maxLines: multiline ? 4 : 1,
        decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Valider')),
      ],
    ),
  );
}

// --- Chargement asynchrone ----------------------------------------------------

/// Charge des données, affiche chargement / erreur (avec « Réessayer »),
/// et permet le « tirer pour rafraîchir ».
class LoadView<T> extends StatefulWidget {
  const LoadView({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload)
      builder;

  @override
  State<LoadView<T>> createState() => _LoadViewState<T>();
}

class _LoadViewState<T> extends State<LoadView<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_data == null) {
      return ErrorView(message: errorText(_error ?? 'Erreur'), onRetry: reload);
    }
    return widget.builder(context, _data as T, reload);
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
          ]),
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                color: AppColors.tealSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: AppColors.teal),
            ),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 15),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

/// Liste scrollable qui supporte « tirer pour rafraîchir » même si elle est vide.
class RefreshList extends StatelessWidget {
  const RefreshList({super.key, required this.onRefresh, required this.children, this.padding});
  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding ?? const EdgeInsets.all(16),
          children: children,
        ),
      );
}

// --- Petits composants ------------------------------------------------------

/// Carte blanche à bordure fine et coins arrondis (équivalent des cartes du site).
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.color, this.margin, this.clipBehavior});
  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry? margin;
  final Clip? clipBehavior;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: color ?? AppColors.surface,
        surfaceTintColor: Colors.transparent,
        margin: margin ?? const EdgeInsets.symmetric(vertical: 4),
        clipBehavior: clipBehavior ?? Clip.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
        child: child,
      );
}

/// Pastille de statut (point + libellé), comme `.status-badge` du site.
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, required this.color, this.background});
  final String label;
  final Color color;
  final Color? background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: background ?? color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12.5),
            ),
          ),
        ]),
      );
}

Color apptStatusColor(String status) => switch (status) {
      ApptStatus.pending => AppColors.amber,
      ApptStatus.accepted => AppColors.green,
      ApptStatus.refused => AppColors.danger,
      ApptStatus.cancelled => AppColors.subtle,
      ApptStatus.done => AppColors.teal,
      _ => AppColors.muted,
    };

Color apptStatusBackground(String status) => switch (status) {
      ApptStatus.pending => AppColors.amberSoft,
      ApptStatus.accepted => AppColors.greenSoft,
      ApptStatus.refused => AppColors.dangerSoft,
      ApptStatus.cancelled => AppColors.slateSoft,
      ApptStatus.done => AppColors.tealSoft,
      _ => AppColors.slateSoft,
    };

class ApptStatusChip extends StatelessWidget {
  const ApptStatusChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) =>
      StatusChip(status, color: apptStatusColor(status), background: apptStatusBackground(status));
}

/// Carte d'indicateur (équivalent de components/KpiCard.tsx) :
/// bandeau coloré à gauche, libellé, grand chiffre.
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color,
    this.onTap,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.teal;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(color: Color(0x0A0F172A), blurRadius: 10, offset: Offset(0, 2)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(width: 5, color: c),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
                    child: Row(children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 13.5, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              value,
                              style: const TextStyle(
                                  color: AppColors.inkStrong,
                                  fontSize: 30,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: c.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(icon, size: 20, color: c),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grille d'indicateurs : le nombre de colonnes s'adapte à la largeur.
class KpiGrid extends StatelessWidget {
  const KpiGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const gap = 14.0;
        final width = box.maxWidth.isFinite ? box.maxWidth : 600.0;
        final cols = (width / 230).floor().clamp(1, 4);
        final itemWidth = (width - gap * (cols - 1)) / cols;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final c in children) SizedBox(width: itemWidth, child: c)],
          ),
        );
      });
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
        child: Text(
          text,
          style: const TextStyle(
              color: AppColors.inkStrong, fontSize: 17, fontWeight: FontWeight.w700),
        ),
      );
}

class RatingStars extends StatelessWidget {
  const RatingStars(this.rating, {super.key, this.size = 18, this.onChanged});
  final double rating;
  final double size;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(5, (i) {
          final filled = rating >= i + 0.5;
          final icon = Icon(filled ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size, color: const Color(0xFFD99A06));
          return onChanged == null
              ? icon
              : GestureDetector(onTap: () => onChanged!(i + 1), child: icon);
        }),
      );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: AppColors.teal),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 13.5))),
        ]),
      );
}

/// Bouton plein avec indicateur d'attente.
class BusyButton extends StatelessWidget {
  const BusyButton({super.key, required this.busy, required this.onPressed, required this.label, this.icon});
  final bool busy;
  final VoidCallback? onPressed;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Icon(icon ?? Icons.check, size: 18),
        label: Text(label),
      );
}
