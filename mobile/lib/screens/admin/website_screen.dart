import 'package:flutter/material.dart';

import '../../data.dart';
import '../../theme.dart';
import '../../widgets.dart';

/// Datos de contacto que muestra la página web (tabla site_contact, una sola fila).
class SiteContact {
  final String whatsapp;
  final String phone;
  final String email;
  final String city;
  const SiteContact({this.whatsapp = '', this.phone = '', this.email = '', this.city = ''});

  factory SiteContact.fromMap(Map<String, dynamic>? m) => SiteContact(
    whatsapp: (m?['whatsapp'] ?? '').toString(),
    phone: (m?['phone'] ?? '').toString(),
    email: (m?['email'] ?? '').toString(),
    city: (m?['city'] ?? '').toString(),
  );

  Map<String, dynamic> toMap() => {'whatsapp': whatsapp, 'phone': phone, 'email': email, 'city': city};
}

abstract class SiteContactApi {
  Future<SiteContact> load();
  Future<void> save(SiteContact c);
}

class SupabaseSiteContactApi implements SiteContactApi {
  const SupabaseSiteContactApi();
  @override
  Future<SiteContact> load() async =>
      SiteContact.fromMap(await db.from('site_contact').select().eq('id', 1).maybeSingle());

  @override
  Future<void> save(SiteContact c) async {
    final rows = await db
        .from('site_contact')
        .update({...c.toMap(), 'updated_at': DateTime.now().toIso8601String()})
        .eq('id', 1)
        .select('id');
    if (rows.isEmpty) throw AppError('No se pudo guardar. ¿Ya se corrió la migración 0013?');
  }
}

/// Solo dígitos; si es un número de Guatemala de 8 dígitos le agrega el 502.
String normalizeWhatsapp(String input) {
  final digits = input.replaceAll(RegExp(r'\D'), '');
  return digits.length == 8 ? '502$digits' : digits;
}

class WebsiteScreen extends StatefulWidget {
  final SiteContactApi api;
  const WebsiteScreen({super.key, this.api = const SupabaseSiteContactApi()});
  @override
  State<WebsiteScreen> createState() => _WebsiteScreenState();
}

class _WebsiteScreenState extends State<WebsiteScreen> {
  final _form = GlobalKey<FormState>();
  final _whatsapp = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _city = TextEditingController();
  late Future<SiteContact> _loading = _load();
  bool _busy = false;

  Future<SiteContact> _load() async {
    final c = await widget.api.load();
    _whatsapp.text = c.whatsapp;
    _phone.text = c.phone;
    _email.text = c.email;
    _city.text = c.city;
    return c;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final c = SiteContact(
      whatsapp: normalizeWhatsapp(_whatsapp.text),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      city: _city.text.trim(),
    );
    setState(() => _busy = true);
    final ok = await guard(context, () => widget.api.save(c), ok: 'Listo. La página ya muestra los datos nuevos.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) _whatsapp.text = c.whatsapp;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Página web')),
    body: FutureBuilder<SiteContact>(
      future: _loading,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorRetry(snap.error!, () => setState(() => _loading = _load()));
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        return Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Así te contactan desde la página. Lo que dejes vacío no se muestra. '
                'Los cambios se ven al recargar la página, sin publicarla de nuevo.',
                style: TextStyle(color: Ox.lightGray),
              ),
              const SectionTitle('Contacto'),
              Field(
                _whatsapp,
                'WhatsApp (aquí llegan las cotizaciones)',
                hint: 'ej. 5555 1234 o 50255551234',
                keyboard: TextInputType.phone,
                validator: (v) {
                  final d = normalizeWhatsapp(v ?? '');
                  if (d.isEmpty) return null;
                  return d.length < 10 || d.length > 15 ? 'Revisa el número' : null;
                },
              ),
              Field(_phone, 'Teléfono que se muestra', hint: 'ej. +502 5555 1234', keyboard: TextInputType.phone),
              Field(
                _email,
                'Correo',
                hint: 'ej. ventas@orvexa.com',
                keyboard: TextInputType.emailAddress,
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return null;
                  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'Correo no válido';
                },
              ),
              Field(_city, 'Ciudad o zona donde trabajan', hint: 'ej. Guatemala y Escuintla'),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy ? const CircularProgressIndicator(color: Ox.black) : const Text('GUARDAR'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
