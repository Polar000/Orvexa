import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/calc.dart';
import 'package:orvexa_app/models.dart';
import 'package:orvexa_app/offline.dart';
import 'package:orvexa_app/plant.dart';
import 'package:orvexa_app/screens/plant/plant_home.dart';
import 'package:orvexa_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  Future<void> open(WidgetTester t, {Future<PlantData> Function()? loader, OutboxSender? sender}) async {
    t.view.physicalSize = const Size(400, 860); // teléfono
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final outbox = Outbox(
      sender: sender ?? (_) async {},
      connectivity: StreamController<List<ConnectivityResult>>.broadcast().stream,
    );
    addTearDown(outbox.dispose);
    await t.runAsync(() => outbox.init('e1'));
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
          outbox: outbox,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Hoy: muestra los 5 grupos con lo registrado y el total del día', (t) async {
    await open(t);
    expect(find.text('Planta Solara'), findsOneWidget);
    expect(find.text('Grupo 1 · Jefe 1'), findsOneWidget);
    expect(find.text('10'), findsOneWidget); // estructuras del grupo 1 hoy
    expect(find.text('Q750.00'), findsOneWidget); // total del día, fijo abajo
    await t.scrollUntilVisible(find.text('Grupo 5 · Jefe 5'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Grupo 5 · Jefe 5'), findsOneWidget);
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

  testWidgets('los botones + y − cambian el número y el total del día', (t) async {
    await open(t);
    await t.tap(find.byTooltip('Sumar uno').first); // estructuras del grupo 1: 10 → 11
    await t.pump();
    expect(find.text('11'), findsOneWidget);
    expect(find.text('Q765.00', skipOffstage: false), findsOneWidget); // 750 + 15
    await t.tap(find.byTooltip('Quitar uno').first);
    await t.tap(find.byTooltip('Quitar uno').first);
    await t.pump();
    expect(find.text('9'), findsOneWidget);
    // En cero el botón de quitar no hace nada.
    final minus = t.widget<InkWell>(find.widgetWithIcon(InkWell, Icons.remove).at(2));
    expect(minus.onTap, isNull); // grupo 2 hoy no tiene nada
    // Dejar presionado suma 10.
    await t.longPress(find.byTooltip('Sumar uno').at(1)); // paneles del grupo 1: 200 → 210
    await t.pump();
    expect(find.text('210'), findsOneWidget);
  });

  testWidgets('avisa de los grupos que no registraron ayer y lleva a ese día', (t) async {
    final base = data();
    final old = CrewReport(
      id: 'c',
      crewId: 'g1',
      date: today.subtract(const Duration(days: 3)),
      structures: 1,
      panels: 0,
      amount: 15,
    );
    await open(
      t,
      loader: () async =>
          PlantData(plant: base.plant, crews: base.crews, reports: [...base.reports, old], payouts: []),
    );
    expect(find.text('Ayer faltó registrar 4 grupos'), findsOneWidget); // solo el grupo 2 registró ayer
    await t.tap(find.text('Ayer faltó registrar 4 grupos'));
    await t.pumpAndSettle();
    expect(find.text('8'), findsOneWidget); // ya está en ayer (grupo 2)
    expect(find.textContaining('Ayer faltó'), findsNothing);
  });

  testWidgets('sin señal: se guarda en el teléfono, se muestra el aviso y no deja pagar', (t) async {
    await open(t, sender: (_) async => throw Exception('SocketException: Failed host lookup'));
    await t.tap(find.byTooltip('Sumar uno').at(2)); // estructuras del grupo 2
    await t.tap(find.byTooltip('Sumar uno').at(2));
    await t.pump();
    await t.tap(find.text('GUARDAR LO DE HOY'));
    await t.pumpAndSettle();
    expect(find.text('Guardado en el teléfono. Se enviará solo cuando haya señal.'), findsOneWidget);
    expect(find.textContaining('Sin señal · 1 registro en el teléfono'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_upload_outlined), findsOneWidget); // marca en el grupo 2
    expect(find.text('2'), findsOneWidget); // sigue mostrando lo guardado
    // El avance ya cuenta lo guardado en el teléfono.
    await t.tap(find.text('Avance'));
    await t.pumpAndSettle();
    expect(find.text('20 de 1,000 · faltan 980'), findsOneWidget);
    // Pagar queda bloqueado hasta que se envíe.
    t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
    await t.tap(find.text('Pagos'));
    await t.pumpAndSettle();
    await t.tap(find.text('PAGAR HASTA…'));
    await t.pumpAndSettle();
    expect(find.textContaining('Hay 1 registro sin enviar'), findsOneWidget);
    expect(find.text('PAGAR HASTA EL DÍA'), findsNothing);
  });

  testWidgets('con señal se envía de una vez', (t) async {
    final sent = <OutboxItem>[];
    await open(t, sender: (it) async => sent.add(it));
    await t.tap(find.byTooltip('Sumar uno').at(2)); // estructuras del grupo 2
    await t.pump();
    await t.tap(find.text('GUARDAR LO DE HOY'));
    await t.pumpAndSettle();
    expect(find.text('Guardado'), findsOneWidget);
    expect(sent, hasLength(1));
    expect(sent.single.payload['crew_id'], 'g2');
    expect(sent.single.payload['structures'], 1);
    expect(find.textContaining('Sin señal'), findsNothing);
  });

  testWidgets('la nota del día se guarda junto con el conteo', (t) async {
    final sent = <OutboxItem>[];
    await open(t, sender: (it) async => sent.add(it));
    await t.tap(find.byTooltip('Agregar nota').first); // grupo 1
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Llovió en la tarde');
    await t.tap(find.text('Listo'));
    await t.pumpAndSettle();
    expect(find.text('Nota: Llovió en la tarde'), findsOneWidget);
    await t.tap(find.text('GUARDAR LO DE HOY'));
    await t.pumpAndSettle();
    expect(sent.single.payload['crew_id'], 'g1');
    expect(sent.single.payload['notes'], 'Llovió en la tarde');
    expect(sent.single.payload['structures'], 10); // el conteo no cambia
  });

  testWidgets('Avance muestra la fecha estimada de terminación', (t) async {
    await open(t);
    await t.tap(find.text('Avance'));
    await t.pumpAndSettle();
    expect(find.textContaining('A este paso termina el'), findsNWidgets(2)); // estructuras y paneles
  });
}
