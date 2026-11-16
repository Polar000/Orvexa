// Módulo de planta: grupos que hacen estructuras y paneleo, registro diario y pago por unidad.
// Separado del resto (proyectos, máquinas, planilla de operadores).

import 'calc.dart';
import 'data.dart';
import 'models.dart';
import 'offline.dart';

double _d(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse(v.toString()) ?? 0);
int _i(dynamic v) => v == null ? 0 : (v is num ? v.toInt() : int.tryParse(v.toString()) ?? 0);
DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
DateTime _day(dynamic v) => dayOnly(DateTime.parse(v.toString()));

class Plant {
  final String name;
  final int totalStructures;
  final int totalPanels;
  final double priceStructure; // Q por estructura
  final double pricePanel; // Q por panel
  Plant({
    required this.name,
    required this.totalStructures,
    required this.totalPanels,
    required this.priceStructure,
    required this.pricePanel,
  });
  factory Plant.fromMap(Map<String, dynamic> m) => Plant(
    name: m['name'] ?? 'Planta',
    totalStructures: _i(m['total_structures']),
    totalPanels: _i(m['total_panels']),
    priceStructure: _d(m['price_structure']),
    pricePanel: _d(m['price_panel']),
  );
  static final empty = Plant(name: 'Planta', totalStructures: 0, totalPanels: 0, priceStructure: 0, pricePanel: 0);
}

class Crew {
  final String id;
  final String name;
  final String? leader;
  final String? phone;
  final bool active;
  Crew({required this.id, required this.name, this.leader, this.phone, required this.active});
  factory Crew.fromMap(Map<String, dynamic> m) =>
      Crew(id: m['id'], name: m['name'] ?? '', leader: m['leader'], phone: m['phone'], active: m['active'] ?? true);
}

class CrewReport {
  final String id;
  final String crewId;
  final DateTime date;
  final int structures;
  final int panels;
  final double amount; // Q, con el precio del día
  final String? notes;
  final bool pending; // guardado en el teléfono, todavía sin enviar
  CrewReport({
    required this.id,
    required this.crewId,
    required this.date,
    required this.structures,
    required this.panels,
    required this.amount,
    this.notes,
    this.pending = false,
  });
  factory CrewReport.fromMap(Map<String, dynamic> m, {bool pending = false}) => CrewReport(
    id: m['id'],
    crewId: m['crew_id'],
    date: _day(m['report_date']),
    structures: _i(m['structures']),
    panels: _i(m['panels']),
    amount: _d(m['amount']),
    notes: m['notes'],
    pending: pending,
  );
}

class CrewPayoutLine {
  final String? crewId;
  final String crewName;
  final String? leader;
  final int days;
  final int structures;
  final int panels;
  final double amount;
  CrewPayoutLine({
    this.crewId,
    required this.crewName,
    this.leader,
    required this.days,
    required this.structures,
    required this.panels,
    required this.amount,
  });
  factory CrewPayoutLine.fromMap(Map<String, dynamic> m) => CrewPayoutLine(
    crewId: m['crew_id'],
    crewName: m['crew_name'] ?? '',
    leader: m['leader'],
    days: _i(m['days']),
    structures: _i(m['structures']),
    panels: _i(m['panels']),
    amount: _d(m['amount']),
  );
}

class CrewPayout {
  final String id;
  final DateTime start;
  final DateTime end;
  final DateTime? paidAt;
  final List<CrewPayoutLine> lines;
  CrewPayout({required this.id, required this.start, required this.end, this.paidAt, required this.lines});
  double get total => lines.fold(0, (a, l) => a + l.amount);
}

class PlantData {
  final Plant plant;
  final List<Crew> crews;
  final List<CrewReport> reports; // todos, del más reciente al más antiguo
  final List<CrewPayout> payouts; // del más reciente al más antiguo
  final DateTime? cachedAt; // sin señal: fecha de la copia guardada en el teléfono
  PlantData({required this.plant, required this.crews, required this.reports, required this.payouts, this.cachedAt});

  /// Lo del servidor más lo que sigue en el teléfono (lo del teléfono gana).
  PlantData withPending(List<OutboxItem> pending) {
    if (pending.isEmpty) return this;
    final local = [
      for (final it in pending) CrewReport.fromMap({...it.payload, 'id': it.id}, pending: true),
    ];
    final keys = {for (final r in local) '${r.crewId}|${dateKey(r.date)}'};
    return PlantData(
      plant: plant,
      crews: crews,
      reports: [
        ...local,
        ...reports.where((r) => !keys.contains('${r.crewId}|${dateKey(r.date)}')),
      ]..sort((a, b) => b.date.compareTo(a.date)),
      payouts: payouts,
      cachedAt: cachedAt,
    );
  }

  int get pendingCount => reports.where((r) => r.pending).length;

  late final Map<String, Crew> crewById = {for (final c in crews) c.id: c};
  List<Crew> get activeCrews => crews.where((c) => c.active).toList();

  /// Último día pagado: los registros hasta ese día ya no se pueden cambiar.
  DateTime? get paidUntil => payouts.isEmpty ? null : payouts.map((p) => p.end).reduce((a, b) => a.isAfter(b) ? a : b);
  bool isPaid(DateTime day) => paidUntil != null && !dayOnly(day).isAfter(paidUntil!);

  int get structuresDone => reports.fold(0, (a, r) => a + r.structures);
  int get panelsDone => reports.fold(0, (a, r) => a + r.panels);

  CrewReport? reportOf(String crewId, DateTime day) =>
      reports.where((r) => r.crewId == crewId && r.date == dayOnly(day)).firstOrNull;

  /// Ritmo de los últimos 14 días (por día de calendario, así ya cuenta los descansos) y la fecha en
  /// que se llegaría a [total] a ese paso. Null si no hay total, ya se terminó o no hay trabajo reciente.
  ({double perDay, DateTime end})? estimate(int Function(CrewReport) pick, int total, {DateTime? now}) {
    if (total <= 0 || reports.isEmpty) return null;
    final done = reports.fold(0, (a, r) => a + pick(r));
    if (done >= total) return null;
    final today = dayOnly(now ?? DateTime.now());
    // Si hoy todavía no se registra nada, el ritmo se mide hasta ayer.
    final last = reports.any((r) => r.date == today) ? today : today.subtract(const Duration(days: 1));
    final first = reports.map((r) => r.date).reduce((a, b) => a.isBefore(b) ? a : b);
    var from = last.subtract(const Duration(days: 13));
    if (first.isAfter(from)) from = first;
    final days = last.difference(from).inDays + 1;
    if (days <= 0) return null;
    final recent = reports
        .where((r) => !r.date.isBefore(from) && !r.date.isAfter(last))
        .fold(0, (a, r) => a + pick(r));
    if (recent <= 0) return null;
    final perDay = recent / days;
    return (perDay: perDay, end: today.add(Duration(days: ((total - done) / perDay).ceil())));
  }

  /// Primer día que entraría en el próximo pago.
  DateTime? get nextPayStart {
    if (paidUntil != null) return paidUntil!.add(const Duration(days: 1));
    if (reports.isEmpty) return null;
    return reports.map((r) => r.date).reduce((a, b) => a.isBefore(b) ? a : b);
  }

  /// Lo que se debe a cada grupo desde el último pago hasta [until] (mismo cálculo que el servidor).
  List<CrewPayoutLine> pending(DateTime until) {
    final from = nextPayStart;
    if (from == null) return [];
    final byCrew = <String, List<CrewReport>>{};
    for (final r in reports) {
      if (r.date.isBefore(from) || r.date.isAfter(dayOnly(until))) continue;
      byCrew.putIfAbsent(r.crewId, () => []).add(r);
    }
    final out = [
      for (final e in byCrew.entries)
        CrewPayoutLine(
          crewId: e.key,
          crewName: crewById[e.key]?.name ?? 'Grupo eliminado',
          leader: crewById[e.key]?.leader,
          days: e.value.where((r) => r.structures > 0 || r.panels > 0).length,
          structures: e.value.fold(0, (a, r) => a + r.structures),
          panels: e.value.fold(0, (a, r) => a + r.panels),
          amount: e.value.fold(0.0, (a, r) => a + r.amount),
        ),
    ]..sort((a, b) => a.crewName.compareTo(b.crewName));
    return out;
  }
}

class PlantRepo {
  /// Con señal guarda una copia en el teléfono; sin señal usa la última copia.
  static Future<PlantData> load() async {
    try {
      final raw = await _fetch().timeout(const Duration(seconds: 20));
      await LocalCache.put('plant', raw);
      return fromRaw(raw);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      final c = await LocalCache.get('plant');
      if (c == null) rethrow;
      return fromRaw(Map<String, dynamic>.from(c.$1), cachedAt: c.$2);
    }
  }

  static Future<Map<String, dynamic>> _fetch() async {
    final r = await Future.wait([
      db.from('plant').select().eq('id', 1).maybeSingle(),
      db.from('crews').select().order('name'),
      db.from('crew_reports').select().order('report_date', ascending: false),
      db.from('crew_payouts').select('*, crew_payout_lines(*)').order('end_date', ascending: false),
    ]);
    return {'plant': r[0], 'crews': r[1], 'reports': r[2], 'payouts': r[3]};
  }

  static PlantData fromRaw(Map<String, dynamic> raw, {DateTime? cachedAt}) {
    List<Map<String, dynamic>> l(String k) =>
        ((raw[k] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return PlantData(
      cachedAt: cachedAt,
      plant: raw['plant'] == null ? Plant.empty : Plant.fromMap(Map<String, dynamic>.from(raw['plant'] as Map)),
      crews: l('crews').map(Crew.fromMap).toList(),
      reports: l('reports').map((m) => CrewReport.fromMap(m)).toList(),
      payouts: [
        for (final m in l('payouts'))
          CrewPayout(
            id: m['id'],
            start: _day(m['start_date']),
            end: _day(m['end_date']),
            paidAt: _date(m['paid_at']),
            lines:
                ((m['crew_payout_lines'] as List?) ?? [])
                    .map((e) => CrewPayoutLine.fromMap(Map<String, dynamic>.from(e as Map)))
                    .toList()
                  ..sort((a, b) => a.crewName.compareTo(b.crewName)),
          ),
      ],
    );
  }

  static Future<void> savePlant(Map<String, dynamic> m) =>
      db.from('plant').update({...m, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', 1);

  static Future<void> saveCrew(String? id, Map<String, dynamic> m) =>
      id == null ? db.from('crews').insert(m) : db.from('crews').update(m).eq('id', id);

  /// Guarda lo de un día: un registro por grupo (se reemplaza si ya existía).
  static Future<void> saveDay(
    DateTime day,
    List<({String crewId, int structures, int panels, String? notes})> rows,
  ) async {
    final upserts = [
      for (final r in rows)
        {
          'crew_id': r.crewId,
          'report_date': dateKey(day),
          'structures': r.structures,
          'panels': r.panels,
          'notes': r.notes,
        },
    ];
    if (upserts.isNotEmpty) await db.from('crew_reports').upsert(upserts, onConflict: 'crew_id,report_date');
  }

  static Future<void> deleteReport(String id) => db.from('crew_reports').delete().eq('id', id);

  static Future<void> pay(DateTime until) => db.rpc('pay_crews', params: {'p_until': dateKey(until)});

  static Future<void> undoLastPayout() => db.rpc('undo_last_crew_payout');
}
