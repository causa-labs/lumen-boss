// Lo que comparten las pruebas de pantalla: un Android de mentira y la app abierta.
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_boss/main.dart';

bool _conLetras = false;

/// Las letras de verdad: con las de prueba (cuadros) todo mide de más. ICONOS: ruta a MaterialIcons-Regular.otf, para las capturas.
Future<void> _letras() async {
  if (_conLetras) return;
  _conLetras = true;
  final iconos = Platform.environment['ICONOS'];
  for (final (familia, archivos) in [
    ('Atkinson', ['fuentes/AtkinsonHyperlegible-Regular.ttf', 'fuentes/AtkinsonHyperlegible-Bold.ttf']),
    ('Hombros', ['fuentes/BigShouldersDisplay-ExtraBold.ttf']),
    if (iconos != null) ('MaterialIcons', [iconos]),
  ]) {
    final l = FontLoader(familia);
    for (final a in archivos) { l.addFont(Future.value(ByteData.sublistView(File(a).readAsBytesSync()))); }
    await l.load();
  }
}

class AndroidFalso {
  final carpeta = Directory.systemTemp.createTempSync('lumenboss');
  final llamadas = <MethodCall>[];
  String estado = 'al_dia';
  Map<String, dynamic> get guardado => jsonDecode(File('${carpeta.path}/ajustes.json').readAsStringSync());
}

/// Abre la app sin permiso de cámara. [ajustes]: lo que había guardado.
Future<AndroidFalso> abrirApp(WidgetTester t, {Size tamano = const Size(375, 812), Map ajustes = const {'idioma': 'es', 'paseo': true}, double letra = 1, double escala = 1}) async {
  final a = AndroidFalso();
  File('${a.carpeta.path}/ajustes.json').writeAsStringSync(jsonEncode({'dron': 'mini4pro', ...ajustes}));
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (c) async {
    a.llamadas.add(c);
    return switch (c.method) {
      'carpeta' => a.carpeta.path,
      'permiso' => false,
      'actualizacion' || 'revisar' => {'estado': a.estado, 'codigo': 3, 'nombre': '1.1.0', 'codigoNuevo': 4, 'nombreNuevo': '1.2.0', 'avance': 0,
          'wifi': false, 'puedeInstalar': a.estado != 'lista', 'sdk': 35, 'telefono': 'prueba', 'bitacora': ['uno', 'dos']},
      _ => null,
    };
  });
  t.binding.defaultBinaryMessenger.setMockStreamHandler(luz, MockStreamHandler.inline(onListen: (_, __) {}));
  t.view.physicalSize = tamano * escala;
  t.view.devicePixelRatio = escala;
  t.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.runAsync(() async {
    await _letras();
    await t.pumpWidget(const App());
    await Future.delayed(const Duration(milliseconds: 300));
  });
  for (var i = 0; i < 4; i++) { await t.pump(const Duration(milliseconds: 50)); }
  return a;
}

/// Una lectura de la cámara: ISO 100, f/1.7 y 1/[den].
Future<void> mide(WidgetTester t, num den) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(luz.name,
      const StandardMethodCodec().encodeSuccessEnvelope({'t': 1 / den, 'iso': 100, 'n': 1.7, 'comp': 0.0, 'zona': 0.0}), (_) {});
  await t.pumpAndSettle();
}

String valor(WidgetTester t, String par) =>
    t.widget<Text>(find.descendant(of: find.byKey(Key(par)), matching: find.byKey(const Key('valor')))).data!;
