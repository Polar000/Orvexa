import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'offline.dart';

SupabaseClient get db => Supabase.instance.client;

/// Usuarios sin "@" se convierten en usuario@orvexa.app (los crea el admin).
String loginEmail(String userOrEmail) {
  final u = userOrEmail.trim().toLowerCase();
  return u.contains('@') ? u : '${u.replaceAll(RegExp(r'[^a-z0-9._-]'), '')}@orvexa.app';
}

class AppError implements Exception {
  final String message;
  AppError(this.message);
  @override
  String toString() => message;
}

String friendlyError(Object e) {
  if (e is AppError) return e.message;
  if (e is AuthException) {
    if (e.message.toLowerCase().contains('invalid login')) return 'Usuario o contraseña incorrectos';
    return e.message;
  }
  if (e is PostgrestException) {
    if (e.code == '23505') return 'Ya existe un registro para ese día / dato duplicado';
    if (e.code == '23503') return 'No se puede borrar: está siendo usado en otro registro';
    if (e.code == '42501') return 'No tienes permiso para esta acción';
    return e.message;
  }
  if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] != null) return d['error'].toString();
    return 'Error del servidor (${e.status})';
  }
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('Failed host lookup') || s.contains('ClientException')) {
    return 'Sin conexión a internet';
  }
  return s;
}

class Repo {
  // ------------------------------------------------------------ sesión
  static Future<Profile?> myProfile() async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) return null;
    try {
      final m = await db.from('profiles').select().eq('id', uid).maybeSingle();
      if (m != null) await LocalCache.put('profile_$uid', m);
      return m == null ? null : Profile.fromMap(m);
    } catch (e) {
      // Sin señal: usar el perfil guardado para que el operador pueda seguir trabajando.
      if (!isNetworkError(e)) rethrow;
      final c = await LocalCache.get('profile_$uid');
      if (c == null) rethrow;
      return Profile.fromMap(Map<String, dynamic>.from(c.$1));
    }
  }

  static Future<bool> needsSetup() async => (await db.rpc('needs_setup')) == true;

  static Future<void> signIn(String user, String password) =>
      db.auth.signInWithPassword(email: loginEmail(user), password: password);

  static Future<Map<String, dynamic>> _adminUsers(Map<String, dynamic> body) async {
    final res = await db.functions.invoke('admin-users', body: body);
    final data = res.data;
    if (data is Map && data['error'] != null) throw AppError(data['error'].toString());
    return Map<String, dynamic>.from(data as Map);
  }

  static Future<void> bootstrapAdmin(String fullName, String username, String password) =>
      _adminUsers({'action': 'bootstrap', 'full_name': fullName, 'username': username, 'password': password});

  /// Crea el usuario y devuelve su id.
  static Future<String> createUser({
    required String fullName,
    required String username,
    required String password,
    required UserRole role,
    String? phone,
  }) async {
    final created = await _adminUsers({
      'action': 'create',
      'full_name': fullName,
      'username': username,
      'password': password,
      // Encargado y cliente se crean como operador y luego se les cambia el rol:
      // así funciona aunque la función admin-users publicada sea de antes de esos roles.
      'role': (role == UserRole.encargado || role == UserRole.cliente) ? UserRole.operador.name : role.name,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
    });
    final id = created['id']?.toString();
    if (id == null) throw AppError('No se pudo crear el usuario');
    if (role == UserRole.encargado || role == UserRole.cliente) await updateUser(id, {'role': role.name});
    return id;
  }

  static Future<void> updateUser(String id, Map<String, dynamic> patch) =>
      _adminUsers({'action': 'update', 'id': id, ...patch});

  static Future<void> setPassword(String id, String password) =>
      _adminUsers({'action': 'password', 'id': id, 'password': password});

  // ------------------------------------------------------------ admin: todo junto
  static Future<AdminData> loadAdmin() async {
    final since = DateTime.now().subtract(const Duration(days: 400));
    final r = await Future.wait([
      db.from('profiles').select().order('full_name'),
      db.from('machines').select().order('name'),
      db.from('projects').select().order('created_at', ascending: false),
      db.from('assignments').select().order('created_at', ascending: false),
      db.from('daily_reports').select().gte('report_date', dateKey(since)).order('report_date', ascending: false),
      db.from('maintenance_logs').select().order('log_date', ascending: false),
      db.from('expenses').select().order('due_date'),
      db.from('company_settings').select().eq('id', 1).maybeSingle(),
      db.from('maintenance_plans').select().order('label'),
      db.from('fuel_logs').select().gte('log_date', dateKey(since)).order('log_date', ascending: false),
      db.from('payroll_adjustments').select().order('adj_date', ascending: false),
      db.from('payroll_periods').select().order('start_date', ascending: false),
      db.from('payroll_payments').select().order('person_name'),
      db.from('project_clients').select(),
    ]);
    List<Map<String, dynamic>> l(int i) => List<Map<String, dynamic>>.from(r[i] as List);
    return AdminData(
      profiles: l(0).map(Profile.fromMap).toList(),
      machines: l(1).map(Machine.fromMap).toList(),
      projects: l(2).map(Project.fromMap).toList(),
      assignments: l(3).map(Assignment.fromMap).toList(),
      reports: l(4).map((m) => DailyReport.fromMap(m)).toList(),
      maintenance: l(5).map((m) => MaintenanceLog.fromMap(m)).toList(),
      expenses: l(6).map(Expense.fromMap).toList(),
      settings: CompanySettings.fromMap(r[7] as Map<String, dynamic>?),
      plans: l(8).map(MaintenancePlan.fromMap).toList(),
      fuel: l(9).map((m) => FuelLog.fromMap(m)).toList(),
      adjustments: l(10).map(PayrollAdjustment.fromMap).toList(),
      periods: l(11).map(PayrollPeriod.fromMap).toList(),
      payments: l(12).map(PayrollPayment.fromMap).toList(),
      projectClients: l(13).map(ProjectClient.fromMap).toList(),
    );
  }

  // ------------------------------------------------------------ clientes
  static Future<void> addProjectClient(String projectId, String clientId) =>
      db.from('project_clients').upsert({'project_id': projectId, 'client_id': clientId});
  static Future<void> removeProjectClient(String projectId, String clientId) =>
      db.from('project_clients').delete().eq('project_id', projectId).eq('client_id', clientId);

  /// Deja al cliente con exactamente estos proyectos.
  static Future<void> setClientProjects(String clientId, Set<String> projectIds) async {
    await db.from('project_clients').delete().eq('client_id', clientId);
    if (projectIds.isNotEmpty) {
      await db.from('project_clients').insert([
        for (final id in projectIds) {'project_id': id, 'client_id': clientId},
      ]);
    }
  }

  static Future<ClientData> loadClient() async {
    final r = await Future.wait([db.rpc('client_projects'), db.rpc('company_public')]);
    final rows = List<Map<String, dynamic>>.from(r[0] as List);
    final company = List<Map<String, dynamic>>.from(r[1] as List);
    return ClientData(
      projects: rows.map(Project.fromMap).toList(),
      activeMachines: {for (final m in rows) m['id'] as String: (m['active_machines'] as num?)?.toInt() ?? 0},
      company: CompanyInfo.fromMap(company.isEmpty ? null : company.first),
    );
  }

  static Future<ClientProjectData> loadClientProject(String projectId) async {
    final rows = List<Map<String, dynamic>>.from(
      await db.rpc('client_reports', params: {'p_project': projectId}) as List,
    );
    final machines = <String, Machine>{};
    final reports = <DailyReport>[];
    for (final m in rows) {
      final mid = m['machine_id'] as String;
      machines[mid] ??= Machine(
        id: mid,
        name: (m['machine_name'] ?? '') as String,
        type: 'otra',
        status: 'en_proyecto',
        operatorDailyPay: 0,
        helperDailyPay: 0,
      );
      reports.add(DailyReport.fromMap({...m, 'assignment_id': '', 'project_id': projectId}));
    }
    return ClientProjectData(reports, machines);
  }

  // ------------------------------------------------------------ planes de mantenimiento
  static Future<void> savePlan(String? id, Map<String, dynamic> m) async {
    id == null
        ? await db.from('maintenance_plans').insert(m)
        : await db.from('maintenance_plans').update(m).eq('id', id);
  }

  static Future<void> deletePlan(String id) => db.from('maintenance_plans').delete().eq('id', id);

  // ------------------------------------------------------------ combustible
  static Future<void> deleteFuel(String id) => db.from('fuel_logs').delete().eq('id', id);

  // ------------------------------------------------------------ planilla
  static Future<void> saveAdjustment(Map<String, dynamic> m) => db.from('payroll_adjustments').insert(m);
  static Future<void> deleteAdjustment(String id) => db.from('payroll_adjustments').delete().eq('id', id);
  static Future<void> createPeriod(String projectId, DateTime start, DateTime end) => db.from('payroll_periods').insert(
    {'project_id': projectId, 'start_date': dateKey(start), 'end_date': dateKey(end)},
  );
  static Future<void> deletePeriod(String id) => db.from('payroll_periods').delete().eq('id', id);

  /// [until]: último día que se paga (si el periodo aún no termina, el resto queda en un periodo nuevo).
  static Future<void> closePayroll(String id, {DateTime? until}) =>
      db.rpc('close_payroll', params: {'p_period': id, if (until != null) 'p_until': dateKey(until)});
  static Future<void> reopenPayroll(String id) => db.rpc('reopen_payroll', params: {'p_period': id});

  static Future<void> saveMachine(String? id, Map<String, dynamic> m) async {
    id == null ? await db.from('machines').insert(m) : await db.from('machines').update(m).eq('id', id);
  }

  static Future<void> deleteMachine(String id) => db.from('machines').delete().eq('id', id);

  static Future<void> saveProject(String? id, Map<String, dynamic> m) async {
    id == null ? await db.from('projects').insert(m) : await db.from('projects').update(m).eq('id', id);
  }

  static Future<void> setProjectStatus(String id, String status) =>
      db.from('projects').update({'status': status}).eq('id', id);

  static Future<void> deleteProject(String id) => db.from('projects').delete().eq('id', id);

  static Future<void> saveAssignment(String? id, Map<String, dynamic> m) async {
    if (id == null) {
      await db.from('assignments').insert(m);
      await db.from('machines').update({'status': 'en_proyecto'}).eq('id', m['machine_id']);
    } else {
      await db.from('assignments').update(m).eq('id', id);
    }
  }

  static Future<void> endAssignment(Assignment a) async {
    await db.from('assignments').update({'active': false, 'end_date': dateKey(DateTime.now())}).eq('id', a.id);
    final others = await db.from('assignments').select('id').eq('machine_id', a.machineId).eq('active', true);
    if ((others as List).isEmpty) {
      await db.from('machines').update({'status': 'disponible'}).eq('id', a.machineId).eq('status', 'en_proyecto');
    }
  }

  static Future<void> saveExpense(String? id, Map<String, dynamic> m) async {
    id == null ? await db.from('expenses').insert(m) : await db.from('expenses').update(m).eq('id', id);
  }

  static Future<void> deleteExpense(String id) => db.from('expenses').delete().eq('id', id);

  static Future<void> saveSettings(Map<String, dynamic> m) =>
      db.from('company_settings').update({...m, 'updated_at': DateTime.now().toIso8601String()}).eq('id', 1);

  /// Historial de correcciones de un reporte (solo lo puede leer el admin).
  static Future<List<ReportChange>> reportChanges(String reportId) async {
    final rows = await db
        .from('daily_report_changes')
        .select('*, profiles(full_name)')
        .eq('report_id', reportId)
        .order('changed_at', ascending: false);
    return rows.map(ReportChange.fromMap).toList();
  }

  static Future<void> deleteReport(String id) => db.from('daily_reports').delete().eq('id', id);

  // ------------------------------------------------------------ operador
  /// Datos del operador. Con señal los guarda en el teléfono; sin señal usa la última copia.
  static Future<OperatorData> loadOperator(String uid) async {
    try {
      final raw = await _fetchOperatorRaw(uid).timeout(const Duration(seconds: 20));
      await LocalCache.put('operator_$uid', raw);
      return OperatorData.fromRaw(raw);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      final c = await LocalCache.get('operator_$uid');
      if (c == null) rethrow;
      return OperatorData.fromRaw(Map<String, dynamic>.from(c.$1), cachedAt: c.$2);
    }
  }

  static Future<Map<String, dynamic>> _fetchOperatorRaw(String uid) async {
    final asg = List<Map<String, dynamic>>.from(
      await db
          .from('assignments')
          .select()
          .or('operator_id.eq.$uid,helper_id.eq.$uid')
          .order('active', ascending: false)
          .order('start_date', ascending: false),
    );
    final payroll = await Future.wait([
      db.from('payroll_payments').select().eq('person_id', uid).order('created_at', ascending: false).limit(30),
      db.from('payroll_periods').select().order('start_date', ascending: false).limit(30),
      db.from('payroll_adjustments').select().eq('person_id', uid).order('adj_date', ascending: false).limit(60),
    ]);
    final pay = {'payments': payroll[0], 'periods': payroll[1], 'adjustments': payroll[2]};
    if (asg.isEmpty) {
      return {
        'assignments': [],
        'projects': [],
        'machines': [],
        'reports': [],
        'maintenance': [],
        'people': {},
        ...pay,
      };
    }
    final pIds = asg.map((a) => a['project_id']).toSet().toList();
    final mIds = asg.map((a) => a['machine_id']).toSet().toList();
    final aIds = asg.map((a) => a['id'] as String).toList();
    final r = await Future.wait([
      db.from('projects').select().inFilter('id', pIds),
      db.from('machines').select().inFilter('id', mIds),
      db
          .from('daily_reports')
          .select()
          .inFilter('assignment_id', aIds)
          .order('report_date', ascending: false)
          .limit(400),
      db.from('maintenance_logs').select().inFilter('machine_id', mIds).order('log_date', ascending: false).limit(60),
      Future.wait(aIds.map((id) => db.rpc('assignment_people', params: {'p_assignment': id}))),
      db.from('maintenance_plans').select().inFilter('machine_id', mIds),
      db.from('fuel_logs').select().inFilter('machine_id', mIds).order('log_date', ascending: false).limit(60),
    ]);
    final peopleRows = r[4];
    final people = <String, dynamic>{};
    for (var i = 0; i < aIds.length; i++) {
      final rows = peopleRows[i] as List;
      if (rows.isNotEmpty) people[aIds[i]] = [rows.first['operator_name'], rows.first['helper_name']];
    }
    return {
      'assignments': asg,
      'projects': r[0],
      'machines': r[1],
      'reports': r[2],
      'maintenance': r[3],
      'people': people,
      'plans': r[5],
      'fuel': r[6],
      ...pay,
    };
  }

  static Future<void> saveReport({
    String? id,
    required String assignmentId,
    required DateTime date,
    required int units,
    double? hours,
    required bool helperPresent,
    String? notes,
    double downtimeHours = 0,
    String? downtimeReason,
    bool payDay = true,
    double? hourMeter,
  }) async {
    final m = {
      'hour_meter': hourMeter,
      'downtime_hours': downtimeHours,
      'downtime_reason': downtimeHours > 0 ? downtimeReason : null,
      'pay_day': payDay,
      'assignment_id': assignmentId,
      'report_date': dateKey(date),
      'units_done': units,
      'hours_worked': hours,
      'helper_present': helperPresent,
      'notes': notes,
    };
    id == null ? await db.from('daily_reports').insert(m) : await db.from('daily_reports').update(m).eq('id', id);
  }

  static Future<void> addMaintenance({
    required String machineId,
    String? projectId,
    required DateTime date,
    required String type,
    required String description,
    double? hourMeter,
    double cost = 0,
  }) => db.from('maintenance_logs').insert({
    'machine_id': machineId,
    'project_id': projectId,
    'log_date': dateKey(date),
    'type': type,
    'description': description,
    'hour_meter': hourMeter,
    'cost': cost,
  });

  static Future<void> deleteMaintenance(String id) => db.from('maintenance_logs').delete().eq('id', id);
}

class AdminData {
  final List<Profile> profiles;
  final List<Machine> machines;
  final List<Project> projects;
  final List<Assignment> assignments;
  final List<DailyReport> reports;
  final List<MaintenanceLog> maintenance;
  final List<Expense> expenses;
  final CompanySettings settings;
  final List<MaintenancePlan> plans;
  final List<FuelLog> fuel;
  final List<PayrollAdjustment> adjustments;
  final List<PayrollPeriod> periods;
  final List<PayrollPayment> payments;
  final List<ProjectClient> projectClients;
  AdminData({
    required this.profiles,
    required this.machines,
    required this.projects,
    required this.assignments,
    required this.reports,
    required this.maintenance,
    required this.expenses,
    required this.settings,
    this.plans = const [],
    this.fuel = const [],
    this.adjustments = const [],
    this.periods = const [],
    this.payments = const [],
    this.projectClients = const [],
  });
  late final Map<String, Profile> profileById = {for (final p in profiles) p.id: p};
  late final Map<String, Machine> machineById = {for (final m in machines) m.id: m};
  late final Map<String, Project> projectById = {for (final p in projects) p.id: p};
  String personName(String? id) => id == null ? '—' : (profileById[id]?.display ?? 'Usuario eliminado');
  List<Profile> clientsOf(String projectId) => [
    for (final pc in projectClients.where((x) => x.projectId == projectId))
      if (profileById[pc.clientId] != null) profileById[pc.clientId]!,
  ];
  List<Project> projectsOfClient(String clientId) => [
    for (final pc in projectClients.where((x) => x.clientId == clientId))
      if (projectById[pc.projectId] != null) projectById[pc.projectId]!,
  ];
}

/// Lo que ve un cliente: sus proyectos (sin precios) y los datos de contacto de la empresa.
class ClientData {
  final List<Project> projects;
  final Map<String, int> activeMachines;
  final CompanyInfo company;
  ClientData({required this.projects, required this.activeMachines, required this.company});
}

/// Producción de un proyecto para el cliente (sin pagos, personal ni notas).
class ClientProjectData {
  final List<DailyReport> reports;
  final Map<String, Machine> machines;
  ClientProjectData(this.reports, this.machines);
}

class OperatorData {
  final List<MaintenancePlan> plans;
  final List<FuelLog> fuel;
  final List<PayrollPayment> payments;
  final List<PayrollPeriod> periods;
  final List<PayrollAdjustment> adjustments;
  final DateTime? cachedAt; // si viene de la copia guardada (sin señal)
  final List<Assignment> assignments;
  final Map<String, Project> projects;
  final Map<String, Machine> machines;
  final List<DailyReport> reports;
  final List<MaintenanceLog> maintenance;
  final Map<String, (String?, String?)> people; // assignmentId -> (operador, ayudante)
  OperatorData({
    required this.assignments,
    required this.projects,
    required this.machines,
    required this.reports,
    required this.maintenance,
    required this.people,
    this.cachedAt,
    this.plans = const [],
    this.fuel = const [],
    this.payments = const [],
    this.periods = const [],
    this.adjustments = const [],
  });

  factory OperatorData.fromRaw(Map<String, dynamic> raw, {DateTime? cachedAt}) {
    List<Map<String, dynamic>> l(String k) =>
        (raw[k] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final people = <String, (String?, String?)>{};
    (raw['people'] as Map? ?? {}).forEach((k, v) {
      final list = v as List;
      people[k as String] = (list[0] as String?, list[1] as String?);
    });
    return OperatorData(
      assignments: l('assignments').map(Assignment.fromMap).toList(),
      projects: {for (final m in l('projects')) m['id'] as String: Project.fromMap(m)},
      machines: {for (final m in l('machines')) m['id'] as String: Machine.fromMap(m)},
      reports: l('reports').map((m) => DailyReport.fromMap(m)).toList(),
      maintenance: l('maintenance').map((m) => MaintenanceLog.fromMap(m)).toList(),
      people: people,
      cachedAt: cachedAt,
      plans: l('plans').map(MaintenancePlan.fromMap).toList(),
      fuel: l('fuel').map((m) => FuelLog.fromMap(m)).toList(),
      payments: l('payments').map(PayrollPayment.fromMap).toList(),
      periods: l('periods').map(PayrollPeriod.fromMap).toList(),
      adjustments: l('adjustments').map(PayrollAdjustment.fromMap).toList(),
    );
  }
}
