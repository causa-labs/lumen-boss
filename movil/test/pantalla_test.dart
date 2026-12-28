// La pantalla con luces de mentira: respuesta, candados, dron, Ajustes, idiomas y paseo.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_boss/piezas.dart';
import 'package:lumen_boss/nd.dart';
import 'apoyo.dart';

int elegido(WidgetTester t) => t.widget<FilaFiltros>(find.byType(FilaFiltros)).elegido;
bool cerrado(WidgetTester t, Par p) => t.widgetList<Candado>(find.byType(Candado)).firstWhere((c) => c.par == p).cerrado;
Future<void> toca(WidgetTester t, Finder f) async { await t.tap(f); await t.pumpAndSettle(); }
Finder candado(Par p) => find.byWidgetPredicate((w) => w is Candado && w.par == p);

void main() {
  testWidgets('la respuesta y los candados', (t) async {
    await abrirApp(t);
    expect(elegido(t), 0); // sin medir no se recomienda nada
    await mide(t, 3200);
    expect([elegido(t), valor(t, 'obturador'), valor(t, 'iso')], [64, '1/60', '100']);
    expect(cerrado(t, Par.filtro), isFalse);

    await toca(t, find.byKey(const Key('meta_nitido')));
    expect([elegido(t), valor(t, 'obturador')], [16, '1/240']);
    await toca(t, find.byKey(const Key('meta_cine')));

    // tocar otro filtro lo prueba y cede el obturador; al cerrarlo se queda aunque cambie la luz
    await toca(t, find.byKey(const Key('filtro16')));
    expect([elegido(t), valor(t, 'obturador')], [16, '1/200']);
    await toca(t, candado(Par.filtro));
    expect(cerrado(t, Par.filtro), isTrue);
    await mide(t, 1600); await mide(t, 1600); await mide(t, 1600);
    expect([elegido(t), valor(t, 'obturador')], [16, '1/100']);

    // la meta lo deja como al principio
    await toca(t, find.byKey(const Key('meta_cine')));
    expect([cerrado(t, Par.filtro), cerrado(t, Par.obturador), elegido(t)], [false, true, 32]);

    // deslizar algo cerrado lo abre, y se acomoda el filtro
    await t.drag(find.descendant(of: find.byKey(const Key('obturador')), matching: find.byType(Escala)), const Offset(-75, 0));
    await t.pumpAndSettle();
    expect(valor(t, 'obturador'), '1/80');
    expect(cerrado(t, Par.obturador), isFalse);
    expect(find.text('MIDIENDO'), findsNothing); // sin permiso de cámara no dice que mide
  });

  testWidgets('entre dos filtros lo dice, y «Acomodar» lo deja bien', (t) async {
    await abrirApp(t, tamano: const Size(375, 1600));
    await mide(t, 2600);
    expect(find.text('0.4 pasos claro'.toUpperCase()), findsNothing);
    expect(find.text('0.4 pasos claro'), findsOneWidget);
    await toca(t, find.text('ACOMODAR'));
    expect([elegido(t), valor(t, 'obturador'), valor(t, 'iso')], [32, '1/80', '100']);
    expect(find.text('Bien expuesto'), findsOneWidget);
  });

  testWidgets('escribir lo que marca el dron, la meta a mano, el movimiento y la ficha', (t) async {
    final a = await abrirApp(t, tamano: const Size(415, 2300));
    await toca(t, find.text('Escribir lo que marca el dron'));
    await t.enterText(find.widgetWithText(TextField, 'Obturador 1/'), '4000');
    await toca(t, find.text('CALCULAR'));
    expect(elegido(t), 64);
    await toca(t, find.byKey(const Key('meta_mano')));
    await toca(t, find.descendant(of: find.byType(BottomSheet), matching: find.text('1/500')));
    await toca(t, find.text('LISTO'));
    expect([elegido(t), valor(t, 'obturador')], [8, '1/500']);
    expect(a.guardado['meta'], 500);
    await t.tap(find.text('Cómo se va a ver el movimiento'));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('ND8 · 1/500'), findsOneWidget);
    await t.tap(find.text('Cómo se va a ver el movimiento'));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.text('Lo que graba el Mini 4 Pro'));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('100 – 1600'), findsNWidgets(2));
  });

  testWidgets('otro dron: tres cámaras, D-Log de ISO 400 y apertura que se mueve', (t) async {
    await abrirApp(t, tamano: const Size(415, 1500));
    await mide(t, 4000);
    await toca(t, find.byKey(const Key('contexto')));
    await toca(t, find.text('MINI 4 PRO · CAMBIAR'));
    await toca(t, find.text('Mavic 4 Pro'));
    expect(find.text('Tele 168 mm'), findsOneWidget);
    // de menos a más, de izquierda a derecha y luego al renglón de abajo
    double x(String s) { final p = t.getTopLeft(find.text(s)); return p.dy * 1000 + p.dx; }
    expect(x('Principal 28 mm') < x('Tele 70 mm'), isTrue);
    expect(x('FHD') < x('4K') && x('4K') < x('4K DCI'), isTrue);
    await toca(t, find.text('D-Log'));
    expect(find.textContaining('el ISO no baja de 400'), findsOneWidget);
    await toca(t, find.text('LISTO'));
    expect([valor(t, 'iso'), valor(t, 'apertura')], ['400', 'f/2.0']);
    await t.drag(find.descendant(of: find.byKey(const Key('apertura')), matching: find.byType(Escala)), const Offset(-80, 0));
    await t.pumpAndSettle();
    expect(valor(t, 'apertura'), 'f/2.8');
  });

  testWidgets('Ajustes: filtros, versión, datos, idioma y salir con atrás', (t) async {
    final a = await abrirApp(t, tamano: const Size(375, 1500));
    a.estado = 'espera_wifi';
    await t.tap(find.byTooltip('Ajustes'));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Hay versión 1.2.0'), findsOneWidget);
    await t.tap(find.byKey(const Key('tengo4')));
    await t.tap(find.byType(Switch));
    await t.pump(const Duration(milliseconds: 300));
    expect(a.guardado['filtros'], [4, 8, 16, 32, 64]);
    expect(a.guardado['conDatos'], isTrue);
    await t.tap(find.byKey(const Key('idioma')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('English').last);
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 300));
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    }
    expect(find.text('SETTINGS'), findsOneWidget);
    expect(a.guardado['idioma'], 'en');
    await t.tap(find.text('Camera and metering'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.byTooltip('Share the app'));
    expect(a.llamadas.last.arguments['texto'], contains('measures the light'));
    await t.binding.handlePopRoute();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('SETTINGS'), findsNothing);
    expect(find.text('SHUTTER'), findsOneWidget);
  });

  testWidgets('si ya bajó y falta el permiso, se avisa en la pantalla principal', (t) async {
    final a = await abrirApp(t);
    a.estado = 'lista';
    await t.tap(find.byTooltip('Ajustes'));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('INSTALAR'), findsOneWidget);
    await t.tap(find.byTooltip('Cerrar'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('DAR ESE PERMISO'), findsOneWidget);
  });

  // Ningún texto se sale en pantallas chicas, con letra grande ni en otros idiomas (un desborde truena la prueba).
  for (final idioma in ['es', 'en', 'pt']) {
    for (final (tamano, letra) in const [(Size(320, 568), 1.0), (Size(360, 740), 1.6), (Size(800, 1280), 1.0)]) {
      testWidgets('$idioma a ${tamano.width.round()}, letra $letra: el paseo entero, la pantalla y Ajustes', (t) async {
        final a = await abrirApp(t, tamano: tamano, letra: letra, ajustes: {'idioma': idioma});
        for (var i = 0; i < 5; i++) {
          final p = t.widget<Paseo>(find.byType(Paseo));
          expect(p.paso, i);
          final pantalla = Offset.zero & tamano;
          if (i != 3) expect(pantalla.inflate(4).contains(p.donde.topLeft) && pantalla.inflate(4).contains(p.donde.bottomRight), isTrue, reason: 'paso ${i + 1}: ${p.donde}');
          final boton = t.getRect(find.descendant(of: find.byType(Paseo), matching: find.byType(FilledButton)));
          expect(pantalla.contains(boton.topLeft) && pantalla.contains(boton.bottomRight), isTrue, reason: 'paso ${i + 1}: $boton');
          await toca(t, find.descendant(of: find.byType(Paseo), matching: find.byType(FilledButton)));
        }
        expect(find.byType(Paseo), findsNothing);
        expect(a.guardado['paseo'], isTrue);
        await mide(t, 2600);
        final lista = find.byType(Scrollable).first;
        await t.fling(lista, const Offset(0, -3000), 3000);
        await t.pumpAndSettle();
        await t.fling(lista, const Offset(0, 6000), 6000);
        await t.pumpAndSettle();
        await t.tap(find.byIcon(Icons.menu));
        await t.pump(const Duration(milliseconds: 300));
        await t.fling(find.byType(ListView).last, const Offset(0, -2000), 3000);
        await t.pump(const Duration(seconds: 1));
        expect(t.takeException(), isNull);
      });
    }
  }
}
