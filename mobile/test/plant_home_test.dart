import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/calc.dart';
import 'package:orvexa_app/models.dart';
import 'package:orvexa_app/plant.dart';
import 'package:orvexa_app/screens/plant/plant_home.dart';
import 'package:orvexa_app/theme.dart';

void main() {
  setUpAll(() async {
    useGoogleFonts = false;
    await initializeDateFormatting('es');
  });

  final today = dayOnly(DateTime.now());
  PlantData data() => PlantData(
    plant: Plant(name: 'Planta Solara', totalStructures: 1000, totalPanels: 20000, priceStructure: 15, pricePanel: 3),
    crews: [for (var i = 1; i <= 5; i++) Crew(id: 'g$i', name: 'Grupo $i', leader: 'Jefe $i', active: true)],
    reports: [
      CrewReport(id: 'a', crewId: 'g1', date: today, structures: 10, panels: 200, amount: 750),
      CrewReport(
        id: 'b',
        crewId: 'g2',
        date: today.subtract(const Duration(days: 1)),
        structures: 8,
        panels: 150,
        amount: 570,
      ),
    ],
    payouts: [],
  );

  Future<void> open(WidgetTester t, {Future<PlantData> Function()? loader}) async {
    t.view.physicalSize = const Size(400, 860); // teléfono
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: orvexaTheme(),
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: PlantHome(
          me: Profile(id: 'e1', fullName: 'Carlos Martínez', role: UserRole.encargado, active: true),
          loader: loader ?? () async => data(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Hoy: muestra los 5 grupos con lo registrado y el total del día', (t) async {
    await open(t);
    expect(find.text('Planta Solara'), findsOneWidget);
    expect(find.text('Grupo 1 · Jefe 1'), findsOneWidget);
    expect(find.text('Grupo 5 · Jefe 5', skipOffstage: false), findsOneWidget);
    expect(find.text('10'), findsOneWidget); // estructuras del grupo 1 hoy
    expect(find.text('Q750.00', skipOffstage: false), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Avance y Pagos se dibujan sin errores', (t) async {
    await open(t);
    await t.tap(find.text('Avance'));
    await t.pumpAndSettle();
    expect(find.text('18 de 1,000 · faltan 982'), findsOneWidget);
    await t.tap(find.text('Pagos'));
    await t.pumpAndSettle();
    expect(find.text('PAGAR HASTA…'), findsOneWidget);
    expect(find.text('Q1,320.00'), findsOneWidget); // total por pagar
    expect(t.takeException(), isNull);
  });

  testWidgets('al recargar (como después de guardar) no se borra la pantalla ni vuelve a hoy', (t) async {
    var calls = 0;
    final slow = Completer<PlantData>();
    await open(
      t,
      loader: () {
        calls++;
        return calls == 1 ? Future.value(data()) : slow.future;
      },
    );
    await t.tap(find.byTooltip('Día anterior'));
    await t.pumpAndSettle();
    expect(find.text('Hoy'), findsOneWidget); // solo la pestaña de abajo
    await t.tap(find.byTooltip('Actualizar'));
    await t.pump();
    // mientras carga: sigue el día elegido y los grupos, con la barrita arriba
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Grupo 1 · Jefe 1'), findsOneWidget);
    expect(find.text('8'), findsOneWidget); // estructuras del grupo 2 ayer
    slow.complete(data());
    await t.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('8'), findsOneWidget); // sigue en ayer
  });
}
