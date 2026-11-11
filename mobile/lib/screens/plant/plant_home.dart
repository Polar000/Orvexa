import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../calc.dart';
import '../../data.dart';
import '../../models.dart';
import '../../pdf_docs.dart';
import '../../plant.dart';
import '../../plant_report.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'plant_settings.dart';

/// Módulo de planta: lo que ve el encargado al entrar (y el admin desde su menú).
/// Hoy: cuánto hizo cada grupo. Avance: contra el total de la planta. Pagos: cuánto se debe a cada grupo.
class PlantHome extends StatefulWidget {
  final Profile me;

  /// Abierto desde el menú del admin (muestra flecha atrás en vez de cerrar sesión).
  final bool fromAdmin;

  /// Para pruebas: de dónde salen los datos.
  final Future<PlantData> Function()? loader;
  const PlantHome({super.key, required this.me, this.fromAdmin = false, this.loader});
  @override
  State<PlantHome> createState() => _PlantHomeState();
}

class _PlantHomeState extends State<PlantHome> {
  int _tab = 0;
  late Future<PlantData> _f = (widget.loader ?? PlantRepo.load)();

  Future<void> _reload() async {
    final f = (widget.loader ?? PlantRepo.load)();
    setState(() {
      _f = f;
    });
    await f;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PlantData>(
    future: _f,
    builder: (context, snap) {
      final d = snap.data;
      return Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              if (!widget.fromAdmin) ...[const Logo(size: 30), const SizedBox(width: 10)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d?.plant.name ?? 'Planta', overflow: TextOverflow.ellipsis),
                    Text(
                      widget.fromAdmin ? 'GRUPOS DE LA PLANTA' : 'ENCARGADO · ${widget.me.display.toUpperCase()}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, letterSpacing: 1.4, color: Ox.lightGray),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(tooltip: 'Actualizar', icon: const Icon(Icons.refresh), onPressed: _reload),
            if (d != null)
              IconButton(
                tooltip: 'Grupos y precios',
                icon: const Icon(Icons.tune),
                onPressed: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => PlantSettings(data: d)));
                  _reload();
                },
              ),
            if (!widget.fromAdmin)
              IconButton(
                tooltip: 'Cerrar sesión',
                icon: const Icon(Icons.logout),
                onPressed: () async {
                  if (await confirm(context, 'Cerrar sesión', '¿Salir de la app?', action: 'Salir')) {
                    await db.auth.signOut();
                  }
                },
              ),
          ],
        ),
        // Al recargar (por ejemplo, después de guardar) se sigue mostrando lo que había, con una barrita
        // arriba; así no se borra la pantalla ni se pierde el día elegido.
        body: d == null
            ? (snap.hasError ? ErrorRetry(snap.error!, _reload) : const Center(child: CircularProgressIndicator()))
            : Column(
                children: [
                  SizedBox(
                    height: 2,
                    child: snap.connectionState == ConnectionState.done ? null : const LinearProgressIndicator(),
                  ),
                  Expanded(child: _body(d)),
                ],
              ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.edit_calendar_outlined),
              selectedIcon: Icon(Icons.edit_calendar),
              label: 'Hoy',
            ),
            NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights),
              label: 'Avance',
            ),
            NavigationDestination(
              icon: Icon(Icons.payments_outlined),
              selectedIcon: Icon(Icons.payments),
              label: 'Pagos',
            ),
          ],
        ),
      );
    },
  );

  Widget _body(PlantData d) => d.crews.isEmpty
      ? EmptyState(
          icon: Icons.groups_outlined,
          title: 'Primero crea los grupos',
          body: 'Agrega los grupos de trabajo y pon el precio por estructura y por panel.',
          action: FilledButton.icon(
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => PlantSettings(data: d)));
              _reload();
            },
            icon: const Icon(Icons.tune),
            label: const Text('Grupos y precios'),
          ),
        )
      : RefreshIndicator(
          onRefresh: _reload,
          child: switch (_tab) {
            0 => _TodayTab(data: d, onSaved: _reload),
            1 => _ProgressTab(data: d),
            _ => _PayTab(data: d, onChanged: _reload),
          },
        );
}

// ------------------------------------------------------------------ Hoy: registrar lo de cada grupo
class _TodayTab extends StatefulWidget {
  final PlantData data;
  final Future<void> Function() onSaved;
  const _TodayTab({required this.data, required this.onSaved});
  @override
  State<_TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends State<_TodayTab> {
  DateTime _day = dayOnly(DateTime.now());
  final _s = <String, TextEditingController>{};
  final _p = <String, TextEditingController>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fill();
  }

  @override
  void didUpdateWidget(covariant _TodayTab old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _fill();
  }

  @override
  void dispose() {
    for (final c in [..._s.values, ..._p.values]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Pone en los campos lo ya registrado para el día elegido.
  void _fill() {
    for (final c in widget.data.crews) {
      final r = widget.data.reportOf(c.id, _day);
      (_s[c.id] ??= TextEditingController()).text = r == null || r.structures == 0 ? '' : '${r.structures}';
      (_p[c.id] ??= TextEditingController()).text = r == null || r.panels == 0 ? '' : '${r.panels}';
    }
  }

  void _setDay(DateTime d) {
    final today = dayOnly(DateTime.now());
    if (d.isAfter(today)) return;
    setState(() {
      _day = dayOnly(d);
      _fill();
    });
  }

  int _val(TextEditingController? c) => int.tryParse(c?.text.trim() ?? '') ?? 0;

  /// Grupos que se muestran ese día: los activos y los que ya tienen registro ese día.
  List<Crew> get _crews =>
      widget.data.crews.where((c) => c.active || widget.data.reportOf(c.id, _day) != null).toList();

  Future<void> _save() async {
    final rows = <({String crewId, int structures, int panels, String? notes})>[];
    for (final c in _crews) {
      final s = _val(_s[c.id]), p = _val(_p[c.id]);
      final prev = widget.data.reportOf(c.id, _day);
      // Solo lo que cambió; un grupo en cero sin registro previo no se guarda.
      if (prev == null && s == 0 && p == 0) continue;
      if (prev != null && prev.structures == s && prev.panels == p) continue;
      rows.add((crewId: c.id, structures: s, panels: p, notes: prev?.notes));
    }
    if (rows.isEmpty) {
      toast(context, 'No hay cambios que guardar');
      return;
    }
    setState(() => _saving = true);
    final ok = await guard(context, () => PlantRepo.saveDay(_day, rows), ok: 'Guardado');
    if (mounted) setState(() => _saving = false);
    if (ok) await widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final locked = d.isPaid(_day);
    final today = dayOnly(DateTime.now());
    var totS = 0, totP = 0;
    var totQ = 0.0;
    for (final c in _crews) {
      final s = _val(_s[c.id]), p = _val(_p[c.id]);
      totS += s;
      totP += p;
      final prev = d.reportOf(c.id, _day);
      // Lo ya guardado con su precio; lo nuevo con el precio actual.
      totQ += prev != null && prev.structures == s && prev.panels == p
          ? prev.amount
          : s * d.plant.priceStructure + p * d.plant.pricePanel;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Día anterior',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _setDay(_day.subtract(const Duration(days: 1))),
            ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () async {
                  final p = await showDatePicker(
                    context: context,
                    initialDate: _day,
                    firstDate: DateTime(2024),
                    lastDate: today,
                  );
                  if (p != null) _setDay(p);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    children: [
                      Text(
                        _day == today ? 'Hoy' : diaSemana(_day),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(fecha(_day), style: const TextStyle(fontSize: 12, color: Ox.lightGray)),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Día siguiente',
              icon: const Icon(Icons.chevron_right),
              onPressed: _day.isBefore(today) ? () => _setDay(_day.add(const Duration(days: 1))) : null,
            ),
          ],
        ),
        if (locked)
          Card(
            color: Ox.green.withValues(alpha: 0.1),
            child: const ListTile(
              leading: Icon(Icons.lock_outline, color: Ox.green),
              title: Text('Día pagado'),
              subtitle: Text('Ya se pagó; no se puede cambiar. Para corregirlo, deshaz el último pago en Pagos.'),
            ),
          ),
        const SizedBox(height: 4),
        for (final c in _crews)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (c.leader ?? '').isEmpty ? c.name : '${c.name} · ${c.leader}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _numField(_s[c.id]!, 'Estructuras', locked)),
                      const SizedBox(width: 10),
                      Expanded(child: _numField(_p[c.id]!, 'Paneles', locked)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Card(
          color: Ox.yellow.withValues(alpha: 0.08),
          child: ListTile(
            title: Text('${number(totS)} estructuras · ${number(totP)} paneles'),
            subtitle: const Text('Total del día'),
            trailing: Text(
              quetzal(totQ),
              style: const TextStyle(fontWeight: FontWeight.w800, color: Ox.yellow, fontSize: 16),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!locked)
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: Text(_day == today ? 'GUARDAR LO DE HOY' : 'GUARDAR ${fechaCorta(_day).toUpperCase()}'),
          ),
      ],
    );
  }

  Widget _numField(TextEditingController c, String label, bool locked) => TextField(
    controller: c,
    enabled: !locked,
    keyboardType: TextInputType.number,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(labelText: label, hintText: '0'),
  );
}

// ------------------------------------------------------------------ Avance de la planta
class _ProgressTab extends StatelessWidget {
  final PlantData data;
  const _ProgressTab({required this.data});

  @override
  Widget build(BuildContext context) {
    final d = data;
    final today = dayOnly(DateTime.now());
    final todayReports = d.reports.where((r) => r.date == today);
    // Totales por grupo (todo el trabajo).
    final byCrew = <String, (int, int, double)>{};
    for (final r in d.reports) {
      final t = byCrew[r.crewId] ?? (0, 0, 0.0);
      byCrew[r.crewId] = (t.$1 + r.structures, t.$2 + r.panels, t.$3 + r.amount);
    }
    final crewRows = byCrew.entries.toList()..sort((a, b) => b.value.$3.compareTo(a.value.$3));
    // Últimos días con trabajo.
    final byDay = <DateTime, (int, int)>{};
    for (final r in d.reports) {
      final t = byDay[r.date] ?? (0, 0);
      byDay[r.date] = (t.$1 + r.structures, t.$2 + r.panels);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => guard(context, () => _sharePdf(d)),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => guard(context, () => _shareXlsx(d)),
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('Excel'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _progressCard(context, 'Estructuras', d.structuresDone, d.plant.totalStructures),
        _progressCard(context, 'Paneles', d.panelsDone, d.plant.totalPanels),
        Card(
          child: ListTile(
            leading: const Icon(Icons.today_outlined, color: Ox.yellow),
            title: Text(
              '${number(todayReports.fold(0, (a, r) => a + r.structures))} estructuras · '
              '${number(todayReports.fold(0, (a, r) => a + r.panels))} paneles',
            ),
            subtitle: const Text('Hecho hoy'),
          ),
        ),
        const SectionTitle('Por grupo (todo el trabajo)'),
        for (final e in crewRows)
          Card(
            child: ListTile(
              dense: true,
              title: Text(d.crewById[e.key]?.name ?? 'Grupo eliminado'),
              subtitle: Text('${number(e.value.$1)} estructuras · ${number(e.value.$2)} paneles'),
              trailing: Text(quetzal0(e.value.$3), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        if (days.isNotEmpty) ...[
          const SectionTitle('Últimos días'),
          for (final day in days.take(14))
            ListTile(
              dense: true,
              title: Text(diaSemana(day)),
              trailing: Text('${number(byDay[day]!.$1)} estr. · ${number(byDay[day]!.$2)} pan.'),
            ),
        ],
      ],
    );
  }

  Widget _progressCard(BuildContext context, String label, int done, int total) {
    final pct = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(
                  total > 0 ? '${(pct * 100).toStringAsFixed(0)} %' : '',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Ox.yellow),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (total > 0) ProgressBar(pct),
            const SizedBox(height: 6),
            Text(
              total > 0
                  ? '${number(done)} de ${number(total)} · faltan ${number((total - done).clamp(0, total))}'
                  : '${number(done)} hechas · pon el total de la planta en Grupos y precios',
              style: const TextStyle(fontSize: 12, color: Ox.lightGray),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ Pagos a los grupos
class _PayTab extends StatelessWidget {
  final PlantData data;
  final Future<void> Function() onChanged;
  const _PayTab({required this.data, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final d = data;
    final today = dayOnly(DateTime.now());
    final from = d.nextPayStart;
    final pending = d.pending(today);
    final total = pending.fold<double>(0, (a, l) => a + l.amount);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        SectionTitle(from == null || from.isAfter(today) ? 'Por pagar' : 'Por pagar desde el ${fecha(from)}'),
        if (pending.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No hay trabajo pendiente de pago.', style: TextStyle(color: Ox.lightGray)),
          ),
        for (final l in pending) _lineTile(l),
        if (pending.isNotEmpty) ...[
          Card(
            color: Ox.yellow.withValues(alpha: 0.08),
            child: ListTile(
              title: const Text('Total por pagar hasta hoy'),
              trailing: Text(
                quetzal(total),
                style: const TextStyle(fontWeight: FontWeight.w800, color: Ox.yellow, fontSize: 16),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => _pay(context, from!, today),
            icon: const Icon(Icons.lock_outline),
            label: const Text('PAGAR HASTA…'),
          ),
        ],
        if (d.payouts.isNotEmpty) ...[
          const SectionTitle('Pagos hechos'),
          for (final (i, p) in d.payouts.indexed) _payoutCard(context, p, last: i == 0),
        ],
      ],
    );
  }

  Widget _lineTile(CrewPayoutLine l) => Card(
    child: ListTile(
      dense: true,
      title: Text((l.leader ?? '').isEmpty ? l.crewName : '${l.crewName} · ${l.leader}'),
      subtitle: Text('${l.days} días · ${number(l.structures)} estructuras · ${number(l.panels)} paneles'),
      trailing: Text(quetzal(l.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
    ),
  );

  Future<void> _pay(BuildContext context, DateTime from, DateTime today) async {
    // Elegir hasta qué día se paga (por defecto ayer si hoy todavía no hay registro, si no hoy).
    final hasToday = data.reports.any((r) => r.date == today);
    final initial = hasToday || from == today ? today : today.subtract(const Duration(days: 1));
    final until = await showDatePicker(
      context: context,
      helpText: 'PAGAR HASTA EL DÍA',
      initialDate: initial.isBefore(from) ? from : initial,
      firstDate: from,
      lastDate: today,
    );
    if (until == null || !context.mounted) return;
    final lines = data.pending(until);
    if (lines.isEmpty) {
      toast(context, 'No hay trabajo por pagar hasta esa fecha', error: true);
      return;
    }
    final total = lines.fold<double>(0, (a, l) => a + l.amount);
    final ok = await confirm(
      context,
      'Pagar del ${fechaCorta(from)} al ${fechaCorta(until)}',
      [
        for (final l in lines) '${l.crewName}: ${quetzal(l.amount)}',
        '',
        'Total: ${quetzal(total)}',
        '',
        'Esos días quedan cerrados y ya no se pueden cambiar.',
      ].join('\n'),
      action: 'Pagar',
    );
    if (!ok || !context.mounted) return;
    if (await guard(context, () => PlantRepo.pay(until), ok: 'Pago registrado')) await onChanged();
  }

  Widget _payoutCard(BuildContext context, CrewPayout p, {required bool last}) => Card(
    child: ExpansionTile(
      shape: const Border(),
      leading: const Icon(Icons.check_circle, color: Ox.green),
      title: Text('${fechaCorta(p.start)} al ${fecha(p.end)}'),
      subtitle: Text('Pagado el ${fecha(p.paidAt)}'),
      trailing: Text(quetzal0(p.total), style: const TextStyle(fontWeight: FontWeight.w800)),
      children: [
        for (final l in p.lines) _lineTile(l),
        OverflowBar(
          alignment: MainAxisAlignment.end,
          children: [
            if (last)
              TextButton.icon(
                icon: const Icon(Icons.undo, size: 18),
                label: const Text('Deshacer pago'),
                onPressed: () async {
                  if (!await confirm(
                    context,
                    'Deshacer pago',
                    'Los días del ${fechaCorta(p.start)} al ${fechaCorta(p.end)} vuelven a quedar abiertos para corregir. '
                        'Úsalo solo si el pago se registró por error.',
                    action: 'Deshacer',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (await guard(context, PlantRepo.undoLastPayout, ok: 'Pago deshecho')) await onChanged();
                },
              ),
          ],
        ),
      ],
    ),
  );
}

// ------------------------------------------------------------------ descargar el avance
String _fileName(PlantData d, String ext) {
  final name = d.plant.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_|_$'), '');
  return 'avance_${name.isEmpty ? 'planta' : name}_${dateKey(DateTime.now())}.$ext';
}

Future<void> _sharePdf(PlantData d) async {
  final bytes = await plantProgressPdf(PlantSummary(d));
  await Printing.sharePdf(bytes: bytes, filename: _fileName(d, 'pdf'));
}

/// Guarda el Excel en una carpeta temporal y abre el menú de compartir (WhatsApp, correo, Drive…).
Future<void> _shareXlsx(PlantData d) async {
  final bytes = plantProgressXlsx(PlantSummary(d));
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/${_fileName(d, 'xlsx')}');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
      subject: 'Avance de ${d.plant.name}',
    ),
  );
}
