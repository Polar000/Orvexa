import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orvexa_app/screens/admin/website_screen.dart';
import 'package:orvexa_app/theme.dart';

class FakeSite implements SiteContactApi {
  SiteContact current;
  SiteContact? saved;
  FakeSite(this.current);
  @override
  Future<SiteContact> load() async => current;
  @override
  Future<void> save(SiteContact c) async => saved = current = c;
}

void main() {
  setUpAll(() => useGoogleFonts = false);

  test('WhatsApp: solo dígitos y 502 si es un número de 8', () {
    expect(normalizeWhatsapp('5555-1234'), '50255551234');
    expect(normalizeWhatsapp('+502 5555 1234'), '50255551234');
    expect(normalizeWhatsapp('+1 (305) 555-0101'), '13055550101');
    expect(normalizeWhatsapp(''), '');
  });

  Future<FakeSite> open(WidgetTester t, SiteContact start) async {
    final api = FakeSite(start);
    await t.pumpWidget(MaterialApp(theme: orvexaTheme(), home: WebsiteScreen(api: api)));
    await t.pumpAndSettle();
    return api;
  }

  testWidgets('carga los datos y guarda los cambios', (t) async {
    final api = await open(t, const SiteContact(email: 'hola@orvexa.com', city: 'Guatemala'));
    expect(find.text('hola@orvexa.com'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'WhatsApp (aquí llegan las cotizaciones)'), '5555 1234');
    await t.tap(find.text('GUARDAR'));
    await t.pumpAndSettle();
    expect(api.saved!.whatsapp, '50255551234');
    expect(api.saved!.email, 'hola@orvexa.com');
    expect(api.saved!.city, 'Guatemala');
    expect(find.text('50255551234'), findsOneWidget); // el campo queda con el número completo
  });

  testWidgets('no guarda un correo o número mal escrito', (t) async {
    final api = await open(t, const SiteContact());
    await t.enterText(find.widgetWithText(TextFormField, 'Correo'), 'ventas@orvexa');
    await t.enterText(find.widgetWithText(TextFormField, 'WhatsApp (aquí llegan las cotizaciones)'), '123');
    await t.tap(find.text('GUARDAR'));
    await t.pumpAndSettle();
    expect(find.text('Correo no válido'), findsOneWidget);
    expect(find.text('Revisa el número'), findsOneWidget);
    expect(api.saved, isNull);
  });
}
