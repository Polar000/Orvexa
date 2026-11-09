import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/main.dart';
import 'package:orvexa_app/offline.dart';
import 'package:orvexa_app/reminders.dart';
import 'package:orvexa_app/screens/admin/admin_shell.dart';
import 'package:orvexa_app/screens/login_screen.dart';
import 'package:orvexa_app/theme.dart';
import 'package:orvexa_app/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _uid = '4ee107cc-fafb-42ad-8cc2-8f0c05ccd843';

String _b64(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');

/// Servidor falso: la prueba no toca Supabase real.
class _FakeServer extends http.BaseClient {
  static Completer<void>? profileGate; // retiene la respuesta del perfil

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    final p = r.url.path;
    http.StreamedResponse res(Object body, [int code = 200]) => http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      code,
      headers: {'content-type': 'application/json'},
      request: r,
    );
    if (p.endsWith('/auth/v1/token')) {
      final exp = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
      return res({
        'access_token': '${_b64({'alg': 'HS256'})}.${_b64({'sub': _uid, 'exp': exp})}.x',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': exp,
        'refresh_token': 'r',
        'user': {
          'id': _uid,
          'aud': 'authenticated',
          'email': 'lexus@orvexa.app',
          'created_at': '2026-11-07T04:20:35Z',
          'app_metadata': {},
          'user_metadata': {},
        },
      });
    }
    if (p.endsWith('/auth/v1/logout')) return http.StreamedResponse(const Stream.empty(), 204, request: r);
    if (p.endsWith('/rpc/needs_setup')) return res(false);
    if (p.endsWith('/rest/v1/profiles') && r.url.queryParameters.containsKey('id')) {
      await profileGate?.future;
      return res({'id': _uid, 'full_name': 'Admin', 'username': 'lexus', 'role': 'admin', 'active': true});
    }
    if (p.endsWith('/rest/v1/company_settings')) return res(<String, dynamic>{});
    return res(<Object>[]);
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    Reminders.enabled = false;
    useGoogleFonts = false;
    await initializeDateFormatting('es');
    // El plugin de conectividad no existe en el entorno de pruebas.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-key',
      httpClient: _FakeServer(),
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), autoRefreshToken: false),
    );
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  // Regresión: setState(_load) lanzaba "callback argument returned a Future" en debug,
  // y la pantalla no cambiaba al entrar ni al salir, aunque la sesión sí cambiara.
  testWidgets('entrar lleva al panel y cerrar sesión vuelve al login', (t) async {
    t.view.physicalSize = const Size(1200, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final auth = Supabase.instance.client.auth;

    await t.pumpWidget(const MaterialApp(home: AuthGate()));
    await settle(t);
    expect(find.byType(LoginScreen), findsOneWidget);

    // Mientras carga el perfil se ve el ícono al centro, no un indicador de carga.
    _FakeServer.profileGate = Completer();
    await t.runAsync(() => auth.signInWithPassword(email: 'lexus@orvexa.app', password: 'secreto'));
    await t.pump();
    expect(find.byType(SplashView), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    _FakeServer.profileGate!.complete();
    await settle(t);
    expect(find.byType(AdminShell), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);

    await t.runAsync(() => auth.signOut());
    await settle(t);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(AdminShell), findsNothing);

    Outbox.instance.dispose(); // detiene su temporizador de 60 s
  });
}
