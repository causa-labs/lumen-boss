// Saca imágenes de la pantalla con las letras de verdad, para verla sin teléfono. Solo corre a pedido:
//   ICONOS=<ruta a MaterialIcons-Regular.otf> flutter test test/captura_test.dart --update-goldens --dart-define=CAPTURA=true
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_boss/main.dart';
import 'apoyo.dart';

void main() {
  const pedir = bool.fromEnvironment('CAPTURA');
  for (final idioma in ['es', 'en', 'pt']) {
    for (final (nombre, tamano) in const [('375', Size(375, 812)), ('320', Size(320, 640))]) {
      testWidgets('captura $idioma $nombre', skip: !pedir, (t) async {
        Future<void> foto(String que) => expectLater(find.byType(App), matchesGoldenFile('../../entregas/capturas/$que-$idioma-$nombre.png'));
        await abrirApp(t, tamano: tamano, escala: 2, ajustes: {'idioma': idioma});
        await mide(t, 3200);
        await foto('paseo1');
        for (var i = 0; i < 4; i++) { await t.tap(find.byType(FilledButton).last); await t.pumpAndSettle(); }
        await foto('paseo5');
        await t.tap(find.byType(FilledButton).last);
        await t.pumpAndSettle();
        await foto('medir');
        await t.tap(find.byIcon(Icons.menu));
        await t.pump(const Duration(milliseconds: 300));
        await t.pump(const Duration(milliseconds: 300));
        await foto('ajustes');
      });
    }
  }
}
