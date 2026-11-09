import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/data.dart';
import 'package:orvexa_app/models.dart';
import 'package:orvexa_app/screens/admin/admin_shell.dart';
import 'package:orvexa_app/screens/admin/project_detail.dart';
import 'package:orvexa_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Servidor falso que recuerda lo que se guardó en proyectos.
class _FakeServer extends http.BaseClient {
  final patches = <Map<String, dynamic>>[];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    if (r.method == 'PATCH' && r.url.path.endsWith('/rest/v1/projects')) {
      patches.add(jsonDecode((r as http.Request).body) as Map<String, dynamic>);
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

AdminData _data(String status) => AdminData(
  profiles: [],
  machines: [],
  projects: [
    Project(
      id: 'p1',
      name: 'Zacapa',
      type: 'hincado',
      status: status,
      billingMode: 'por_unidad',
      totalUnits: 1000,
      dailyTarget: 200,
      pricePerUnit: 18,
      dailyRate: 0,
      startDate: DateTime(2026, 11, 6),
      workDaysPerWeek: 6,
    ),
  ],
  assignments: [],
  reports: [],
  maintenance: [],
  expenses: [],
  settings: CompanySettings.fromMap(null),
  plans: [],
  fuel: [],
  adjustments: [],
  periods: [],
  payments: [],
);

void main() {
  final server = _FakeServer();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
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

  Future<void> open(WidgetTester t, String status) async {
    t.view.physicalSize = const Size(1200, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = AdminStore()..data = _data(status);
    await t.pumpWidget(MaterialApp(home: ProjectDetail(store: store, projectId: 'p1')));
    await t.pump();
  }

  testWidgets('el estado se cambia con un toque, sin entrar a editar', (t) async {
    await open(t, 'planificado');
    final selector = find.byKey(const Key('project-status'));
    for (final label in ['Planificado', 'Activo', 'Pausado']) {
      expect(find.descendant(of: selector, matching: find.text(label)), findsOneWidget);
    }
    expect(find.descendant(of: selector, matching: find.text('Completado')), findsNothing);

    await t.tap(find.descendant(of: selector, matching: find.text('Activo')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump();

    expect(server.patches.last, {'status': 'activo'});
  });

  testWidgets('un proyecto completado no ofrece el selector', (t) async {
    await open(t, 'completado');
    expect(find.byKey(const Key('project-status')), findsNothing);
    expect(find.text('Completado'), findsOneWidget);
  });
}
