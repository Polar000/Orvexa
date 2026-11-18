import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/person_docs.dart';
import 'package:orvexa_app/theme.dart';

class FakeDocs implements DocsApi {
  final docs = <PersonDoc>[];
  final uploaded = <(String, PendingDoc)>[];
  final deleted = <PersonDoc>[];
  bool Function(PendingDoc)? failWhen;

  @override
  Future<List<PersonDoc>> list(String profileId) async => docs.where((d) => d.profileId == profileId).toList();

  @override
  Future<void> upload(String profileId, PendingDoc doc) async {
    if (failWhen?.call(doc) ?? false) throw const SocketException('sin señal');
    uploaded.add((profileId, doc));
    docs.add(
      PersonDoc(
        id: 'n${docs.length}',
        profileId: profileId,
        kind: doc.kind,
        title: doc.title,
        path: '$profileId/x',
        mime: doc.mime,
        expiresOn: doc.expiresOn,
        createdAt: DateTime(2026, 11, 18),
      ),
    );
  }

  @override
  Future<void> delete(PersonDoc doc) async {
    deleted.add(doc);
    docs.remove(doc);
  }

  @override
  Future<Uint8List> download(PersonDoc doc) async => Uint8List(0);
}

PendingDoc pending(String kind, {DateTime? expires, String title = ''}) => PendingDoc(
  kind: kind,
  title: title,
  localPath: '${Directory.systemTemp.path}/no-existe-$kind.jpg',
  mime: 'image/jpeg',
  size: 10,
  expiresOn: expires,
);

void main() {
  setUpAll(() async {
    useGoogleFonts = false;
    await initializeDateFormatting('es');
  });

  final now = DateTime(2026, 11, 18);

  test('vencimiento: vencido, por vencer y vigente', () {
    expect(docState(null, now: now), DocState.ok);
    expect(docState(DateTime(2026, 11, 17), now: now), DocState.expired);
    expect(docState(DateTime(2026, 11, 18), now: now), DocState.soon);
    expect(docState(DateTime(2026, 12, 18), now: now), DocState.soon);
    expect(docState(DateTime(2027, 1, 1), now: now), DocState.ok);
    expect(expiryText(DateTime(2026, 11, 1), now: now), startsWith('Venció el'));
    expect(expiryText(null), isNull);
  });

  test('documentos básicos que faltan (los vencidos cuentan como faltantes)', () {
    expect(missingBasics([], now: now), basicKinds);
    expect(
      missingBasics([
        (kind: 'dpi', expiresOn: DateTime(2030, 1, 1)),
        (kind: 'cv', expiresOn: null),
        (kind: 'antecedentes_penales', expiresOn: DateTime(2026, 1, 1)),
      ], now: now),
      ['antecedentes_penales', 'antecedentes_policiacos'],
    );
  });

  test('nombre del documento', () {
    expect(docLabel('dpi'), 'DPI');
    expect(docLabel('otro', 'Carné de salud'), 'Carné de salud');
    expect(docLabel('cv', 'actualizado'), 'CV / hoja de vida · actualizado');
  });

  test('varias fotos se juntan en un PDF', () async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    final pdf = await imagesToPdf([png, png]);
    expect(utf8.decode(pdf.sublist(0, 5), allowMalformed: true), '%PDF-');
    expect(RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(pdf)).length, 2);
  });

  test('al registrar, sube los documentos y devuelve los que fallaron', () async {
    final api = FakeDocs()..failWhen = (d) => d.kind == 'cv';
    final failed = await uploadPending(api, 'u1', [pending('dpi'), pending('cv'), pending('licencia')]);
    expect(api.uploaded.map((e) => e.$2.kind), ['dpi', 'licencia']);
    expect(api.uploaded.every((e) => e.$1 == 'u1'), isTrue);
    expect(failed.single.kind, 'cv');
  });

  Future<void> pump(WidgetTester t, Widget child) async {
    await t.pumpWidget(
      MaterialApp(
        theme: orvexaTheme(),
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [child])),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('persona nueva: los documentos quedan pendientes hasta guardar', (t) async {
    var list = <PendingDoc>[];
    final queue = [pending('dpi', expires: DateTime(2031, 5, 1)), pending('cv')];
    late StateSetter set;
    await pump(
      t,
      StatefulBuilder(
        builder: (c, s) {
          set = s;
          return PersonDocsSection(
            pending: list,
            onPendingChanged: (l) => set(() => list = l),
            api: FakeDocs(),
            picker: (_, kind) async => queue.removeAt(0),
          );
        },
      ),
    );
    expect(find.text('Faltan:'), findsOneWidget);
    expect(find.textContaining('Sin documentos'), findsOneWidget);

    await t.tap(find.text('Agregar documento'));
    await t.pumpAndSettle();
    expect(find.text('DPI'), findsOneWidget); // ya no aparece como faltante, solo en la lista
    expect(find.textContaining('Vence el 1 may 2031'), findsOneWidget);

    await t.tap(find.text('CV / hoja de vida')); // el chip de "Faltan"
    await t.pumpAndSettle();
    expect(list.map((d) => d.kind), ['dpi', 'cv']);
    expect(find.text('Se sube al guardar'), findsOneWidget);

    await t.tap(find.byTooltip('Eliminar documento').first);
    await t.pumpAndSettle();
    expect(list.map((d) => d.kind), ['cv']);
  });

  testWidgets('persona registrada: muestra sus documentos, avisa vencidos y sube al instante', (t) async {
    final api = FakeDocs()
      ..docs.addAll([
        PersonDoc(
          id: 'd1',
          profileId: 'u1',
          kind: 'antecedentes_penales',
          path: 'u1/d1.pdf',
          mime: 'application/pdf',
          expiresOn: DateTime(2025, 1, 10),
          createdAt: DateTime(2024, 7, 10),
        ),
        PersonDoc(
          id: 'd2',
          profileId: 'u1',
          kind: 'dpi',
          path: 'u1/d2.jpg',
          mime: 'image/jpeg',
          createdAt: DateTime(2026, 3, 2),
        ),
      ]);
    await pump(
      t,
      PersonDocsSection(
        personId: 'u1',
        onPendingChanged: (_) {},
        api: api,
        picker: (_, kind) async => pending(kind ?? 'licencia'),
      ),
    );
    expect(find.text('Antecedentes penales'), findsNWidgets(2)); // en la lista y en "Faltan" porque venció
    expect(find.text('Venció el 10 ene 2025'), findsOneWidget);
    expect(find.text('Subido el 2 mar 2026'), findsOneWidget);

    await t.tap(find.text('Agregar documento'));
    await t.pumpAndSettle();
    expect(api.uploaded.single.$1, 'u1');
    expect(find.text('Licencia de conducir'), findsOneWidget);

    await t.tap(find.byTooltip('Eliminar documento').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Eliminar'));
    await t.pumpAndSettle();
    expect(api.deleted, hasLength(1));
  });
}
