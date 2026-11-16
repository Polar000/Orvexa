import 'package:flutter/material.dart';

import '../../plant.dart';
import '../../theme.dart';
import '../../widgets.dart';

/// Datos de la planta (nombre, totales, precios) y los grupos de trabajo.
class PlantSettings extends StatefulWidget {
  final PlantData data;

  /// Sin señal: se puede ver, pero los cambios necesitan conexión.
  final bool offline;
  const PlantSettings({super.key, required this.data, this.offline = false});
  @override
  State<PlantSettings> createState() => _PlantSettingsState();
}

class _PlantSettingsState extends State<PlantSettings> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.data.plant.name);
  late final _totS = TextEditingController(text: _n(widget.data.plant.totalStructures));
  late final _totP = TextEditingController(text: _n(widget.data.plant.totalPanels));
  late final _priceS = TextEditingController(text: _n(widget.data.plant.priceStructure));
  late final _priceP = TextEditingController(text: _n(widget.data.plant.pricePanel));
  late List<Crew> _crews = [...widget.data.crews];
  bool _saving = false;

  static String _n(num v) => v == 0 ? '' : numText(v);

  @override
  void dispose() {
    for (final c in [_name, _totS, _totP, _priceS, _priceP]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _savePlant() async {
    if (!_key.currentState!.validate()) return;
    final priceChanged =
        (parseNum(_priceS.text) ?? 0) != widget.data.plant.priceStructure ||
        (parseNum(_priceP.text) ?? 0) != widget.data.plant.pricePanel;
    if (priceChanged &&
        widget.data.reports.isNotEmpty &&
        !await confirm(
          context,
          'Cambiar precios',
          'El precio nuevo se usa desde hoy para los registros nuevos. Lo ya registrado se queda con el precio de su día.',
          action: 'Cambiar',
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    await guard(
      context,
      () => PlantRepo.savePlant({
        'name': _name.text.trim().isEmpty ? 'Planta' : _name.text.trim(),
        'total_structures': int.tryParse(_totS.text.trim()) ?? 0,
        'total_panels': int.tryParse(_totP.text.trim()) ?? 0,
        'price_structure': parseNum(_priceS.text) ?? 0,
        'price_panel': parseNum(_priceP.text) ?? 0,
      }),
      ok: 'Planta guardada',
    );
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _reloadCrews() async {
    final d = await PlantRepo.load();
    if (mounted) setState(() => _crews = d.crews);
  }

  Future<void> _editCrew([Crew? c]) async {
    final name = TextEditingController(text: c?.name ?? 'Grupo ${_crews.length + 1}');
    final leader = TextEditingController(text: c?.leader ?? '');
    final phone = TextEditingController(text: c?.phone ?? '');
    var active = c?.active ?? true;
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          backgroundColor: Ox.graphite,
          title: Text(c == null ? 'Nuevo grupo' : 'Editar grupo'),
          content: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Field(name, 'Nombre del grupo', required: true),
                  Field(leader, 'Jefe de grupo', hint: 'A quién se le paga'),
                  Field(phone, 'Teléfono', number: true),
                  if (c != null)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Activo'),
                      subtitle: const Text('Si ya no trabaja, desactívalo; su historial se queda.'),
                      value: active,
                      onChanged: (v) => set(() => active = v),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            TextButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await guard(
      context,
      () => PlantRepo.saveCrew(c?.id, {
        'name': name.text.trim(),
        'leader': leader.text.trim().isEmpty ? null : leader.text.trim(),
        'phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
        'active': active,
      }),
      ok: 'Grupo guardado',
    )) {
      await _reloadCrews();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Grupos y precios')),
    floatingActionButton: widget.offline
        ? null
        : FloatingActionButton.extended(
            heroTag: 'crewFab',
            onPressed: () => _editCrew(),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text('Grupo', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
    body: Form(
      key: _key,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          if (widget.offline)
            Card(
              color: Ox.yellow.withValues(alpha: 0.1),
              child: const ListTile(
                leading: Icon(Icons.cloud_off, color: Ox.yellow),
                title: Text('Sin señal'),
                subtitle: Text('Para cambiar grupos, totales o precios necesitas conexión a internet.'),
              ),
            ),
          Field(_name, 'Nombre de la planta', required: true),
          const SectionTitle('Total de la planta'),
          Row(
            children: [
              Expanded(child: Field(_totS, 'Estructuras', number: true)),
              const SizedBox(width: 10),
              Expanded(child: Field(_totP, 'Paneles', number: true)),
            ],
          ),
          const SectionTitle('Pago a los grupos'),
          Row(
            children: [
              Expanded(child: Field(_priceS, 'Por estructura', number: true, decimal: true, prefix: 'Q ')),
              const SizedBox(width: 10),
              Expanded(child: Field(_priceP, 'Por panel', number: true, decimal: true, prefix: 'Q ')),
            ],
          ),
          FilledButton.icon(
            onPressed: _saving || widget.offline ? null : _savePlant,
            icon: const Icon(Icons.save_outlined),
            label: const Text('GUARDAR PLANTA'),
          ),
          SectionTitle('Grupos (${_crews.where((c) => c.active).length} activos)'),
          if (_crews.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Agrega los grupos con “+ Grupo”.', style: TextStyle(color: Ox.lightGray)),
            ),
          for (final c in _crews)
            Card(
              child: ListTile(
                leading: Icon(Icons.groups_outlined, color: c.active ? Ox.yellow : Ox.lightGray),
                title: Text(c.name, style: TextStyle(color: c.active ? null : Ox.lightGray)),
                subtitle: Text(
                  [
                    if ((c.leader ?? '').isNotEmpty) 'Jefe: ${c.leader}',
                    if ((c.phone ?? '').isNotEmpty) c.phone!,
                    if (!c.active) 'Inactivo',
                  ].join(' · '),
                ),
                trailing: widget.offline ? null : const Icon(Icons.edit_outlined, size: 18),
                onTap: widget.offline ? null : () => _editCrew(c),
              ),
            ),
        ],
      ),
    ),
  );
}
