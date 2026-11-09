import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/data.dart';
import 'package:orvexa_app/models.dart';
import 'package:orvexa_app/screens/admin/admin_shell.dart';
import 'package:orvexa_app/screens/admin/assignment_form.dart';
import 'package:orvexa_app/screens/admin/project_form.dart';
import 'package:orvexa_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Servidor falso que recuerda lo que se guardó.
class _FakeServer extends http.BaseClient {
  final patches = <String, Map<String, dynamic>>{};
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    if (r.method == 'PATCH') {
      patches[r.url.pathSegments.last] = jsonDecode((r as http.Request).body) as Map<String, dynamic>;
      return http.StreamedResponse(const Stream.empty(), 204, request: r);
    }
    final body = r.url.path.endsWith('/company_settings') ? '{}' : '[]';
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: {'content-type': 'application/json'},
      request: r,
    );
  }
}

final _project = Project(
  id: 'p1',
  name: 'Zacapa',
  type: 'hincado',
  status: 'activo',
  billingMode: 'por_unidad',
  totalUnits: 5000,
  dailyTarget: 200,
  pricePerUnit: 18,
  dailyRate: 0,
  startDate: DateTime(2026, 11, 1),
  workDaysPerWeek: 6,
);

final _assignment = Assignment(
  id: 'a1',
  projectId: 'p1',
  machineId: 'm1',
  operatorId: 'op1',
  helperId: 'h1',
  operatorDailyPay: 150,
  helperDailyPay: 75,
  dailyTarget: 200,
  startDate: DateTime(2026, 11, 1),
  active: true,
);

AdminData _data({required bool withReports}) => AdminData(
  profiles: [
    Profile(id: 'op1', fullName: 'Joel', role: UserRole.operador, active: true),
    Profile(id: 'h1', fullName: 'Pedro', role: UserRole.ayudante, active: true),
  ],
  machines: [
    Machine(id: 'm1', name: 'HWL', type: 'hincadora', status: 'en_proyecto', operatorDailyPay: 150, helperDailyPay: 75),
  ],
  projects: [_project],
  assignments: [_assignment],
  reports: [
    if (withReports)
      DailyReport.fromMap({
        'id': 'r1',
        'assignment_id': 'a1',
        'project_id': 'p1',
        'machine_id': 'm1',
        'operator_id': 'op1',
        'report_date': '2026-11-06',
        'units_done': 510,
        'helper_present': true,
      }),
  ],
  maintenance: [],
  expenses: [],
  settings: CompanySettings.fromMap(null),
);

void main() {
  final server = _FakeServer();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    useGoogleFonts = false;
    await initializeDateFormatting('es');
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-key',
      httpClient: server,
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), autoRefreshToken: false),
    );
  });

  Future<void> show(WidgetTester t, Widget form) async {
    t.view.physicalSize = const Size(1200, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    server.patches.clear();
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => form)),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
  }

  bool enabled(WidgetTester t, String label) =>
      t.widget<TextFormField>(find.widgetWithText(TextFormField, label)).enabled;

  Future<void> save(WidgetTester t, String button) async {
    await t.tap(find.text(button));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
  }

  group('asignación', () {
    testWidgets('sin reportes, el pago se puede corregir', (t) async {
      final store = AdminStore()..data = _data(withReports: false);
      await show(t, AssignmentForm(store: store, project: _project, assignment: _assignment));
      expect(enabled(t, 'Pago diario al operador'), isTrue);
      expect(enabled(t, 'Pago diario al ayudante'), isTrue);
      expect(find.textContaining('quedó fijo'), findsNothing);
    });

    testWidgets('con reportes, el pago aparece fijo y no se envía al guardar', (t) async {
      final store = AdminStore()..data = _data(withReports: true);
      await show(t, AssignmentForm(store: store, project: _project, assignment: _assignment));
      expect(enabled(t, 'Pago diario al operador'), isFalse);
      expect(enabled(t, 'Pago diario al ayudante'), isFalse);
      expect(find.textContaining('quedó fijo'), findsOneWidget);

      await save(t, 'GUARDAR ASIGNACIÓN');
      final sent = server.patches['assignments']!;
      expect(sent.containsKey('operator_daily_pay'), isFalse);
      expect(sent.containsKey('helper_daily_pay'), isFalse);
      expect(sent['daily_target'], 200);
    });
  });

  group('proyecto', () {
    testWidgets('sin reportes, el cobro se puede corregir', (t) async {
      final store = AdminStore()..data = _data(withReports: false);
      await show(t, ProjectForm(store: store, project: _project));
      expect(enabled(t, 'Precio por inca'), isTrue);
      expect(find.textContaining('quedó fijo'), findsNothing);
    });

    testWidgets('con reportes, el cobro aparece fijo y no se envía al guardar', (t) async {
      final store = AdminStore()..data = _data(withReports: true);
      await show(t, ProjectForm(store: store, project: _project));
      expect(enabled(t, 'Precio por inca'), isFalse);
      final billing = t.widget<DropdownButtonFormField<String>>(
        find.ancestor(of: find.text('Se cobra'), matching: find.byType(DropdownButtonFormField<String>)),
      );
      expect(billing.onChanged, isNull);
      expect(find.textContaining('quedó fijo'), findsOneWidget);

      await save(t, 'GUARDAR PROYECTO');
      final sent = server.patches['projects']!;
      expect(sent.containsKey('price_per_unit'), isFalse);
      // La tarifa por día nunca se puso (0): según la regla se puede fijar una vez, así que no se bloquea.
      expect(sent['daily_rate'] ?? 0, 0);
      expect(sent.containsKey('billing_mode'), isFalse);
      expect(sent['total_units'], 5000);
    });
  });
}
