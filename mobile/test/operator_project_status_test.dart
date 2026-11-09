import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/calc.dart';
import 'package:orvexa_app/data.dart';
import 'package:orvexa_app/models.dart';
import 'package:orvexa_app/offline.dart';
import 'package:orvexa_app/reminders.dart';
import 'package:orvexa_app/screens/operator/operator_home.dart';
import 'package:orvexa_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Project _project(String status) => Project(
  id: 'p1',
  name: 'Zacapa',
  type: 'hincado',
  status: status,
  billingMode: 'por_unidad',
  totalUnits: 1000,
  dailyTarget: 200,
  pricePerUnit: 18,
  dailyRate: 0,
  startDate: DateTime(2026, 11, 1),
  workDaysPerWeek: 6,
);

Assignment _assignment() => Assignment(
  id: 'a1',
  projectId: 'p1',
  machineId: 'm1',
  operatorId: 'op1',
  operatorDailyPay: 100,
  helperDailyPay: 50,
  startDate: DateTime(2026, 11, 1),
  active: true,
);

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    Reminders.enabled = false;
    useGoogleFonts = false;
    await initializeDateFormatting('es');
  });

  Future<void> open(WidgetTester t, String status, {List<PayrollPeriod> periods = const []}) async {
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final outbox = Outbox(
      sender: (_) async {},
      connectivity: StreamController<List<ConnectivityResult>>.broadcast().stream,
    );
    addTearDown(outbox.dispose);
    await t.runAsync(() => outbox.init('op1'));
    final today = DateTime.now();
    Future<OperatorData> loader(String _) async => OperatorData(
      assignments: [_assignment()],
      projects: {'p1': _project(status)},
      machines: {
        'm1': Machine(
          id: 'm1',
          name: 'HWL',
          type: 'hincadora',
          status: 'en_proyecto',
          operatorDailyPay: 100,
          helperDailyPay: 50,
        ),
      },
      reports: [
        DailyReport.fromMap({
          'id': 'r1',
          'assignment_id': 'a1',
          'project_id': 'p1',
          'machine_id': 'm1',
          'operator_id': 'op1',
          'report_date': dateKey(today),
          'units_done': 50,
          'helper_present': true,
        }),
      ],
      maintenance: [],
      people: {'a1': ('Joel', null)},
      periods: periods,
    );
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: OperatorHome(
          me: Profile(id: 'op1', fullName: 'Joel', role: UserRole.operador, active: true),
          loader: loader,
          outbox: outbox,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  VoidCallback? reportButton(WidgetTester t) => t
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('CORREGIR REPORTE DE HOY'),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      )
      .onPressed;

  VoidCallback? outlined(WidgetTester t, String label) => t
      .widget<ButtonStyleButton>(
        find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
      )
      .onPressed;

  testWidgets('proyecto activo: se puede registrar y corregir', (t) async {
    await open(t, 'activo');
    expect(reportButton(t), isNotNull);
    expect(find.textContaining('se pueden registrar'), findsNothing);
    await t.tap(find.text('Historial'));
    await t.pumpAndSettle();
    expect(t.widget<ListTile>(find.byType(ListTile).first).onTap, isNotNull);
  });

  for (final status in ['planificado', 'pausado', 'completado']) {
    testWidgets('proyecto $status: registrar y corregir aparecen deshabilitados', (t) async {
      await open(t, status);
      expect(reportButton(t), isNull);
      expect(find.textContaining('se pueden registrar'), findsOneWidget);
      await t.tap(find.text('Historial'));
      await t.pumpAndSettle();
      expect(t.widget<ListTile>(find.byType(ListTile).first).onTap, isNull);
    });
  }

  testWidgets('planilla cerrada: no se registra ni corrige ese día aunque el proyecto esté activo', (t) async {
    final today = DateTime.now();
    await open(
      t,
      'activo',
      periods: [PayrollPeriod(id: 'q1', start: today.subtract(const Duration(days: 3)), end: today, status: 'pagado')],
    );
    expect(reportButton(t), isNull);
    expect(find.textContaining('planilla'), findsOneWidget);
    await t.tap(find.text('Historial'));
    await t.pumpAndSettle();
    expect(t.widget<ListTile>(find.byType(ListTile).first).onTap, isNull);
  });

  testWidgets('planilla abierta no bloquea nada', (t) async {
    final today = DateTime.now();
    await open(
      t,
      'activo',
      periods: [PayrollPeriod(id: 'q1', start: today.subtract(const Duration(days: 3)), end: today, status: 'abierto')],
    );
    expect(reportButton(t), isNotNull);
  });

  testWidgets('mantenimiento y combustible siguen disponibles', (t) async {
    await open(t, 'pausado');
    expect(outlined(t, 'Registrar mantenimiento'), isNotNull);
    expect(outlined(t, 'Registrar combustible'), isNotNull);
  });

  test('solo se recuerda reportar en proyectos activos', () {
    final mine = [_assignment()];
    expect(reportableAssignments(mine, {'p1': _project('activo')}, 'op1'), hasLength(1));
    for (final status in ['planificado', 'pausado', 'completado']) {
      expect(reportableAssignments(mine, {'p1': _project(status)}, 'op1'), isEmpty);
    }
    expect(reportableAssignments(mine, {'p1': _project('activo')}, 'otro'), isEmpty);
  });
}
