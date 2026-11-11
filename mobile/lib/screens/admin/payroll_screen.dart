import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../calc.dart';
import '../../data.dart';
import '../../models.dart';
import '../../pdf_docs.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'admin_shell.dart';

/// Cierre de planilla por periodo (quincena, semana o rango libre), con adelantos, descuentos y bonos.
class PayrollScreen extends StatefulWidget {
  final AdminStore store;
  const PayrollScreen({super.key, required this.store});
  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends State<PayrollScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Planilla'),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Periodos'), icon: Icon(Icons.event_note_outlined)),
              ButtonSegment(value: 1, label: Text('Adelantos y bonos'), icon: Icon(Icons.swap_vert)),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
        ),
      ),
    ),
    floatingActionButton: FloatingActionButton.extended(
      heroTag: 'payrollFab',
      onPressed: _tab == 0 ? () => newPayrollPeriod(context, widget.store) : _newAdjustment,
      icon: const Icon(Icons.add),
      label: Text(_tab == 0 ? 'Periodo' : 'Ajuste', style: const TextStyle(fontWeight: FontWeight.w800)),
    ),
    body: StoreBuilder(
      store: widget.store,
      builder: (context, d) =>
          RefreshIndicator(onRefresh: widget.store.reload, child: _tab == 0 ? _periods(d) : _adjustments(d)),
    ),
  );

  Widget _periods(AdminData d) {
    if (d.periods.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 60),
          EmptyState(
            icon: Icons.event_note_outlined,
            title: 'Sin periodos',
            body:
                'Las quincenas se crean solas al crear un proyecto o al llegar el primer reporte de esas fechas. '
                'Con “+ Periodo” puedes crear otro rango, por ejemplo por semana.',
          ),
        ],
      );
    }
    // Una sección por proyecto: primero los que tienen planilla abierta, luego por nombre.
    final groups = <String?, List<PayrollPeriod>>{};
    for (final p in d.periods) {
      groups.putIfAbsent(p.projectId, () => []).add(p);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a == null || b == null) return a == null ? 1 : -1;
        final open = (groups[b]!.any((p) => !p.paid) ? 1 : 0).compareTo(groups[a]!.any((p) => !p.paid) ? 1 : 0);
        return open != 0 ? open : payrollProjectName(d, a).compareTo(payrollProjectName(d, b));
      });
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        for (final k in keys) ...[
          SectionTitle(payrollProjectName(d, k)),
          for (final per in groups[k]!) payrollPeriodTile(context, widget.store, d, per),
        ],
      ],
    );
  }

  Widget _adjustments(AdminData d) {
    if (d.adjustments.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 60),
          EmptyState(
            icon: Icons.swap_vert,
            title: 'Sin adelantos ni bonos',
            body: 'Registra adelantos, descuentos o bonos; se aplican solos en el periodo que incluye su fecha.',
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        for (final a in d.adjustments)
          Card(
            child: ListTile(
              dense: true,
              leading: Icon(
                a.kind == 'bono' ? Icons.add_circle_outline : Icons.remove_circle_outline,
                color: a.kind == 'bono' ? Ox.green : Ox.yellow,
              ),
              title: Text('${d.personName(a.personId)} · ${adjustmentKindLabels[a.kind]}'),
              subtitle: Text(
                [
                  fecha(a.date),
                  if (a.projectId != null) payrollProjectName(d, a.projectId),
                  if ((a.note ?? '').isNotEmpty) a.note!,
                ].join(' · '),
              ),
              trailing: Text(
                '${a.kind == 'bono' ? '+' : '-'}${quetzal(a.amount)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              onLongPress: () async {
                final closed = d.periods.any((p) => p.paid && p.appliesTo(a.projectId) && p.covers(a.date));
                if (closed) {
                  toast(
                    context,
                    'Ese ajuste ya está en un periodo pagado. Reabre el periodo para cambiarlo.',
                    error: true,
                  );
                  return;
                }
                if (!await confirm(
                  context,
                  'Eliminar',
                  '¿Eliminar este ${adjustmentKindLabels[a.kind]!.toLowerCase()}?',
                )) {
                  return;
                }
                if (!mounted) return;
                if (await guard(context, () => Repo.deleteAdjustment(a.id))) widget.store.reload();
              },
            ),
          ),
      ],
    );
  }

  Future<void> _newAdjustment() async {
    final d = widget.store.data!;
    final people = {for (final p in d.profiles.where((p) => p.role != UserRole.admin)) p.id: p.display};
    if (people.isEmpty) {
      toast(context, 'Primero crea operadores o ayudantes', error: true);
      return;
    }
    String? person;
    String? project;
    var projectPicked = false; // si el admin eligió el proyecto, ya no se cambia solo
    var kind = 'adelanto';
    var date = DateTime.now();
    final projects = {for (final p in d.projects) p.id: p.name};
    void autoProject() {
      if (!projectPicked && person != null) project = projectOfPersonOn(d.assignments, person!, date);
    }

    final amount = TextEditingController();
    final note = TextEditingController();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: Ox.graphite,
          title: const Text('Adelanto, descuento o bono'),
          content: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Dropdown<String>(
                    label: 'Persona',
                    value: person,
                    items: people,
                    required: true,
                    onChanged: (v) => set(() {
                      person = v;
                      autoProject();
                    }),
                  ),
                  Dropdown<String>(
                    label: 'Proyecto al que se carga',
                    value: project,
                    items: projects,
                    required: true,
                    onChanged: (v) => set(() {
                      project = v;
                      projectPicked = true;
                    }),
                  ),
                  Dropdown<String>(
                    label: 'Tipo',
                    value: kind,
                    items: adjustmentKindLabels,
                    onChanged: (v) => set(() => kind = v ?? kind),
                  ),
                  Field(
                    amount,
                    'Monto',
                    number: true,
                    decimal: true,
                    prefix: 'Q ',
                    validator: (v) {
                      final n = parseNum(v ?? '');
                      return n == null || n <= 0 ? 'Obligatorio' : null;
                    },
                  ),
                  DateField(
                    label: 'Fecha',
                    value: date,
                    onChanged: (v) => set(() {
                      date = v;
                      autoProject();
                    }),
                  ),
                  Field(note, 'Nota', hint: 'Ej. adelanto en efectivo'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            TextButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(c, true);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final closed = d.periods.any((p) => p.paid && p.appliesTo(project) && p.covers(date));
    if (closed &&
        !await confirm(
          context,
          'Periodo pagado',
          'Esa fecha cae en un periodo ya pagado; no se aplicará hasta que lo reabras. ¿Guardar igual?',
          action: 'Guardar',
        )) {
      return;
    }
    if (!mounted) return;
    if (await guard(
      context,
      () => Repo.saveAdjustment({
        'person_id': person,
        'project_id': project,
        'kind': kind,
        'amount': parseNum(amount.text),
        'adj_date': dateKey(date),
        'note': note.text.trim().isEmpty ? null : note.text.trim(),
      }),
      ok: 'Guardado',
    )) {
      widget.store.reload();
    }
  }
}

class PeriodDetail extends StatelessWidget {
  final AdminStore store;
  final String periodId;
  const PeriodDetail({super.key, required this.store, required this.periodId});

  @override
  Widget build(BuildContext context) => StoreBuilder(
    store: store,
    builder: (context, d) {
      final per = d.periods.where((p) => p.id == periodId).firstOrNull;
      if (per == null) {
        return const Scaffold(
          body: EmptyState(icon: Icons.delete_outline, title: 'Periodo eliminado'),
        );
      }
      final paid = d.payments.where((p) => p.periodId == per.id).toList();
      final preview = payrollPreview(
        d.reports,
        d.assignments,
        d.adjustments,
        per.start,
        per.end,
        projectId: per.projectId,
      );
      final rows = per.paid
          ? [
              for (final p in paid)
                (p.personId, p.personName, p.role, p.days, p.gross, p.bonuses, p.advances, p.deductions, p.net, p),
            ]
          : [
              for (final l in preview)
                (
                  l.personId,
                  d.personName(l.personId),
                  d.profileById[l.personId]?.role.name ?? '',
                  l.days,
                  l.gross,
                  l.bonuses,
                  l.advances,
                  l.deductions,
                  l.net,
                  null,
                ),
            ];
      final total = rows.fold<double>(0, (a, r) => a + r.$9);
      return Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${fechaCorta(per.start)} – ${fechaCorta(per.end)}'),
              Text(
                payrollProjectName(d, per.projectId),
                style: const TextStyle(fontSize: 12, color: Ox.lightGray, fontWeight: FontWeight.w400),
              ),
            ],
          ),
          actions: [
            if (!per.paid)
              IconButton(
                tooltip: 'Eliminar periodo',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirm(
                    context,
                    'Eliminar periodo',
                    '¿Eliminar este periodo? No borra reportes ni adelantos.',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (await guard(context, () => Repo.deletePeriod(per.id))) {
                    store.reload();
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: (per.paid ? Ox.green : Ox.yellow).withValues(alpha: 0.08),
              child: ListTile(
                leading: Icon(
                  per.paid ? Icons.check_circle : Icons.pending_outlined,
                  color: per.paid ? Ox.green : Ox.yellow,
                ),
                title: Text(per.paid ? 'Pagado el ${fecha(per.paidAt)}' : 'Vista previa (abierto)'),
                subtitle: Text(
                  per.paid
                      ? 'Montos congelados al cerrar.'
                      : 'Se calcula con los días reportados y los ajustes con fecha en el periodo.',
                ),
                trailing: Text(
                  quetzal0(total),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Ox.yellow),
                ),
              ),
            ),
            const SectionTitle('Por persona'),
            if (rows.isEmpty)
              const Text('Nadie tiene días reportados en estas fechas.', style: TextStyle(color: Ox.lightGray)),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Text(
                              quetzal(r.$9),
                              style: const TextStyle(fontWeight: FontWeight.w800, color: Ox.yellow, fontSize: 16),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            '${roleLabels[roleFrom(r.$3)]} · ${r.$4} días · ${quetzal(r.$5)}',
                            if (r.$6 > 0) '+ bono ${quetzal(r.$6)}',
                            if (r.$7 > 0) '- adelanto ${quetzal(r.$7)}',
                            if (r.$8 > 0) '- descuento ${quetzal(r.$8)}',
                          ].join('  '),
                          style: const TextStyle(color: Ox.lightGray, fontSize: 12),
                        ),
                        if (r.$10 != null)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              icon: const Icon(Icons.receipt_long_outlined, size: 18),
                              label: const Text('Recibo PDF'),
                              onPressed: () => guard(context, () async {
                                final adj = d.adjustments
                                    .where(
                                      (a) => a.personId == r.$1 && per.appliesTo(a.projectId) && per.covers(a.date),
                                    )
                                    .toList();
                                final bytes = await payrollReceiptPdf(
                                  r.$10!,
                                  per,
                                  adjustments: adj,
                                  projectName: per.projectId == null ? null : payrollProjectName(d, per.projectId),
                                );
                                await Printing.sharePdf(
                                  bytes: bytes,
                                  filename: 'recibo_${r.$2.replaceAll(' ', '_')}_${dateKey(per.end)}.pdf',
                                );
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (!per.paid)
              FilledButton.icon(
                onPressed: rows.isEmpty
                    ? null
                    : () async {
                        final today = dayOnly(DateTime.now());
                        DateTime? until;
                        if (dayOnly(per.end).isAfter(today)) {
                          // Se paga antes de que termine el periodo: los días que faltan quedan abiertos.
                          until = await _pickCloseDay(context, per, today);
                          if (until == null) return;
                        } else if (!await confirm(
                          context,
                          'Cerrar y marcar pagado',
                          'Se guardan los montos de ${rows.length} persona${rows.length == 1 ? '' : 's'} de ${payrollProjectName(d, per.projectId)} por ${quetzal(total)}. '
                              'Cada operador verá su recibo en la app.',
                          action: 'Cerrar',
                        )) {
                          return;
                        }
                        if (!context.mounted) return;
                        if (await guard(
                          context,
                          () => Repo.closePayroll(per.id, until: until),
                          ok: 'Planilla cerrada',
                        )) {
                          store.reload();
                        }
                      },
                icon: const Icon(Icons.lock_outline),
                label: const Text('CERRAR Y MARCAR PAGADO'),
              )
            else
              OutlinedButton.icon(
                onPressed: () async {
                  if (!await confirm(
                    context,
                    'Reabrir periodo',
                    'Se borran los montos guardados y vuelve a calcularse. Úsalo solo para corregir errores.',
                    action: 'Reabrir',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (await guard(context, () => Repo.reopenPayroll(per.id), ok: 'Periodo reabierto')) store.reload();
                },
                icon: const Icon(Icons.lock_open),
                label: const Text('Reabrir para corregir'),
              ),
          ],
        ),
      );
    },
  );
}

/// Periodo que todavía no termina: pregunta hasta qué día se paga. Los días siguientes pasan a un
/// periodo nuevo y abierto, así los operadores pueden seguir reportando.
Future<DateTime?> _pickCloseDay(BuildContext context, PayrollPeriod per, DateTime today) {
  final yesterday = today.subtract(const Duration(days: 1));
  final canYesterday = !yesterday.isBefore(dayOnly(per.start));
  return showDialog<DateTime>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: Ox.graphite,
      title: const Text('¿Hasta qué día se paga?'),
      content: Text(
        'Este periodo termina el ${fecha(per.end)}. Se paga solo hasta el día que elijas; '
        'los días siguientes quedan en un periodo nuevo y abierto, y los operadores pueden seguir reportando.\n\n'
        'Si hoy todavía se está trabajando, elige «Hasta ayer» para que el día de hoy entre en la siguiente planilla.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        if (canYesterday)
          TextButton(
            onPressed: () => Navigator.pop(c, yesterday),
            child: Text('Hasta ayer (${fechaCorta(yesterday)})'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(c, today),
          child: Text(
            'Incluir hoy (${fechaCorta(today)})',
            style: const TextStyle(color: Ox.yellow, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

/// Nombre del proyecto de un periodo o ajuste. Los periodos sin proyecto son de antes de la
/// planilla por proyecto y valen para todos.
String payrollProjectName(AdminData d, String? projectId) =>
    projectId == null ? 'Todos los proyectos' : (d.projectById[projectId]?.name ?? 'Proyecto eliminado');

/// Fila de un periodo: fechas, estado y total (pagado o vista previa).
Widget payrollPeriodTile(
  BuildContext context,
  AdminStore store,
  AdminData d,
  PayrollPeriod per, {
  bool showProject = false,
}) {
  final total = per.paid
      ? d.payments.where((p) => p.periodId == per.id).fold<double>(0, (a, p) => a + p.net)
      : payrollPreview(
          d.reports,
          d.assignments,
          d.adjustments,
          per.start,
          per.end,
          projectId: per.projectId,
        ).fold<double>(0, (a, l) => a + l.net);
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Card(
      child: ListTile(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PeriodDetail(store: store, periodId: per.id),
          ),
        ),
        leading: Icon(per.paid ? Icons.check_circle : Icons.pending_outlined, color: per.paid ? Ox.green : Ox.yellow),
        title: Text('${fechaCorta(per.start)} al ${fecha(per.end)}'),
        subtitle: Text(
          [
            if (showProject) payrollProjectName(d, per.projectId),
            per.paid ? 'Pagado el ${fecha(per.paidAt)}' : 'Abierto',
          ].join(' · '),
        ),
        trailing: Text(quetzal0(total), style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    ),
  );
}

/// Crear un periodo a mano (las quincenas se crean solas; esto es para otros rangos).
Future<void> newPayrollPeriod(BuildContext context, AdminStore store, {String? projectId}) async {
  final d = store.data!;
  var project = projectId;
  if (project == null) {
    final candidates = d.projects.where((p) => p.status != 'completado').toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final all = candidates.isEmpty ? (d.projects.toList()..sort((a, b) => a.name.compareTo(b.name))) : candidates;
    if (all.isEmpty) {
      toast(context, 'Primero crea un proyecto', error: true);
      return;
    }
    project = all.length == 1
        ? all.first.id
        : await showModalBottomSheet<String>(
            context: context,
            backgroundColor: Ox.graphite,
            builder: (c) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('¿De qué proyecto?', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  for (final p in all) ListTile(title: Text(p.name), onTap: () => Navigator.pop(c, p.id)),
                ],
              ),
            ),
          );
    if (project == null || !context.mounted) return;
  }
  final now = DateTime.now();
  final (qs, qe) = quincenaOf(now);
  final (ps, pe) = quincenaOf(qs.subtract(const Duration(days: 1)));
  final weekStart = dayOnly(now).subtract(Duration(days: now.weekday - 1));
  final options = <String, (DateTime, DateTime)>{
    'Quincena actual (${fechaCorta(qs)} – ${fechaCorta(qe)})': (qs, qe),
    'Quincena anterior (${fechaCorta(ps)} – ${fechaCorta(pe)})': (ps, pe),
    'Semana actual (${fechaCorta(weekStart)} – ${fechaCorta(weekStart.add(const Duration(days: 6)))})': (
      weekStart,
      weekStart.add(const Duration(days: 6)),
    ),
  };
  final choice = await showModalBottomSheet<Object>(
    context: context,
    backgroundColor: Ox.graphite,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '¿Qué periodo vas a pagar en ${payrollProjectName(d, project)}?',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          for (final e in options.entries) ListTile(title: Text(e.key), onTap: () => Navigator.pop(c, e.value)),
          ListTile(title: const Text('Otro rango de fechas…'), onTap: () => Navigator.pop(c, 'custom')),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  (DateTime, DateTime)? range;
  if (choice == 'custom') {
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: DateTime(now.year + 1));
    if (r != null) range = (r.start, r.end);
  } else {
    range = choice as (DateTime, DateTime);
  }
  if (range == null || !context.mounted) return;
  final overlap = d.periods
      .where((p) => p.appliesTo(project) && !(range!.$2.isBefore(p.start) || range.$1.isAfter(p.end)))
      .firstOrNull;
  if (overlap != null) {
    toast(
      context,
      'Ya hay un periodo de ${fechaCorta(overlap.start)} a ${fechaCorta(overlap.end)} en ese proyecto que se cruza con esas fechas.',
      error: true,
    );
    return;
  }
  if (await guard(context, () => Repo.createPeriod(project!, range!.$1, range.$2), ok: 'Periodo creado')) {
    store.reload();
  }
}
