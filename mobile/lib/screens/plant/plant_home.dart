import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../calc.dart';
import '../../data.dart';
import '../../models.dart';
import '../../offline.dart';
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

  /// Para pruebas: dónde se guarda lo que no se ha enviado.
  final Outbox? outbox;
  const PlantHome({super.key, required this.me, this.fromAdmin = false, this.loader, this.outbox});
  @override
  State<PlantHome> createState() => _PlantHomeState();
}

class _PlantHomeState extends State<PlantHome> {
  int _tab = 0;
  late Future<PlantData> _f = (widget.loader ?? PlantRepo.load)();
  late final Outbox _outbox = widget.outbox ?? Outbox.instance;
  DateTime? _seenSync;

  // Datos ya unidos con lo pendiente; solo se rehacen si cambia algo, para no borrar lo que se está escribiendo.
  PlantData? _base, _merged;
  String _pendingSig = '';

  @override
  void initState() {
    super.initState();
    _outbox.addListener(_onOutbox);
    _outbox.init(widget.me.id);
  }

  @override
  void dispose() {
    _outbox.removeListener(_onOutbox);
    super.dispose();
  }

  void _onOutbox() {
    if (!mounted) return;
    // Cuando se envió algo pendiente, recargar para ver los datos del servidor.
    if (_outbox.lastSync != null && _outbox.lastSync != _seenSync && !_outbox.syncing) {
      _seenSync = _outbox.lastSync;
      _reload();
    } else {
      setState(() {});
    }
  }

  Future<void> _reload() async {
    final f = (widget.loader ?? PlantRepo.load)();
    setState(() {
      _f = f;
    });
    await f;
  }

  PlantData? _withPending(PlantData? base) {
    if (base == null) return null;
    final pending = _outbox.pendingCrewDays;
    final sig = pending.map((i) => '${i.id}:${i.payload['structures']}:${i.payload['panels']}:${i.payload['notes']}').join(',');
    if (!identical(base, _base) || sig != _pendingSig) {
      _base = base;
      _pendingSig = sig;
      _merged = base.withPending(pending);
    }
    return _merged;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PlantData>(
    future: _f,
    builder: (context, snap) {
      final d = _withPending(snap.data);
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
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => PlantSettings(data: d, offline: !_outbox.online || d.cachedAt != null)));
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
                  ?_syncBanner(d),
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
              await Navigator.push(context, MaterialPageRoute(builder: (_) => PlantSettings(data: d, offline: !_outbox.online || d.cachedAt != null)));
              _reload();
            },
            icon: const Icon(Icons.tune),
            label: const Text('Grupos y precios'),
          ),
        )
      : RefreshIndicator(
          onRefresh: _reload,
          child: switch (_tab) {
            0 => _TodayTab(data: d, outbox: _outbox, onSaved: _reload),
            1 => _ProgressTab(data: d),
            _ => _PayTab(data: d, pendingInPhone: _outbox.pendingCrewDays.length, onChanged: _reload),
          },
        );

  /// Aviso arriba: sin señal, guardado en el teléfono o rechazado por el servidor.
  Widget? _syncBanner(PlantData d) {
    final items = _outbox.pendingCrewDays;
    final failed = items.where((i) => i.error != null).length;
    final pending = items.length - failed;
    final offline = !_outbox.online || d.cachedAt != null;
    if (items.isEmpty && !offline) return null;
    final Color color;
    final IconData icon;
    final String text;
    if (failed > 0) {
      color = Ox.red;
      icon = Icons.error_outline;
      text = '$failed registro${failed == 1 ? '' : 's'} no se pudo guardar. Toca para ver.';
    } else if (offline) {
      color = Ox.yellow;
      icon = Icons.cloud_off;
      text = pending > 0
          ? 'Sin señal · $pending registro${pending == 1 ? '' : 's'} en el teléfono. Se enviarán solos.'
          : 'Sin señal · puedes seguir registrando, se guarda en el teléfono.';
    } else {
      color = Ox.blue;
      icon = Icons.cloud_upload_outlined;
      text = _outbox.syncing
          ? 'Enviando $pending registro${pending == 1 ? '' : 's'}…'
          : '$pending registro${pending == 1 ? '' : 's'} por enviar.';
    }
    return Material(
      color: color.withValues(alpha: 0.14),
      child: InkWell(
        onTap: items.isEmpty ? null : _showPending,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              _outbox.syncing
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: color))
                  : Icon(icon, color: color, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
              if (items.isNotEmpty) Icon(Icons.chevron_right, color: color, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showPending() async {
    final crews = _base?.crewById ?? {};
    await showModalBottomSheet(
      context: context,
      backgroundColor: Ox.graphite,
      isScrollControlled: true,
      builder: (c) => ListenableBuilder(
        listenable: _outbox,
        builder: (c, _) {
          final items = _outbox.pendingCrewDays;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Guardado en el teléfono', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  const Text('Se envían solos cuando hay señal.', style: TextStyle(color: Ox.lightGray)),
                  const SizedBox(height: 12),
                  if (items.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Todo enviado ✓')),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final it in items)
                          Card(
                            child: ListTile(
                              leading: Icon(
                                Icons.groups_outlined,
                                color: it.error == null ? Ox.yellow : Ox.red,
                              ),
                              title: Text(
                                '${crews[it.payload['crew_id']]?.name ?? 'Grupo'} · '
                                '${fechaCorta(DateTime.parse(it.payload['report_date']))}',
                              ),
                              subtitle: Text(
                                it.error ??
                                    '${it.payload['structures']} estructuras · ${it.payload['panels']} paneles',
                                style: TextStyle(color: it.error == null ? Ox.lightGray : Ox.red),
                              ),
                              trailing: it.error == null
                                  ? null
                                  : PopupMenuButton<String>(
                                      color: Ox.graphite,
                                      onSelected: (v) async {
                                        if (v == 'retry') await _outbox.retry(it);
                                        if (v == 'del' &&
                                            c.mounted &&
                                            await confirm(
                                              c,
                                              'Descartar',
                                              '¿Borrar este registro del teléfono? No se guardará.',
                                            )) {
                                          await _outbox.discard(it);
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(value: 'retry', child: Text('Reintentar')),
                                        PopupMenuItem(value: 'del', child: Text('Descartar')),
                                      ],
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _outbox.syncing || items.isEmpty ? null : _outbox.sync,
                    icon: const Icon(Icons.sync),
                    label: const Text('ENVIAR AHORA'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ Hoy: registrar lo de cada grupo
class _TodayTab extends StatefulWidget {
  final PlantData data;
  final Outbox outbox;
  final Future<void> Function() onSaved;
  const _TodayTab({required this.data, required this.outbox, required this.onSaved});
  @override
  State<_TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends State<_TodayTab> {
  DateTime _day = dayOnly(DateTime.now());
  final _s = <String, TextEditingController>{};
  final _p = <String, TextEditingController>{};
  final _notes = <String, String>{}; // nota del día por grupo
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
      _notes[c.id] = r?.notes ?? '';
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
    final plant = widget.data.plant;
    final rows = <({String crewId, int structures, int panels, String? notes, double amount})>[];
    for (final c in _crews) {
      final s = _val(_s[c.id]), p = _val(_p[c.id]);
      final prev = widget.data.reportOf(c.id, _day);
      // Solo lo que cambió; un grupo en cero sin registro previo no se guarda.
      final note = (_notes[c.id] ?? '').trim();
      if (prev == null && s == 0 && p == 0 && note.isEmpty) continue;
      if (prev != null && prev.structures == s && prev.panels == p && (prev.notes ?? '') == note) continue;
      rows.add((
        crewId: c.id,
        structures: s,
        panels: p,
        notes: note.isEmpty ? null : note,
        amount: s * plant.priceStructure + p * plant.pricePanel,
      ));
    }
    if (rows.isEmpty) {
      toast(context, 'No hay cambios que guardar');
      return;
    }
    setState(() => _saving = true);
    // Se guarda primero en el teléfono; si hay señal se envía de una vez.
    final sent = await widget.outbox.saveCrewDay(_day, rows);
    if (!mounted) return;
    setState(() => _saving = false);
    final failed = widget.outbox.pendingCrewDays.where((i) => i.error != null).firstOrNull;
    if (sent) {
      toast(context, 'Guardado');
      await widget.onSaved();
    } else if (failed != null) {
      toast(context, failed.error!, error: true);
    } else {
      toast(context, 'Guardado en el teléfono. Se enviará solo cuando haya señal.');
    }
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
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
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
        if (_day == today && _missingYesterday.isNotEmpty)
          Card(
            color: Ox.yellow.withValues(alpha: 0.1),
            child: ListTile(
              leading: const Icon(Icons.event_busy_outlined, color: Ox.yellow),
              title: Text(
                _missingYesterday.length == d.activeCrews.length
                    ? 'Ayer no se registró nada'
                    : 'Ayer faltó registrar ${_missingYesterday.length} grupo${_missingYesterday.length == 1 ? '' : 's'}',
              ),
              subtitle: Text(
                _missingYesterday.length == d.activeCrews.length
                    ? 'Toca para llenar el día de ayer.'
                    : '${_missingYesterday.map((c) => c.name).join(', ')}. Toca para llenarlo.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _setDay(today.subtract(const Duration(days: 1))),
            ),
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
        if (!locked)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 2, 4, 6),
            child: Text(
              'Toca + para sumar 1. Déjalo presionado para sumar 10.',
              style: TextStyle(fontSize: 12, color: Ox.lightGray),
            ),
          ),
        for (final c in _crews)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          (c.leader ?? '').isEmpty ? c.name : '${c.name} · ${c.leader}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (d.reportOf(c.id, _day)?.pending ?? false)
                        const Tooltip(
                          message: 'Guardado en el teléfono, falta enviar',
                          child: Icon(Icons.cloud_upload_outlined, size: 18, color: Ox.yellow),
                        ),
                      if (!locked)
                        IconButton(
                          tooltip: (_notes[c.id] ?? '').isEmpty ? 'Agregar nota' : 'Cambiar nota',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            (_notes[c.id] ?? '').isEmpty ? Icons.add_comment_outlined : Icons.sticky_note_2,
                            size: 20,
                            color: (_notes[c.id] ?? '').isEmpty ? Ox.lightGray : Ox.yellow,
                          ),
                          onPressed: () => _editNote(c),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  _counter(_s[c.id]!, 'Estructuras', locked),
                  _counter(_p[c.id]!, 'Paneles', locked),
                  _noteRow(c, locked),
                ],
              ),
            ),
          ),
      ],
    );
    // Total del día y botón de guardar fijos abajo: siempre a la vista mientras se cuenta.
    final bar = Material(
      color: Ox.graphite,
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total del día', style: TextStyle(fontSize: 12, color: Ox.lightGray)),
                      Text(
                        '${number(totS)} estructuras · ${number(totP)} paneles',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                Text(
                  quetzal(totQ),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Ox.yellow, fontSize: 18),
                ),
              ],
            ),
            if (!locked) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_outlined),
                label: Text(_day == today ? 'GUARDAR LO DE HOY' : 'GUARDAR ${fechaCorta(_day).toUpperCase()}'),
              ),
            ],
          ],
        ),
      ),
    );
    return Column(
      children: [
        Expanded(child: list),
        bar,
      ],
    );
  }

  /// Contador con botones grandes de − y +; el número también se puede escribir.
  Widget _counter(TextEditingController c, String label, bool locked) {
    void add(int n) {
      final v = (_val(c) + n).clamp(0, 99999);
      c.text = v == 0 ? '' : '$v';
      setState(() {});
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: Ox.lightGray))),
          _stepButton(Icons.remove, 'Quitar uno', locked || _val(c) == 0 ? null : add, -1),
          SizedBox(
            width: 76,
            child: TextField(
              controller: c,
              enabled: !locked,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: '0',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          _stepButton(Icons.add, 'Sumar uno', locked ? null : add, 1),
        ],
      ),
    );
  }

  /// Nota del día de un grupo (por qué fue un día bajo, por ejemplo). Se guarda junto con el conteo.
  Widget _noteRow(Crew c, bool locked) {
    final note = _notes[c.id] ?? '';
    if (note.isEmpty) return const SizedBox.shrink();
    return InkWell(
      onTap: locked ? null : () => _editNote(c),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          'Nota: $note',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: Ox.lightGray),
        ),
      ),
    );
  }

  Future<void> _editNote(Crew c) async {
    final ctrl = TextEditingController(text: _notes[c.id] ?? '');
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Ox.graphite,
        title: Text('Nota de ${c.name}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Por ejemplo: llovió, no llegó material…'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Listo')),
        ],
      ),
    );
    if (r != null && mounted) setState(() => _notes[c.id] = r);
  }

  /// Botón redondo del contador: un toque suma o quita 1; dejarlo presionado, 10.
  Widget _stepButton(IconData icon, String tip, void Function(int)? add, int sign) {
    final plus = sign > 0;
    final on = add != null;
    return Tooltip(
      message: tip,
      triggerMode: TooltipTriggerMode.manual, // dejar presionado es para sumar 10, no para ver la ayuda
      child: Material(
        color: !on ? Ox.darkGray.withValues(alpha: 0.5) : (plus ? Ox.yellow : Ox.darkGray),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: on ? () => add(sign) : null,
          onLongPress: on ? () => add(sign * 10) : null,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Icon(icon, size: 26, color: !on ? Ox.lightGray.withValues(alpha: 0.4) : (plus ? Ox.black : Ox.white)),
          ),
        ),
      ),
    );
  }

  /// Grupos activos sin registro ayer (para no olvidar llenarlo). Vacío si ayer ya está pagado,
  /// si la planta aún no tiene registros o si era domingo y nadie registró.
  List<Crew> get _missingYesterday {
    final d = widget.data;
    final y = dayOnly(DateTime.now()).subtract(const Duration(days: 1));
    if (d.isPaid(y) || !d.reports.any((r) => r.date.isBefore(y))) return [];
    final missing = d.activeCrews.where((c) => d.reportOf(c.id, y) == null).toList();
    if (missing.length == d.activeCrews.length && y.weekday == DateTime.sunday) return [];
    return missing;
  }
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
        _progressCard(
          context,
          'Estructuras',
          d.structuresDone,
          d.plant.totalStructures,
          d.estimate((r) => r.structures, d.plant.totalStructures),
        ),
        _progressCard(
          context,
          'Paneles',
          d.panelsDone,
          d.plant.totalPanels,
          d.estimate((r) => r.panels, d.plant.totalPanels),
        ),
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

  Widget _progressCard(
    BuildContext context,
    String label,
    int done,
    int total,
    ({double perDay, DateTime end})? eta,
  ) {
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
            if (total > 0 && done >= total)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Terminado', style: TextStyle(fontWeight: FontWeight.w700, color: Ox.green)),
              ),
            if (eta != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'A este paso termina el ${fecha(eta.end)} · unas ${number(eta.perDay.round())} por día',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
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
  final int pendingInPhone; // registros guardados en el teléfono que aún no llegan al servidor
  final Future<void> Function() onChanged;
  const _PayTab({required this.data, required this.pendingInPhone, required this.onChanged});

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
    // Si algo sigue en el teléfono, el pago saldría sin ese trabajo.
    if (pendingInPhone > 0) {
      toast(
        context,
        'Hay $pendingInPhone registro${pendingInPhone == 1 ? '' : 's'} sin enviar. '
        'Espera a tener señal para que entren en el pago.',
        error: true,
      );
      return;
    }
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
