// Los textos viven en idiomas/<código>.json. Para agregar un idioma: copia en.json, tradúcelo y ponlo en esta lista.
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';

const idiomas = <String, String>{'es': 'Español', 'en': 'English', 'pt': 'Português'};

Map<String, dynamic> _textos = const {};

/// El idioma del teléfono si lo tenemos; si no, inglés.
String idiomaDelTelefono() {
  final c = PlatformDispatcher.instance.locale.languageCode;
  return idiomas.containsKey(c) ? c : 'en';
}

Future<void> cargarIdioma(String codigo) async =>
    _textos = jsonDecode(await rootBundle.loadString('idiomas/$codigo.json', cache: false)) as Map<String, dynamic>;

/// El texto de esa clave, con sus {huecos} llenos.
String tx(String clave, [Map<String, Object> valores = const {}]) {
  var s = _textos[clave] as String? ?? clave;
  for (final v in valores.entries) { s = s.replaceAll('{${v.key}}', '${v.value}'); }
  return s;
}

/// Los datos de los drones (drones.dart) están en español; aquí se traducen enteros o por palabras.
String datoDron(String s) {
  final d = _textos['drones'] as Map<String, dynamic>? ?? const {};
  if (d[s] != null) return d[s] as String;
  for (final e in d.entries) { s = s.replaceAll(e.key, e.value as String); }
  return s;
}
