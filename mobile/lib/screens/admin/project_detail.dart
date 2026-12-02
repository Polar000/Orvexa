import 'package:flutter/material.dart';

import '../../calc.dart';
import '../../data.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets.dart';

import 'package:printing/printing.dart';

import '../../pdf_docs.dart';
import '../operator/report_form.dart';
import 'admin_shell.dart';
import 'assignment_form.dart';
import 'charts.dart';
import 'payroll_screen.dart';
import 'project_form.dart';

/// Cambia el estado con un toque. "Completado" no está aquí: lo pone la base de datos
/// cuando los reportes cubren el total de incas.
class _StatusSelector extends StatefulWidget {
  final AdminStore store;
  final Project project;
  const _StatusSelector({required this.store, required this.project});
  @override
  State<_StatusSelector> createState() => _StatusSelectorState();
}

class _StatusSelectorState extends State<_StatusSelector> {
  String? _pending; // se marca al instante, sin esperar al servidor

  Future<void> _change(String status) async {
    setState(() => _pending = status);
    final ok = await guard(context, () => Repo.setProjectStatus(widget.project.id, status));
    if (ok) await widget.store.reload();
    if (mounted) setState(() => _pending = null);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: SegmentedButton<String>(
      key: const Key('project-status'),
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: 'planificado', label: Text('Planificado')),
        ButtonSegment(value: 'activo', label: Text('Activo')),
        ButtonSegment(value: 'pausado', label: Text('Pausado')),
      ],
      selected: {_pending ?? widget.project.status},
      onSelectionChanged: _pending != null ? null : (s) => _change(s.first),
    ),
  );
}

class ProjectDetail extends StatelessWidget {
  final AdminStore store;
  final String projectId;
  const ProjectDetail({super.key, required this.store, required this.projectId});

  @override
  Widget build(BuildContext context) {
    return StoreBuilder(
      store: store,
      builder: (context, d) {
        final p = d.projectById[projectId];
        if (p == null) {
          return const Scaffold(
            body: EmptyState(icon: Icons.delete_outline, title: 'Proyecto eliminado'),
          );
        }
        final st = projectStats(
          p,
          d.reports,
          d.assignments,
          d.maintenance,
          usdToGtq: d.settings.usdToGtq,
          fuel: d.fuel,
        );
        final asg = d.assignments.where((a) => a.projectId == p.id).toList();
        final reports = d.reports.where((r) => r.projectId == p.id).toList();
        final today = DateTime.now();
        final end = st.estimatedEnd(today);

        return Scaffold(
          appBar: AppBar(
            title: Text(p.name, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Reporte PDF para el cliente',
                icon: const Icon(Icons.picture_as_pdf_outlined),
                onPressed: reports.isEmpty ? null : () => _clientPdf(context, d, p, reports),
              ),
              IconButton(
                tooltip: 'Editar',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProjectForm(store: store, project: p),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Eliminar',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirm(
                    context,
                    'Eliminar proyecto',
                    'Se borrarán también sus asignaciones y reportes diarios. Esta acción no se puede deshacer.',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (await guard(context, () => Repo.deleteProject(p.id), ok: 'Proyecto eliminado')) {
                    store.reload();
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'assign',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AssignmentForm(store: store, project: p),
              ),
            ),
            icon: const Icon(Icons.add_link),
            label: const Text('Asignar máquina', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          body: RefreshIndicator(
            onRefresh: store.reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (p.status == 'completado')
                      StatusChip(projectStatusLabels[p.status]!, projectStatusColor(p.status)),
                    StatusChip(projectTypeLabels[p.type]!, Ox.lightGray),
                    if ((p.client ?? '').isNotEmpty) StatusChip(p.client!, Ox.lightGray),
                  ],
                ),
                if (p.status != 'completado') ...[
                  const SizedBox(height: 12),
                  _StatusSelector(store: store, project: p),
                ],
                if ((p.location ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(p.location!, style: const TextStyle(color: Ox.lightGray)),
                ],
                if (p.totalUnits > 0) ...[
                  const SectionTitle('Avance'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                number(st.unitsDone),
                                style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Ox.yellow),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6, left: 6),
                                child: Text(
                                  'de ${number(p.totalUnits)} ${p.unitName}',
                                  style: const TextStyle(color: Ox.lightGray),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${(st.progress * 100).toStringAsFixed(1)}%',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ProgressBar(st.progress, height: 10),
                          const SizedBox(height: 12),
                          _line('Faltan', '${number(st.remainingUnits)} ${p.unitName}'),
                          _line('Meta diaria', p.dailyTarget > 0 ? '${number(p.dailyTarget)} / día' : '—'),
                          _line(
                            'Ritmo real (últ. 7 días)',
                            st.recentPace > 0 ? '${number(st.recentPace.round())} / día' : 'Sin datos',
                          ),
                          _line(
                            'Días estimados restantes',
                            '${st.daysRemainingByPace ?? st.daysRemainingByTarget}${st.daysRemainingByPace != null ? ' (por ritmo real)' : ' (por meta)'}',
                          ),
                          _line('Fin planificado', fecha(st.plannedEnd)),
                          _line(
                            'Fin estimado',
                            st.remainingUnits == 0 ? 'Terminado' : fecha(end),
                            color: end != null && st.plannedEnd != null && end.isAfter(st.plannedEnd!)
                                ? Ox.red
                                : Ox.green,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SectionTitle('Acceso del cliente'),
                _clientAccess(context, d, p),
                const SectionTitle('Dinero (US\$)'),
                KpiGrid([
                  Kpi(label: 'Valor contrato', value: moneyShort(st.contractValue), icon: Icons.description_outlined),
                  Kpi(
                    label: 'Facturable a la fecha',
                    value: moneyShort(st.revenue),
                    color: Ox.yellow,
                    icon: Icons.trending_up,
                  ),
                  Kpi(
                    label: 'Planilla pagada',
                    value: moneyShort(st.labor),
                    sub: quetzal0(st.laborGtq),
                    icon: Icons.groups_outlined,
                  ),
                  Kpi(label: 'Mantenimiento', value: moneyShort(st.maintenance), icon: Icons.build_outlined),
                  if (st.fuel > 0)
                    Kpi(
                      label: 'Combustible',
                      value: moneyShort(st.fuel),
                      sub: '${numText(st.fuelGallons.roundToDouble())} galones',
                      icon: Icons.local_gas_station_outlined,
                    ),
                  if (st.costPerUnit != null && p.perUnit)
                    Kpi(
                      label: 'Costo directo por inca',
                      value: money(st.costPerUnit!),
                      sub: 'Cobro ${money(p.pricePerUnit)} · margen ${money(p.pricePerUnit - st.costPerUnit!)}',
                      color: st.costPerUnit! < p.pricePerUnit ? Ox.green : Ox.red,
                      icon: Icons.calculate_outlined,
                    ),
                  Kpi(
                    label: 'Utilidad a la fecha',
                    value: moneyShort(st.profitToDate),
                    color: st.profitToDate >= 0 ? Ox.green : Ox.red,
                    icon: Icons.savings_outlined,
                  ),
                  Kpi(
                    label: 'Utilidad proyectada',
                    value: moneyShort(st.projectedProfit),
                    sub: 'Antes de gastos fijos e impuestos',
                    color: st.projectedProfit >= 0 ? Ox.green : Ox.red,
                    icon: Icons.auto_graph,
                  ),
                ]),
                if (reports.isNotEmpty) ...[
                  const SectionTitle('Producción diaria'),
                  Card(
                    child: Padding(padding: const EdgeInsets.fromLTRB(8, 16, 16, 8), child: _dailyChart(reports, p)),
                  ),
                ],
                _downtimeCard(context, reports),
                SectionTitle('Máquinas asignadas (${asg.where((a) => a.active).length})'),
                if (asg.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Sin máquinas. Usa “Asignar máquina” para agregar una con su operador y ayudante.',
                      style: TextStyle(color: Ox.lightGray),
                    ),
                  ),
                for (final a in asg) _assignmentTile(context, d, p, a),
                ..._payrollSection(context, d, p),
                if (reports.isNotEmpty) ...[
                  const SectionTitle('Últimos reportes'),
                  for (final r in reports.take(30)) _reportTile(context, d, p, r),
                ],
                if ((p.notes ?? '').isNotEmpty) ...[
                  const SectionTitle('Notas'),
                  Text(p.notes!, style: const TextStyle(color: Ox.lightGray)),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Planilla del proyecto: muestra la quincena abierta y abre la planilla completa.
  List<Widget> _payrollSection(BuildContext context, AdminData d, Project p) {
    final periods = projectPayrollPeriods(d, p.id);
    final open = periods.where((per) => !per.paid).toList()..sort((a, b) => a.start.compareTo(b.start));
    final current = open.firstOrNull;
    // Llegó al total pero falta pagar: el proyecto se finaliza solo al cerrar la planilla.
    final done = d.reports.where((r) => r.projectId == p.id).fold<int>(0, (a, r) => a + r.units);
    final waitingPayroll = p.status != 'completado' && p.totalUnits > 0 && done >= p.totalUnits;
    final total = current == null
        ? 0.0
        : payrollPreview(
            d.reports,
            d.assignments,
            d.adjustments,
            current.start,
            current.end,
            projectId: p.id,
          ).fold<double>(0, (a, l) => a + l.net);
    return [
      const SectionTitle('Planilla'),
      Card(
        child: ListTile(
          leading: const Icon(Icons.payments_outlined, color: Ox.yellow),
          title: Text(
            current == null
                ? 'Sin quincena abierta'
                : 'Quincena ${fechaCorta(current.start)} – ${fechaCorta(current.end)}',
          ),
          subtitle: Text(
            waitingPayroll
                ? 'Avance completo: cierra la planilla para finalizar el proyecto.'
                : [
                    if (open.length > 1) '${open.length} periodos abiertos',
                    'Cierre, adelantos, bonos y recibos',
                  ].join(' · '),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (current != null)
                Text(
                  quetzal0(total),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Ox.yellow),
                ),
              const Icon(Icons.chevron_right),
            ],
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PayrollScreen(store: store, projectId: p.id),
            ),
          ),
        ),
      ),
    ];
  }

  /// Paros del proyecto agrupados por motivo.
  Widget _downtimeCard(BuildContext context, List<DailyReport> reports) {
    final sum = downtimeSummary(reports);
    if (sum.lines.isEmpty) return const SizedBox.shrink();
    final maxH = sum.lines.first.hours;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('Paros · ${numText(sum.totalHours)} h en ${sum.totalDays} día${sum.totalDays == 1 ? '' : 's'}'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final l in sum.lines) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          downtimeReasonLabels[l.reason] ?? l.reason,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${numText(l.hours)} h · ${l.days} día${l.days == 1 ? '' : 's'}',
                        style: const TextStyle(color: Ox.lightGray, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: maxH == 0 ? 0 : l.hours / maxH,
                      minHeight: 6,
                      backgroundColor: Ox.darkGray,
                      color: l.reason == 'cliente' || l.reason == 'falta_material' ? Ox.blue : Ox.lightGray,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (sum.clientHours > 0)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Ox.blue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Ox.blue, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${numText(sum.clientHours)} h perdidas por atraso del cliente o falta de material. '
                            'Te sirve como respaldo para reclamar tiempo o cobro.',
                            style: const TextStyle(fontSize: 12, color: Ox.blue),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Elige el rango de fechas y comparte el PDF de producción para el cliente.
  Future<void> _clientPdf(BuildContext context, AdminData d, Project p, List<DailyReport> reports) async {
    final now = DateTime.now();
    final first = reports.map((r) => r.date).reduce((a, b) => a.isBefore(b) ? a : b);
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: now,
      initialDateRange: DateTimeRange(
        start: now.subtract(Duration(days: now.weekday - 1 + 7)),
        end: now,
      ),
      helpText: 'Periodo del reporte',
      saveText: 'Siguiente',
    );
    if (range == null || !context.mounted) return;
    final withAmounts = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Ox.graphite,
        title: const Text('¿Incluir montos?'),
        content: const Text('Puedes mostrar el monto en US\$ del periodo (incas × precio) o solo la producción.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Solo producción')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Incluir montos')),
        ],
      ),
    );
    if (withAmounts == null || !context.mounted) return;
    final toDate = reports
        .where((r) => !dayOnly(r.date).isAfter(dayOnly(range.end)))
        .fold<int>(0, (a, r) => a + r.units);
    await guard(context, () async {
      final bytes = await clientReportPdf(
        project: p,
        reports: reports,
        machines: d.machineById,
        from: range.start,
        to: range.end,
        unitsToDate: toDate,
        includeAmounts: withAmounts,
        company: d.settings.info,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'reporte_${p.name.replaceAll(' ', '_')}_${dateKey(range.end)}.pdf',
      );
    });
  }

  Widget _clientAccess(BuildContext context, AdminData d, Project p) {
    final linked = d.clientsOf(p.id);
    final available = d.profiles
        .where((x) => x.role == UserRole.cliente && x.active && !linked.any((l) => l.id == x.id))
        .toList();
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (linked.isEmpty)
            const ListTile(
              leading: Icon(Icons.visibility_off_outlined, color: Ox.lightGray),
              title: Text('Ningún cliente ve este proyecto'),
              subtitle: Text('El cliente ve avance, fotos y descarga el PDF. No ve precios ni pagos.'),
            ),
          for (final c in linked)
            ListTile(
              leading: const Icon(Icons.visibility_outlined, color: Ox.yellow),
              title: Text(c.display + (c.active ? '' : ' (inactivo)')),
              subtitle: Text('@${c.username ?? ''}'),
              trailing: IconButton(
                tooltip: 'Quitar acceso',
                icon: const Icon(Icons.link_off),
                onPressed: () async {
                  if (!await confirm(
                    context,
                    'Quitar acceso',
                    '${c.display} ya no podrá ver este proyecto.',
                    action: 'Quitar',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (await guard(context, () => Repo.removeProjectClient(p.id, c.id), ok: 'Acceso quitado')) {
                    store.reload();
                  }
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Dar acceso a un cliente'),
              onPressed: () async {
                if (available.isEmpty) {
                  toast(context, 'Crea primero el usuario del cliente en Personal (rol Cliente)');
                  return;
                }
                final id = await showDialog<String>(
                  context: context,
                  builder: (c) => SimpleDialog(
                    backgroundColor: Ox.graphite,
                    title: const Text('¿Qué cliente puede ver este proyecto?'),
                    children: [
                      for (final x in available)
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(c, x.id),
                          child: Text('${x.display}  ·  @${x.username ?? ''}'),
                        ),
                    ],
                  ),
                );
                if (id == null || !context.mounted) return;
                if (await guard(context, () => Repo.addProjectClient(p.id, id), ok: 'Acceso dado')) store.reload();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(String a, String b, {Color? color}) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(a, style: const TextStyle(color: Ox.lightGray)),
        ),
        Text(
          b,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
      ],
    ),
  );

  Widget _dailyChart(List<DailyReport> reports, Project p) {
    // Días seguidos hasta hoy; si el proyecto ya no reporta desde hace rato,
    // hasta su último reporte.
    final today = dayOnly(DateTime.now());
    final lastReport = reports.map((r) => dayOnly(r.date)).fold<DateTime?>(
      null,
      (a, b) => a == null || b.isAfter(a) ? b : a,
    );
    final end = lastReport != null && today.difference(lastReport).inDays > 20 ? lastReport : today;
    return ProductionChart(
      reports: reports,
      days: 21,
      target: p.dailyTarget,
      unit: p.unitName,
      end: end,
      height: 200,
    );
  }

  Widget _assignmentTile(BuildContext context, AdminData d, Project p, Assignment a) {
    final m = d.machineById[a.machineId];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.precision_manufacturing_outlined, color: Ox.yellow, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(m?.label ?? 'Máquina', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  StatusChip(a.active ? 'Activa' : 'Finalizada', a.active ? Ox.green : Ox.lightGray),
                ],
              ),
              const SizedBox(height: 8),
              Text('Operador: ${d.personName(a.operatorId)} · ${quetzal(a.operatorDailyPay)}/día'),
              if (a.targetFor(p) > 0) Text('Meta: ${number(a.targetFor(p))} ${p.unitName}/día'),
              if (a.helperId != null) Text('Ayudante: ${d.personName(a.helperId)} · ${quetzal(a.helperDailyPay)}/día'),
              Text(
                'Desde ${fecha(a.startDate)}${a.endDate != null ? ' hasta ${fecha(a.endDate)}' : ''}',
                style: const TextStyle(color: Ox.lightGray, fontSize: 12),
              ),
              if (a.active) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Editar'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AssignmentForm(store: store, project: p, assignment: a),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.add_task, size: 16),
                      label: const Text('Cargar reporte'),
                      onPressed: m == null
                          ? null
                          : () async {
                              final ok = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReportForm(
                                    assignment: a,
                                    project: p,
                                    machine: m,
                                    helperName: a.helperId == null ? null : d.personName(a.helperId),
                                    asAdmin: true,
                                  ),
                                ),
                              );
                              if (ok == true) store.reload();
                            },
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.link_off, size: 16, color: Ox.red),
                      label: const Text('Finalizar', style: TextStyle(color: Ox.red)),
                      onPressed: () async {
                        if (!await confirm(
                          context,
                          'Finalizar asignación',
                          'La máquina quedará libre y el operador ya no podrá reportar en este proyecto.',
                          action: 'Finalizar',
                        )) {
                          return;
                        }
                        if (!context.mounted) return;
                        if (await guard(context, () => Repo.endAssignment(a))) store.reload();
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _reportTile(BuildContext context, AdminData d, Project p, DailyReport r) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Card(
      child: ListTile(
        dense: true,
        title: Text('${diaSemana(r.date)} · ${d.machineById[r.machineId]?.name ?? ''}'),
        subtitle: Text(
          [
            d.personName(r.operatorId),
            if (r.hours != null) '${numText(r.hours)} h',
            'Planilla ${quetzal(r.labor)}',
            if (r.hasDowntime) 'paro ${numText(r.downtimeHours)} h (${downtimeReasonLabels[r.downtimeReason] ?? ''})',
            if (!r.payDay) 'día no pagado',
            if (!r.helperPresent) 'ayudante ausente',
            if ((r.notes ?? '').isNotEmpty) r.notes!,
          ].join(' · '),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (r.photos.isNotEmpty) ...[
              const Icon(Icons.photo_outlined, size: 16, color: Ox.lightGray),
              const SizedBox(width: 6),
            ],
            Text(number(r.units), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Ox.yellow)),
          ],
        ),
        onTap: () async {
          final a = d.assignments.where((x) => x.id == r.assignmentId).firstOrNull;
          final m = d.machineById[r.machineId];
          if (a == null || m == null) return;
          final ok = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => ReportForm(
                assignment: a,
                project: p,
                machine: m,
                helperName: a.helperId == null ? null : d.personName(a.helperId),
                existing: r,
                asAdmin: true,
              ),
            ),
          );
          if (ok == true) store.reload();
        },
        onLongPress: () async {
          if (!await confirm(context, 'Eliminar reporte', '¿Eliminar el reporte del ${fecha(r.date)}?')) return;
          if (!context.mounted) return;
          if (await guard(context, () => Repo.deleteReport(r.id), ok: 'Reporte eliminado')) store.reload();
        },
      ),
    ),
  );
}
