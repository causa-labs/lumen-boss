// La cuenta contra casos hechos a mano, y contra originales reales si se da la carpeta:
//   flutter test --dart-define=MUESTRAS=C:/ruta/a/muestras
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_boss/nd.dart';

const muestras = String.fromEnvironment('MUESTRAS');

const deFabrica = {Par.obturador, Par.iso, Par.apertura}; // los candados como abre la app

void main() {
  Medida mano(double den, {double iso = 100, double n = 1.7, int nd = 1}) =>
      Medida(t: 1 / den, iso: iso, n: n, origen: 'mano', ndPuesto: nd);

  Ajuste pide(double ev, Toma t, {List<int> filtros = filtrosTodos}) => resolver(ev, t, filtros: filtros, cerrados: deFabrica);

  test('Mini 4 Pro 1/4000 a 30 cuadros: 4000/60 = 67 veces -> ND64', () {
    final r = pide(mano(4000).ev, Toma(dron: 'mini4pro', fps: 30));
    expect([r.nd, r.obturador, r.iso], [64, 60, 100]);
  });

  test('FPV 1/2000 a 50 cuadros: 20 veces -> ND16; DJI no le da 30, así que se corrige a 50', () {
    final t = Toma(dron: 'fpv', fps: 30);
    expect(t.fps, 50);
    expect(pide(mano(2000, n: 2.8).ev, t).nd, 16);
  });

  test('el peso estimado contiene lo que pesan los videos reales', () {
    const reales = [ // dron, modo, cuadros, Mb/s medidos con ffprobe (2026-12-26)
      ('mini4pro', '4K', 60, 135), ('mini4pro', '4K', 60, 137), ('fpv', '4K', 60, 153), ('fpv', '4K', 60, 156), ('fpv', 'FHD', 60, 103), ('fpv', 'FHD', 60, 92),
      ('mavicmini', '2.7K', 30, 38), ('mavicmini', '2.7K', 30, 31), ('mavicmini', 'FHD', 60, 39), ('mavicmini', 'FHD', 30, 34), ('mavicmini', 'FHD', 30, 28),
    ];
    for (final (d, m, f, real) in reales) {
      final t = Toma(dron: d, modo: m, fps: f);
      final (a, b) = t.tasa!;
      expect(t.fps, f);
      expect(real, inInclusiveRange(a, b), reason: '$d $m $f: $a a $b');
    }
  });

  test('la meta propia manda, y se quita si no cabe en esos cuadros', () {
    expect(Toma(fps: 30, metaPropia: 100).meta, 1 / 100);
    expect(Toma(fps: 60, metaPropia: 30).meta, 1 / 120);
    expect(Toma(fps: 30).meta, 1 / 60);
  });

  test('1/6400 a 60 cuadros: 53 veces -> ND64, y queda 0.26 pasos oscuro', () {
    final r = pide(mano(6400).ev, Toma(dron: 'mini4pro', fps: 60));
    expect([r.nd, r.obturador], [64, 120]);
    expect(r.error, closeTo(-0.26, 0.01));
  });

  test('en D-Log de ISO 400 hacen falta dos pasos más de filtro', () {
    final ev = mano(1000, n: 2.8).ev;
    expect(pide(ev, Toma(dron: 'mavic3pro', fps: 30)).nd, 16);
    final r = pide(ev, Toma(dron: 'mavic3pro', perfil: 'D-Log', fps: 30));
    expect([r.nd, r.iso], [64, 400]);
  });

  test('cerrar la apertura pide menos filtro: f/5.6 son dos pasos menos que f/2.8', () {
    expect(pide(mano(2000, n: 2.8).ev, Toma(dron: 'mavic3classic', apertura: 5.6)).nd, 8);
  });

  test('todos los drones, cámaras, modos y colores dan una recomendación con sentido', () {
    for (final d in drones.values) {
      for (final c in d.camaras) {
        for (final m in c.modos) {
          for (final p in c.perfiles) {
            for (final f in m.fps) {
              final t = Toma(dron: d.clave, camara: c.nombre, modo: m.nombre, perfil: p.nombre, fps: f);
              expect([t.camara, t.modo, t.perfil, t.fps], [c, m, p, f]);
              final r = pide(14, t);
              expect([r.obturador, r.iso], [2 * f, t.isoBase], reason: '${d.nombre} ${m.nombre} $f');
              expect(r.error.abs(), lessThan(1.01));
              expect(barridoFraccion(t, velocidadMs: 8, distanciaM: 10, obturador: t.meta), inInclusiveRange(0.0, 1.0));
            }
          }
        }
      }
    }
    // lo que no existe en ese dron se corrige: el Spark solo graba a 30
    expect(Toma(dron: 'spark', camara: 'Tele', modo: '8K', perfil: 'HLG', fps: 120, apertura: 8).fps, 30);
  });

  test('medido en otra cámara: f/2.8 1/2000 equivale a 1/5400 en el Mini 4 Pro', () {
    final ev = mano(2000, n: 2.8).ev;
    expect(textoObturador(obturadorSinFiltro(ev, Toma(dron: 'mini4pro'))), '1/5400');
  });

  test('si la toma traía ND16, había 4 pasos más de luz', () {
    expect(mano(100, nd: 16).ev - mano(100).ev, closeTo(4, 1e-9));
  });

  test('solo con el juego oficial y poca luz: sin filtro', () {
    expect(pide(mano(100).ev, Toma(dron: 'mini4pro', fps: 30), filtros: [16, 64, 256]).nd, 1);
  });

  test('la exposición contra la cuenta a mano', () {
    final ev = mano(6400).ev, d = Toma(dron: 'mini4pro');
    // sin filtro y a 1/120 queda quemado casi 6 pasos
    expect(exposicionRelativa(ev, d, obturador: 1 / 120, iso: 100, nd: 1), closeTo(5.74, 0.01));
  });

  group('candados', () {
    Ajuste r(double den, Set<Par> cerrados, {Toma? toma, Par? movido, int? iso, int nd = 1}) =>
        resolver(mano(den).ev, toma ?? Toma(), filtros: filtrosIniciales, cerrados: cerrados, movido: movido, iso: iso, nd: nd);

    test('como abre la app: 1/4000 pide ND64 a 1/60 e ISO 100', () {
      final a = r(4000, deFabrica);
      expect([a.nd, a.obturador, a.iso], [64, 60, 100]);
      expect(a.error, closeTo(0.06, 0.01)); // 66.7 veces y el filtro quita 64
    });
    test('nítido, 1/240 a 30 cuadros: con la misma luz pide ND16', () {
      final t = Toma(metaPropia: Toma().nitido);
      expect(r(4000, deFabrica, toma: t).nd, 16);
    });
    test('cerrar ND16 y abrir el obturador: 1/3200 entre 16 = 1/200', () {
      final a = r(3200, {Par.filtro, Par.iso, Par.apertura}, nd: 16);
      expect([a.nd, a.obturador, a.iso], [16, 200, 100]);
      expect(a.error.abs(), lessThan(0.01));
    });
    test('cerrado de verdad se queda: entre dos filtros, dice cuánto falta en vez de moverlo', () {
      final a = r(2600, deFabrica); // 43 veces: ND32 deja 0.44 pasos claro
      expect([a.nd, a.obturador, a.iso], [32, 60, 100]);
      expect(a.error, closeTo(0.44, 0.01));
      // con obturador e ISO abiertos, el obturador se lleva la diferencia
      expect(r(2600, {Par.apertura}).obturador, 80);
    });
    test('poca luz y todo abierto: primero sube el ISO, no se alarga el obturador', () {
      final a = r(15, {Par.apertura});
      expect([a.nd, a.obturador, a.iso], [1, 60, 400]);
    });
    test('lo recién movido se respeta si otra cosa puede ceder', () {
      final a = r(4000, {Par.obturador, Par.apertura}, movido: Par.iso, iso: 400);
      expect(a.iso, 400);
      expect(a.error, closeTo(2.06, 0.01)); // ND64 es el más fuerte que hay
      // solo, sin nadie más que ceda, sí se acomoda
      expect(r(40, {Par.filtro, Par.obturador, Par.apertura}, movido: Par.iso, iso: 400).iso, 160);
    });
    test('todo cerrado: solo dice cómo queda', () {
      final a = r(4000, Par.values.toSet(), nd: 1);
      expect([a.nd, a.obturador, a.iso], [1, 60, 100]);
      expect(a.error, closeTo(6.06, 0.01));
    });
    test('la apertura fija no cuenta como abierta', () {
      expect(r(4000, {Par.obturador, Par.iso}).apertura, 1.7);
    });
    test('en todos los drones los valores existen en sus listas', () {
      for (final d in drones.values) {
        for (final c in d.camaras) {
          for (final p in c.perfiles) {
            for (final f in {for (final m in c.modos) ...m.fps}) {
              final t = Toma(dron: d.clave, camara: c.nombre, perfil: p.nombre, fps: f);
              for (final ev in [3.0, 10.0, 16.0]) {
                final a = resolver(ev, t, filtros: filtrosIniciales, cerrados: {});
                expect(obturadoresDe(t), contains(a.obturador));
                expect(isosDe(t), contains(a.iso));
                expect(c.aperturas, contains(a.apertura));
              }
            }
          }
        }
      }
    });
  });

  test('barrido: 10 m/s a 20 m, Mini 4 Pro, 1/60 -> 0.48 % del ancho', () {
    // ancho que ve = 2 * 20 * tan(41.05°) = 34.8 m; avanza 10/60 = 0.167 m
    final f = barridoFraccion(Toma(dron: 'mini4pro'), velocidadMs: 10, distanciaM: 20, obturador: 1 / 60);
    expect(f * 100, closeTo(0.478, 0.005));
  });

  group('originales reales', () {
    final dir = Directory(muestras);
    final hay = muestras.isNotEmpty && dir.existsSync();
    test('foto del Mini 4 Pro: ISO 100, 1/4000, f/1.7, FC8482', () {
      final m = leerExif(File('$muestras/mini4_0018_recorte.JPG').readAsBytesSync())!;
      expect([m.iso, (1 / m.t).round(), m.n, m.modelo, m.origen], [100, 4000, 1.7, 'FC8482', 'dron']);
      expect(dronDeModelo(m.modelo), 'mini4pro');
      expect(pide(m.ev, Toma(dron: 'mini4pro', fps: 30)).nd, 64);
    }, skip: !hay);
    test('foto del FPV: ISO 100, 1/2500, f/2.8, FC3305', () {
      final m = leerExif(File('$muestras/DJI_0772.JPG').readAsBytesSync())!;
      expect([m.iso, (1 / m.t).round(), m.n, dronDeModelo(m.modelo)], [100, 2500, 2.8, 'fpv']);
    }, skip: !hay);
    test('.SRT del FPV: mediana 1/2000 f/2.8, 4765 cuadros -> ND16 a 50', () {
      final m = leerSrt(File('$muestras/DJI_0765.SRT').readAsStringSync())!;
      expect([m.iso, (1 / m.t).round(), m.n, m.cuadros], [100, 2000, 2.8, 4765]);
      expect(pide(m.ev, Toma(dron: 'fpv', fps: 30)).nd, 16);
    }, skip: !hay);
    test('.SRT del Mini 4 Pro: mediana ISO 110, 1/6400', () {
      final m = leerSrt(File('$muestras/DJI_20261206135833_0001_D.SRT').readAsStringSync())!;
      expect([m.iso, (1 / m.t).round(), m.n, m.cuadros], [110, 6400, 1.7, 3329]);
    }, skip: !hay);
  });
}
