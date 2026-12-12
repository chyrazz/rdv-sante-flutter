import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/appointment.dart';
import '../models/appointment_stats.dart';
import '../models/feedback.dart';
import '../models/schedule.dart' show isoDate;
import '../models/stock.dart';
import '../models/user.dart';
import '../services/feedback_store.dart';
import '../services/rdv_api.dart';
import '../widgets/common.dart';
import 'patient_files_screen.dart';

class _DashData {
  _DashData(this.appts, this.stock, this.doctors);
  final List<Appointment> appts;
  final StockOverview? stock; // null si indisponible (ex. médecin non vérifié)
  final List<Doctor>? doctors;
}

Future<T?> _optional<T>(Future<T> f) async {
  try {
    return await f;
  } catch (_) {
    return null;
  }
}

/// Tableau de bord du médecin : indicateurs, courbe des rendez-vous par jour,
/// tableau des rendez-vous à venir / en attente et liste des médecins notés.
class DoctorDashboardScreen extends StatelessWidget {
  const DoctorDashboardScreen({super.key, required this.user, required this.goTo});
  final AppUser user;
  final void Function(String id) goTo;

  @override
  Widget build(BuildContext context) {
    final api = context.read<RdvApi>();
    return LoadView<_DashData>(
      load: () async {
        final res = await Future.wait<dynamic>([
          api.appointments(),
          _optional(api.stock()),
          _optional(api.doctors()),
        ]);
        return _DashData(
          res[0] as List<Appointment>,
          res[1] as StockOverview?,
          res[2] as List<Doctor>?,
        );
      },
      builder: (context, d, reload) {
        final fb = context.watch<FeedbackStore>().items;
        final openComplaints = fb
            .where((f) => !f.isReview && f.status != FbStatus.closed && f.status != FbStatus.resolved)
            .length;
        final stockAlerts =
            d.stock == null ? null : d.stock!.kpis.lowStockCount + d.stock!.kpis.outOfStockCount;
        final patients = summarizePatients(d.appts).length;

        final table = _UpcomingTable(
          appts: d.appts,
          user: user,
          onSeeAll: () => goTo('appointments'),
        );
        final doctorsCard = _DoctorsRatings(doctors: d.doctors, myId: user.id);

        return RefreshList(onRefresh: reload, padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          KpiGrid(children: [
            KpiCard(
              label: 'Réclamations à traiter',
              value: '$openComplaints',
              icon: Icons.report_problem_outlined,
              color: AppColors.danger,
              onTap: () => goTo('feedbacks'),
            ),
            KpiCard(
              label: 'Alertes de rupture de stock',
              value: stockAlerts == null ? '—' : '$stockAlerts',
              icon: Icons.warning_amber,
              color: AppColors.amber,
              onTap: () => goTo('stock'),
            ),
            KpiCard(
              label: 'Dossiers patients',
              value: '$patients',
              icon: Icons.folder_shared_outlined,
              color: AppColors.teal,
              onTap: () => goTo('patients'),
            ),
          ]),
          _AppointmentsChart(appts: d.appts),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 900
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 3, child: table),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: doctorsCard),
                  ])
                : Column(children: [table, const SizedBox(height: 16), doctorsCard]),
          ),
        ]);
      },
    );
  }
}

// ----------------------------------------------------------------------------
// Courbe : nombre de rendez-vous par jour
// ----------------------------------------------------------------------------

class _AppointmentsChart extends StatefulWidget {
  const _AppointmentsChart({required this.appts});
  final List<Appointment> appts;

  @override
  State<_AppointmentsChart> createState() => _AppointmentsChartState();
}

class _AppointmentsChartState extends State<_AppointmentsChart> {
  static const _before = 14, _after = 14;
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(today.year, today.month, today.day - _before);
    final days = _before + _after + 1;
    final counts = appointmentCountsPerDay(widget.appts, start, days);
    final sel = _selected ?? _before; // par défaut : aujourd'hui
    final selDate = DateTime(start.year, start.month, start.day + sel);
    final total = counts.fold<int>(0, (a, b) => a + b);

    return AppCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text('Rendez-vous par jour',
                  style: TextStyle(
                      color: AppColors.inkStrong, fontSize: 17, fontWeight: FontWeight.w700)),
            ),
            Text('$total sur $days jours',
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
          const SizedBox(height: 4),
          Text(
            '${sel == _before ? "Aujourd'hui" : formatShortDate(isoDate(selDate))} : '
            '${counts[sel]} rendez-vous',
            style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 220,
            child: LayoutBuilder(builder: (context, box) {
              void pick(Offset p) {
                final w = box.maxWidth - _ChartPainter.left - _ChartPainter.right;
                final step = w / (days - 1);
                final i = ((p.dx - _ChartPainter.left) / step).round().clamp(0, days - 1);
                setState(() => _selected = i);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => pick(d.localPosition),
                onHorizontalDragUpdate: (d) => pick(d.localPosition),
                child: CustomPaint(
                  size: Size(box.maxWidth, 220),
                  painter: _ChartPainter(
                    counts: counts,
                    start: start,
                    todayIndex: _before,
                    selected: sel,
                  ),
                ),
              );
            }),
          ),
        ]),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.counts,
    required this.start,
    required this.todayIndex,
    required this.selected,
  });
  final List<int> counts;
  final DateTime start;
  final int todayIndex, selected;

  static const left = 30.0, right = 10.0, top = 10.0, bottom = 26.0;

  void _text(Canvas c, String t, Offset at, {bool center = false, bool rightAlign = false, Color? color}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: 11, color: color ?? AppColors.muted)),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = at.dx;
    if (center) dx -= tp.width / 2;
    if (rightAlign) dx -= tp.width;
    tp.paint(c, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final n = counts.length;
    final maxV = counts.fold<int>(1, math.max);
    final int stepV = (maxV / 4).ceil().clamp(1, 1 << 30).toInt(); // 4 graduations
    final int niceMax = stepV * 4;
    final dx = n > 1 ? w / (n - 1) : 0.0;

    double xOf(int i) => left + dx * i;
    double yOf(num v) => top + h - h * v / niceMax;

    // Grille + graduations
    final grid = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = yOf(stepV * i);
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), grid);
      _text(canvas, '${stepV * i}', Offset(left - 6, y), rightAlign: true);
    }

    // Ligne « aujourd'hui » en pointillés
    final tx = xOf(todayIndex);
    final dash = Paint()
      ..color = AppColors.muted.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var y = top; y < top + h; y += 6) {
      canvas.drawLine(Offset(tx, y), Offset(tx, math.min(y + 3, top + h)), dash);
    }

    // Aire + courbe
    final line = Path()..moveTo(xOf(0), yOf(counts[0]));
    for (var i = 1; i < n; i++) {
      line.lineTo(xOf(i), yOf(counts[i]));
    }
    final area = Path.from(line)
      ..lineTo(xOf(n - 1), top + h)
      ..lineTo(xOf(0), top + h)
      ..close();
    canvas.drawPath(area, Paint()..color = AppColors.teal.withValues(alpha: 0.12));
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.teal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round,
    );

    // Points (visibles là où il y a des rendez-vous) + point sélectionné
    for (var i = 0; i < n; i++) {
      if (counts[i] > 0 || i == selected) {
        canvas.drawCircle(Offset(xOf(i), yOf(counts[i])), i == selected ? 5.5 : 3.2,
            Paint()..color = AppColors.teal);
        if (i == selected) {
          canvas.drawCircle(Offset(xOf(i), yOf(counts[i])), 2.4, Paint()..color = Colors.white);
        }
      }
    }

    // Dates en abscisse (une sur quatre)
    for (var i = 0; i < n; i += 4) {
      final d = DateTime(start.year, start.month, start.day + i);
      final label = '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
      _text(canvas, label, Offset(xOf(i), size.height - 8),
          center: true, color: i == todayIndex ? AppColors.teal : null);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.counts != counts || old.selected != selected || old.start != start;
}

// ----------------------------------------------------------------------------
// Tableau : rendez-vous à venir ou en attente
// ----------------------------------------------------------------------------

class _UpcomingTable extends StatelessWidget {
  const _UpcomingTable({required this.appts, required this.user, required this.onSeeAll});
  final List<Appointment> appts;
  final AppUser user;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final today = isoDate(DateTime.now());
    final rows = appts
        .where((a) =>
            a.status == ApptStatus.pending ||
            (a.status == ApptStatus.accepted && a.date.compareTo(today) >= 0))
        .toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final shown = rows.take(8).toList();

    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text('Rendez-vous à venir ou en attente',
                  style: TextStyle(
                      color: AppColors.inkStrong, fontSize: 17, fontWeight: FontWeight.w700)),
            ),
            TextButton(onPressed: onSeeAll, child: Text('Voir tout (${rows.length})')),
          ]),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('Aucun rendez-vous à venir ou en attente.',
                    style: TextStyle(color: AppColors.muted)),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 40,
                dataRowMinHeight: 54,
                dataRowMaxHeight: 54,
                columnSpacing: 22,
                horizontalMargin: 4,
                headingTextStyle: const TextStyle(
                    color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700),
                columns: const [
                  DataColumn(label: Text('Patient')),
                  DataColumn(label: Text('Date')),
                  DataColumn(label: Text('Heure')),
                  DataColumn(label: Text('Statut')),
                  DataColumn(label: Text('Fiche')),
                ],
                rows: [
                  for (final a in shown)
                    DataRow(cells: [
                      DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: AppColors.tealSoft,
                          child: Text(initialsOf(a.patientName),
                              style: const TextStyle(
                                  color: AppColors.teal, fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 8),
                        Text(a.patientName, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ])),
                      DataCell(Text(formatShortDate(a.date))),
                      DataCell(Text(a.time)),
                      DataCell(ApptStatusChip(a.status)),
                      DataCell(IconButton(
                        tooltip: 'Fiche patient',
                        icon: const Icon(Icons.folder_shared_outlined, color: AppColors.teal),
                        onPressed: () => openPatientFile(context,
                            user: user, patientId: a.patientId, patientName: a.patientName),
                      )),
                    ]),
                ],
              ),
            ),
        ]),
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Liste des médecins avec leurs notes
// ----------------------------------------------------------------------------

class _DoctorsRatings extends StatelessWidget {
  const _DoctorsRatings({required this.doctors, required this.myId});
  final List<Doctor>? doctors;
  final String myId;

  @override
  Widget build(BuildContext context) {
    final list = [...?doctors]..sort((a, b) {
        final byRating = (b.ratingAvg ?? -1).compareTo(a.ratingAvg ?? -1);
        return byRating != 0 ? byRating : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Médecins et notes',
              style: TextStyle(color: AppColors.inkStrong, fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (doctors == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('Liste indisponible pour le moment.',
                    style: TextStyle(color: AppColors.muted)),
              ),
            )
          else if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('Aucun médecin.', style: TextStyle(color: AppColors.muted))),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 440),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final m = list[i];
                  final mine = m.id == myId;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      CircleAvatar(
                        radius: 19,
                        backgroundColor: mine ? AppColors.teal : AppColors.tealSoft,
                        child: Text(
                          m.initials.isEmpty ? initialsOf(m.name) : m.initials,
                          style: TextStyle(
                              color: mine ? Colors.white : AppColors.teal,
                              fontSize: 12,
                              fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Flexible(
                              child: Text(m.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: AppColors.inkStrong, fontWeight: FontWeight.w700)),
                            ),
                            if (mine) ...[
                              const SizedBox(width: 6),
                              const StatusChip('Vous', color: AppColors.teal),
                            ],
                          ]),
                          Text(m.specialty,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      if (m.ratingAvg == null)
                        const Text('Pas de note',
                            style: TextStyle(color: AppColors.muted, fontSize: 12.5))
                      else
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          RatingStars(m.ratingAvg!, size: 16),
                          Text('${m.ratingAvg!.toStringAsFixed(1)} (${m.ratingCount})',
                              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                        ]),
                    ]),
                  );
                },
              ),
            ),
        ]),
      ),
    );
  }
}
