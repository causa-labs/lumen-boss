// Todos los idiomas traen los mismos textos y los mismos huecos, y no sobra ni falta ninguno en el código.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_boss/nd.dart';
import 'package:lumen_boss/textos.dart';

void main() {
  final textos = {for (final c in idiomas.keys) c: jsonDecode(File('idiomas/$c.json').readAsStringSync()) as Map<String, dynamic>};
  final es = textos['es']!;
  Set<String> huecos(Object? s) => {for (final m in RegExp(r'\{\w+\}').allMatches('$s')) m[0]!};

  for (final c in idiomas.keys) {
    test('$c: mismas claves y mismos huecos que es', () {
      expect(textos[c]!.keys.toSet(), es.keys.toSet());
      for (final k in es.keys.where((k) => k != 'drones')) {
        expect(textos[c]![k], isNotEmpty, reason: k);
        expect(huecos(textos[c]![k]), huecos(es[k]), reason: k);
      }
    });
    if (c != 'es') {
      test('$c: todas las notas de los drones están traducidas', () {
        final d = textos[c]!['drones'] as Map<String, dynamic>;
        for (final x in drones.values) { if (x.nota != null) expect(d.keys, contains(x.nota), reason: x.nombre); }
      });
    }
  }

  test('cada clave escrita entera en el código existe', () {
    final codigo = ['main', 'piezas'].map((f) => File('lib/$f.dart').readAsStringSync()).join();
    for (final m in RegExp(r"tx\('([a-z0-9_.]+)'").allMatches(codigo)) { expect(es.keys, contains(m[1])); }
    for (final m in RegExp(r"(?:Ayuda|Redondo)\((?:Icons\.\w+, )?'(\w+)'").allMatches(codigo)) { expect(es.keys, contains('ayuda.${m[1]}.texto')); }
  });
}
