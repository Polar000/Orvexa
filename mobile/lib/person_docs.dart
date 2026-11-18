// Documentos del personal (DPI, antecedentes, CV, licencia…). Solo el admin los ve.
// Se toman con la cámara (varias páginas se juntan en un PDF), se eligen de la
// galería o se escoge un archivo PDF del teléfono.
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'calc.dart';
import 'data.dart';
import 'models.dart';
import 'offline.dart';
import 'theme.dart';
import 'widgets.dart';

const docsBucket = 'personal';
const maxDocBytes = 15 * 1024 * 1024;

/// Tipos de documento, en el orden en que se muestran.
const docKinds = <String, String>{
  'dpi': 'DPI',
  'antecedentes_penales': 'Antecedentes penales',
  'antecedentes_policiacos': 'Antecedentes policíacos',
  'cv': 'CV / hoja de vida',
  'licencia': 'Licencia de conducir',
  'igss': 'Afiliación IGSS',
  'nit': 'NIT / RTU',
  'boleto_ornato': 'Boleto de ornato',
  'estudios': 'Títulos o constancias',
  'recomendacion': 'Cartas de recomendación',
  'contrato': 'Contrato firmado',
  'salud': 'Constancia de salud',
  'otro': 'Otro',
};

/// Los que normalmente se piden al contratar a alguien.
const basicKinds = ['dpi', 'antecedentes_penales', 'antecedentes_policiacos', 'cv'];

/// Los que tienen fecha de vencimiento.
const expiringKinds = {'dpi', 'antecedentes_penales', 'antecedentes_policiacos', 'licencia', 'salud', 'boleto_ornato'};

String docLabel(String kind, [String title = '']) {
  final base = docKinds[kind] ?? kind;
  if (title.trim().isEmpty) return base;
  return kind == 'otro' ? title.trim() : '$base · ${title.trim()}';
}

class PersonDoc {
  final String id;
  final String profileId;
  final String kind;
  final String title;
  final String path;
  final String mime;
  final int? size;
  final DateTime? expiresOn;
  final DateTime createdAt;
  const PersonDoc({
    required this.id,
    required this.profileId,
    required this.kind,
    this.title = '',
    required this.path,
    required this.mime,
    this.size,
    this.expiresOn,
    required this.createdAt,
  });

  factory PersonDoc.fromMap(Map<String, dynamic> m) => PersonDoc(
    id: m['id'].toString(),
    profileId: m['profile_id'].toString(),
    kind: (m['kind'] ?? 'otro').toString(),
    title: (m['title'] ?? '').toString(),
    path: m['path'].toString(),
    mime: (m['mime'] ?? '').toString(),
    size: (m['size_bytes'] as num?)?.toInt(),
    expiresOn: m['expires_on'] == null ? null : DateTime.parse(m['expires_on'].toString()),
    createdAt: DateTime.tryParse((m['created_at'] ?? '').toString())?.toLocal() ?? DateTime.now(),
  );

  bool get isPdf => mime == 'application/pdf';
  String get label => docLabel(kind, title);
}

/// Documento elegido en el teléfono que todavía no se sube.
class PendingDoc {
  final String kind;
  final String title;
  final String localPath;
  final String mime;
  final int size;
  final DateTime? expiresOn;
  final int pages;
  const PendingDoc({
    required this.kind,
    this.title = '',
    required this.localPath,
    required this.mime,
    required this.size,
    this.expiresOn,
    this.pages = 1,
  });
  bool get isPdf => mime == 'application/pdf';
  String get label => docLabel(kind, title);
}

// ------------------------------------------------------------------ estado de vencimiento

enum DocState { ok, soon, expired }

DocState docState(DateTime? expiresOn, {DateTime? now}) {
  if (expiresOn == null) return DocState.ok;
  final today = dayOnly(now ?? DateTime.now());
  final exp = dayOnly(expiresOn);
  if (exp.isBefore(today)) return DocState.expired;
  if (exp.difference(today).inDays <= 30) return DocState.soon;
  return DocState.ok;
}

String? expiryText(DateTime? expiresOn, {DateTime? now}) {
  if (expiresOn == null) return null;
  return switch (docState(expiresOn, now: now)) {
    DocState.expired => 'Venció el ${fecha(expiresOn)}',
    DocState.soon => 'Vence pronto: ${fecha(expiresOn)}',
    DocState.ok => 'Vence el ${fecha(expiresOn)}',
  };
}

/// Documentos básicos que faltan (o que ya vencieron, que es como no tenerlos).
List<String> missingBasics(Iterable<({String kind, DateTime? expiresOn})> docs, {DateTime? now}) => [
  for (final k in basicKinds)
    if (!docs.any((d) => d.kind == k && docState(d.expiresOn, now: now) != DocState.expired)) k,
];

// ------------------------------------------------------------------ acceso a datos

abstract class DocsApi {
  Future<List<PersonDoc>> list(String profileId);
  Future<void> upload(String profileId, PendingDoc doc);
  Future<void> delete(PersonDoc doc);
  Future<Uint8List> download(PersonDoc doc);
}

class SupabaseDocsApi implements DocsApi {
  const SupabaseDocsApi();

  @override
  Future<List<PersonDoc>> list(String profileId) async {
    final rows = await db
        .from('person_documents')
        .select()
        .eq('profile_id', profileId)
        .order('created_at', ascending: false);
    return [for (final r in rows) PersonDoc.fromMap(r)];
  }

  @override
  Future<void> upload(String profileId, PendingDoc doc) async {
    final id = newId();
    final ext = doc.isPdf ? 'pdf' : (doc.mime == 'image/png' ? 'png' : 'jpg');
    final path = '$profileId/$id.$ext';
    final bytes = await File(doc.localPath).readAsBytes();
    await db.storage
        .from(docsBucket)
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: doc.mime, upsert: true));
    try {
      await db.from('person_documents').insert({
        'id': id,
        'profile_id': profileId,
        'kind': doc.kind,
        'title': doc.title.trim(),
        'path': path,
        'mime': doc.mime,
        'size_bytes': bytes.length,
        'expires_on': doc.expiresOn == null ? null : dateKey(doc.expiresOn!),
      });
    } catch (_) {
      // Que no quede un archivo suelto sin su registro.
      try {
        await db.storage.from(docsBucket).remove([path]);
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<void> delete(PersonDoc doc) async {
    await db.from('person_documents').delete().eq('id', doc.id);
    try {
      await db.storage.from(docsBucket).remove([doc.path]);
    } catch (_) {}
  }

  @override
  Future<Uint8List> download(PersonDoc doc) => db.storage.from(docsBucket).download(doc.path);
}

/// Sube los documentos elegidos al registrar a alguien. Devuelve los que fallaron.
Future<List<PendingDoc>> uploadPending(DocsApi api, String profileId, List<PendingDoc> docs) async {
  final failed = <PendingDoc>[];
  for (final d in docs) {
    try {
      await api.upload(profileId, d);
      _deleteLocal(d.localPath);
    } catch (_) {
      failed.add(d);
    }
  }
  return failed;
}

void _deleteLocal(String path) {
  try {
    final f = File(path);
    if (f.existsSync()) f.deleteSync();
  } catch (_) {}
}

// ------------------------------------------------------------------ elegir el documento

/// Junta varias fotos (por ejemplo frente y reverso del DPI) en un solo PDF.
Future<Uint8List> imagesToPdf(List<Uint8List> images) async {
  final doc = pw.Document();
  for (final img in images) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(img), fit: pw.BoxFit.contain)),
      ),
    );
  }
  return doc.save();
}

enum _Source { camera, gallery, file }

typedef _Choice = ({String kind, String title, DateTime? expiresOn, _Source source});

/// Pregunta qué documento es y de dónde sale, y lo deja guardado en el teléfono
/// listo para subir.
Future<PendingDoc?> pickPersonDoc(BuildContext context, {String? kind}) async {
  final choice = await showModalBottomSheet<_Choice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Ox.graphite,
    builder: (_) => _DocSheet(initialKind: kind),
  );
  if (choice == null || !context.mounted) return null;

  final images = <Uint8List>[];
  var mime = 'image/jpeg';
  Uint8List? pdf;
  final picker = ImagePicker();
  switch (choice.source) {
    case _Source.camera:
      while (true) {
        final x = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 2000,
          maxHeight: 2000,
          imageQuality: 75,
        );
        if (x == null) break;
        images.add(await x.readAsBytes());
        if (!context.mounted) return null;
        final more = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: Ox.graphite,
            title: Text(images.length == 1 ? 'Página 1 lista' : '${images.length} páginas listas'),
            content: const Text('¿Tiene otra página? Por ejemplo, el reverso del DPI.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Otra página')),
              FilledButton(onPressed: () => Navigator.pop(c, false), child: const Text('Listo')),
            ],
          ),
        );
        if (more != true) break;
      }
    case _Source.gallery:
      final xs = await picker.pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 75);
      for (final x in xs) {
        images.add(await x.readAsBytes());
      }
      if (xs.length == 1 && xs.first.path.toLowerCase().endsWith('.png')) mime = 'image/png';
    case _Source.file:
      final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png']);
      if (f == null) return null;
      final ext = (f.extension ?? '').toLowerCase().replaceAll('.', '');
      final bytes = await f.readAsBytes();
      if (ext == 'pdf') {
        pdf = bytes;
      } else {
        images.add(bytes);
        if (ext == 'png') mime = 'image/png';
      }
  }
  if (pdf == null && images.isEmpty) return null;

  final Uint8List bytes;
  if (pdf != null) {
    bytes = pdf;
    mime = 'application/pdf';
  } else if (images.length > 1) {
    bytes = await imagesToPdf(images);
    mime = 'application/pdf';
  } else {
    bytes = images.single;
  }
  if (bytes.length > maxDocBytes) {
    if (context.mounted) toast(context, 'El archivo pesa más de 15 MB. Prueba con menos páginas.', error: true);
    return null;
  }
  final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/documentos_pendientes');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final ext = mime == 'application/pdf' ? 'pdf' : (mime == 'image/png' ? 'png' : 'jpg');
  final file = File('${dir.path}/${newId()}.$ext');
  await file.writeAsBytes(bytes);
  return PendingDoc(
    kind: choice.kind,
    title: choice.title,
    localPath: file.path,
    mime: mime,
    size: bytes.length,
    expiresOn: choice.expiresOn,
    pages: pdf != null ? 1 : images.length,
  );
}

class _DocSheet extends StatefulWidget {
  final String? initialKind;
  const _DocSheet({this.initialKind});
  @override
  State<_DocSheet> createState() => _DocSheetState();
}

class _DocSheetState extends State<_DocSheet> {
  late String? _kind = widget.initialKind;
  final _title = TextEditingController();
  DateTime? _expires;

  void _go(_Source s) {
    final kind = _kind;
    if (kind == null) return;
    if (kind == 'otro' && _title.text.trim().isEmpty) {
      toast(context, 'Escribe qué documento es', error: true);
      return;
    }
    Navigator.pop<_Choice>(context, (kind: kind, title: _title.text.trim(), expiresOn: _expires, source: s));
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('¿Qué documento es?', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in docKinds.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: kind == e.key,
                      onSelected: (_) => setState(() {
                        _kind = e.key;
                        if (!expiringKinds.contains(e.key)) _expires = null;
                      }),
                    ),
                ],
              ),
              if (kind != null) ...[
                const SizedBox(height: 16),
                Field(
                  _title,
                  kind == 'otro' ? '¿Qué documento es?' : 'Nota (opcional)',
                  hint: kind == 'otro' ? 'ej. Carné de manipulador' : 'ej. Emitido en Escuintla',
                ),
                if (expiringKinds.contains(kind))
                  DateField(
                    label: 'Fecha de vencimiento (opcional)',
                    value: _expires,
                    first: DateTime.now().subtract(const Duration(days: 365 * 5)),
                    last: DateTime.now().add(const Duration(days: 365 * 15)),
                    onChanged: (d) => setState(() => _expires = d),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(child: _sourceButton(Icons.photo_camera_outlined, 'Tomar foto', _Source.camera)),
                    const SizedBox(width: 8),
                    Expanded(child: _sourceButton(Icons.photo_library_outlined, 'Galería', _Source.gallery)),
                    const SizedBox(width: 8),
                    Expanded(child: _sourceButton(Icons.picture_as_pdf_outlined, 'Archivo', _Source.file)),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Si tomas varias fotos (frente y reverso) se guardan juntas en un PDF.',
                    style: TextStyle(fontSize: 12, color: Ox.lightGray),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourceButton(IconData icon, String label, _Source s) => OutlinedButton(
    onPressed: () => _go(s),
    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icon, color: Ox.yellow), const SizedBox(height: 4), Text(label, style: const TextStyle(fontSize: 12))],
    ),
  );
}

// ------------------------------------------------------------------ ver el documento

Future<void> openPersonDoc(BuildContext context, DocsApi api, PersonDoc doc) async {
  final nav = Navigator.of(context);
  Uint8List? bytes;
  final ok = await guard(context, () async => bytes = await api.download(doc));
  if (!ok || bytes == null) return;
  nav.push(MaterialPageRoute(builder: (_) => _DocViewer(doc: doc, bytes: bytes!)));
}

String _fileName(PersonDoc d) =>
    '${d.label.replaceAll(RegExp(r'[^\wáéíóúñÁÉÍÓÚÑ -]'), '').replaceAll(' ', '_')}.${d.isPdf ? 'pdf' : 'jpg'}';

class _DocViewer extends StatelessWidget {
  final PersonDoc doc;
  final Uint8List bytes;
  const _DocViewer({required this.doc, required this.bytes});

  Future<void> _share() async {
    if (doc.isPdf) {
      await Printing.sharePdf(bytes: bytes, filename: _fileName(doc));
      return;
    }
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${_fileName(doc)}');
    await f.writeAsBytes(bytes);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: doc.mime)]));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(doc.label),
      actions: [
        if (!doc.isPdf)
          IconButton(
            tooltip: 'Compartir',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => guard(context, _share),
          ),
      ],
    ),
    body: doc.isPdf
        ? PdfPreview(
            build: (_) async => bytes,
            pdfFileName: _fileName(doc),
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
          )
        : InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(bytes))),
  );
}

// ------------------------------------------------------------------ sección del formulario

/// Lista de documentos de una persona. Si la persona ya existe ([personId]),
/// cada documento se sube en cuanto se elige. Si se está registrando, se
/// guardan en [pending] y se suben al crear el usuario.
class PersonDocsSection extends StatefulWidget {
  final String? personId;
  final List<PendingDoc> pending;
  final ValueChanged<List<PendingDoc>> onPendingChanged;
  final DocsApi api;

  /// Para pruebas: reemplaza la cámara/galería/archivos.
  final Future<PendingDoc?> Function(BuildContext context, String? kind)? picker;
  const PersonDocsSection({
    super.key,
    this.personId,
    this.pending = const [],
    required this.onPendingChanged,
    this.api = const SupabaseDocsApi(),
    this.picker,
  });

  @override
  State<PersonDocsSection> createState() => _PersonDocsSectionState();
}

class _PersonDocsSectionState extends State<PersonDocsSection> {
  Future<List<PersonDoc>>? _docs;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    final id = widget.personId;
    if (id != null) _docs = widget.api.list(id);
  }

  void _load() {
    final id = widget.personId;
    if (id == null || !mounted) return;
    final next = widget.api.list(id);
    setState(() {
      _docs = next;
    });
  }

  Future<void> _add([String? kind]) async {
    final doc = await (widget.picker ?? (c, k) => pickPersonDoc(c, kind: k))(context, kind);
    if (doc == null || !mounted) return;
    final id = widget.personId;
    if (id == null) {
      widget.onPendingChanged([...widget.pending, doc]);
      return;
    }
    setState(() => _uploading = true);
    await guard(context, () async {
      await widget.api.upload(id, doc);
      _deleteLocal(doc.localPath);
    }, ok: '${doc.label} guardado');
    if (!mounted) return;
    setState(() => _uploading = false);
    _load();
  }

  Future<void> _delete(PersonDoc d) async {
    if (!await confirm(context, 'Eliminar documento', '¿Eliminar "${d.label}"? No se puede deshacer.')) return;
    if (!mounted) return;
    await guard(context, () => widget.api.delete(d), ok: 'Documento eliminado');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.personId == null) return _body(const []);
    return FutureBuilder<List<PersonDoc>>(
      future: _docs,
      builder: (context, snap) {
        if (snap.hasError) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_off, color: Ox.lightGray),
              title: const Text('No se pudieron cargar los documentos'),
              trailing: TextButton(onPressed: _load, child: const Text('Reintentar')),
            ),
          );
        }
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return _body(snap.data!);
      },
    );
  }

  Widget _body(List<PersonDoc> saved) {
    final all = [
      for (final d in saved) (kind: d.kind, expiresOn: d.expiresOn),
      for (final d in widget.pending) (kind: d.kind, expiresOn: d.expiresOn),
    ];
    final missing = missingBasics(all);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Faltan:', style: TextStyle(color: Ox.lightGray, fontSize: 13)),
                for (final k in missing)
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16, color: Ox.yellow),
                    label: Text(docKinds[k]!),
                    onPressed: _uploading ? null : () => _add(k),
                  ),
              ],
            ),
          ),
        for (final d in saved)
          _tile(
            icon: d.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
            title: d.label,
            subtitle: expiryText(d.expiresOn) ?? 'Subido el ${fecha(d.createdAt)}',
            state: docState(d.expiresOn),
            onTap: () => openPersonDoc(context, widget.api, d),
            onDelete: () => _delete(d),
          ),
        for (final d in widget.pending)
          _tile(
            icon: d.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
            title: d.label,
            subtitle: [
              if (d.pages > 1) '${d.pages} páginas',
              expiryText(d.expiresOn) ?? 'Se sube al guardar',
            ].join(' · '),
            state: docState(d.expiresOn),
            onDelete: () {
              _deleteLocal(d.localPath);
              widget.onPendingChanged([...widget.pending]..remove(d));
            },
          ),
        if (saved.isEmpty && widget.pending.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8, left: 4),
            child: Text(
              'Sin documentos. Puedes tomarles foto o subir un PDF.',
              style: TextStyle(color: Ox.lightGray, fontSize: 13),
            ),
          ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: _uploading ? null : () => _add(),
          icon: _uploading
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.upload_file),
          label: Text(_uploading ? 'Subiendo…' : 'Agregar documento'),
        ),
      ],
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    required String subtitle,
    required DocState state,
    VoidCallback? onTap,
    required VoidCallback onDelete,
  }) {
    final color = switch (state) {
      DocState.expired => Ox.red,
      DocState.soon => Ox.yellow,
      DocState.ok => Ox.lightGray,
    };
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: Ox.yellow),
        title: Text(title),
        subtitle: Row(
          children: [
            if (state != DocState.ok) ...[
              Icon(state == DocState.expired ? Icons.error_outline : Icons.schedule, size: 14, color: color),
              const SizedBox(width: 4),
            ],
            Flexible(child: Text(subtitle, style: TextStyle(color: color, fontSize: 12))),
          ],
        ),
        trailing: IconButton(
          tooltip: 'Eliminar documento',
          icon: const Icon(Icons.delete_outline),
          onPressed: onDelete,
        ),
      ),
    );
  }
}
