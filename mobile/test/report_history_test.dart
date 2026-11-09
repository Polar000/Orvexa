import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/models.dart';
import 'package:orvexa_app/screens/operator/report_form.dart';
import 'package:orvexa_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Servidor falso con el historial de un reporte.
class _FakeServer extends http.BaseClient {
  String? askedReport;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    Object body = <Object>[];
    if (r.url.path.endsWith('/rest/v1/daily_report_changes')) {
      askedReport = r.url.queryParameters['report_id'];
      body = [
        {
          'id': 2,
          'report_id': 'r1',
          'action': 'update',
          'changed_at': '2026-11-09T20:32:00Z',
          'before': {'units_done': 120, 'helper_present': true, 'notes': null},
          'after': {'units_done': 150, 'helper_present': false, 'notes': 'Lluvia'},
          'profiles': {'full_name': 'Joel'},
        },
      ];
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      200,
      headers: {'content-type': 'application/json'},
      request: r,
    );
  }
}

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

  testWidgets('el admin ve quién cambió el reporte y qué cambió', (t) async {
    t.view.physicalSize = const Size(1200, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final report = DailyReport.fromMap({
      'id': 'r1',
      'assignment_id': 'a1',
      'project_id': 'p1',
      'machine_id': 'm1',
      'operator_id': 'op1',
      'report_date': '2026-11-09',
      'units_done': 150,
      'helper_present': false,
    });
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: ReportForm(
          assignment: Assignment(
            id: 'a1',
            projectId: 'p1',
            machineId: 'm1',
            operatorId: 'op1',
            helperId: 'h1',
            operatorDailyPay: 100,
            helperDailyPay: 50,
            startDate: DateTime(2026, 11, 1),
            active: true,
          ),
          project: Project(
            id: 'p1',
            name: 'Zacapa',
            type: 'hincado',
            status: 'activo',
            billingMode: 'por_unidad',
            totalUnits: 1000,
            dailyTarget: 200,
            pricePerUnit: 18,
            dailyRate: 0,
            startDate: DateTime(2026, 11, 1),
            workDaysPerWeek: 6,
          ),
          machine: Machine(
            id: 'm1',
            name: 'HWL',
            type: 'hincadora',
            status: 'en_proyecto',
            operatorDailyPay: 100,
            helperDailyPay: 50,
          ),
          existing: report,
          asAdmin: true,
        ),
      ),
    );
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();

    expect(server.askedReport, 'eq.r1');
    expect(find.text('HISTORIAL DE CAMBIOS'), findsOneWidget);
    expect(find.textContaining('Joel'), findsOneWidget);
    expect(find.textContaining('Incas: 120 → 150'), findsOneWidget);
    expect(find.textContaining('Ayudante: Sí → No'), findsOneWidget);
    expect(find.textContaining('Observaciones: — → Lluvia'), findsOneWidget);
  });
}
