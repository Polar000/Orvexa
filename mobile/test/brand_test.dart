import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orvexa_app/theme.dart';
import 'package:orvexa_app/widgets.dart';

String? _assetOf(WidgetTester t, Finder f) {
  final img = t.widget<Image>(f);
  final p = img.image;
  return p is AssetImage ? p.assetName : (p is ResizeImage && p.imageProvider is AssetImage)
      ? (p.imageProvider as AssetImage).assetName
      : null;
}

void main() {
  setUpAll(() => useGoogleFonts = false);

  testWidgets('el logo de la app es el símbolo de la marca, no una "O" de texto', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: Logo(size: 48)))));
    expect(find.text('O'), findsNothing);
    final img = find.descendant(of: find.byType(Logo), matching: find.byType(Image));
    expect(img, findsOneWidget);
    expect(_assetOf(t, img), 'assets/brand/orvexa-symbol-on-dark.png');
  });

  testWidgets('el nombre se muestra con el logotipo dibujado', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: Wordmark(height: 24)))));
    final img = find.descendant(of: find.byType(Wordmark), matching: find.byType(Image));
    expect(_assetOf(t, img), 'assets/brand/orvexa-wordmark-white.png');
    expect(t.getSize(find.byType(Wordmark)).height, 24);
  });
}
