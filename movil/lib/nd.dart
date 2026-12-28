// Núcleo de Lumen Boss: la cuenta del filtro ND.
// Lee la exposición de una foto (EXIF) o de un .SRT de DJI y calcula qué filtro ND poner.
import 'dart:math' as math;
import 'dart:typed_data';

part 'drones.dart';

double log2(num x) => math.log(x) / math.ln2;

/// Un perfil de color con su ISO de video. El mínimo importa: con D-Log de 400 hace falta más filtro.
class Perfil {
  final String nombre;
  final int isoMin, isoMax, isoMaxLenta;
  const Perfil(this.nombre, this.isoMin, this.isoMax, this.isoMaxLenta);
}

/// Una resolución con los cuadros por segundo que deja; [lenta]: los que DJI entrega como cámara lenta.
class Modo {
  final String nombre, px;
  final List<int> fps, lenta;
  final int puntos; // ancho por alto
  const Modo(this.nombre, this.px, this.fps, this.lenta, this.puntos);
}

class Camara {
  final String nombre, sensor;
  final num? mm, campo; // equivalente en 35 mm y campo de visión en grados
  final List<double> aperturas; // más de una = se puede cerrar
  final int? mbps, mbpsReal; // tasa máxima en Mb/s: la que publica DJI y la vista en videos reales si es mayor
  final int? rapido; // rapido: el obturador más corto, 1/x; null si DJI no lo publica para video
  final String? lento;
  final List<Perfil> perfiles;
  final List<Modo> modos;
  const Camara(this.nombre, this.sensor, {this.mm, this.campo, required this.aperturas, this.mbps, this.mbpsReal, this.lento, this.rapido,
      required this.perfiles, required this.modos});
}

class Dron {
  final String clave, nombre, serie, fuente;
  final List<int>? juegoOficial;
  final String? nota;
  final List<Camara> camaras;
  const Dron(this.clave, this.nombre, this.serie, this.fuente, {this.juegoOficial, this.nota, required this.camaras});
}

/// Cómo se va a grabar: dron, cámara, resolución, cuadros, color y apertura. Lo que no exista en ese dron se corrige solo.
class Toma {
  final Dron dron;
  final Camara camara;
  final Modo modo;
  final Perfil perfil;
  final int fps;
  final double apertura;
  /// Obturador que pidió la persona, como 1/x; null = la regla de 180°.
  final int? metaPropia;
  const Toma._(this.dron, this.camara, this.modo, this.perfil, this.fps, this.apertura, this.metaPropia);

  factory Toma({String dron = 'mini4pro', String? camara, String? modo, String? perfil, int fps = 30, double? apertura, int? metaPropia}) {
    final d = drones[dron] ?? drones['mini4pro']!;
    final c = d.camaras.firstWhere((x) => x.nombre == camara, orElse: () => d.camaras.first);
    // sin resolución pedida, 4K; si no la trae, la más alta sin contar las verticales (van de menos a más)
    final m = c.modos.firstWhere((x) => x.nombre == modo,
        orElse: () => c.modos.firstWhere((x) => x.nombre == '4K', orElse: () => c.modos.lastWhere((x) => !x.nombre.contains('vertical'))));
    final f = m.fps.contains(fps) ? fps : m.fps.reduce((a, b) => (a - fps).abs() <= (b - fps).abs() ? a : b);
    return Toma._(d, c, m, c.perfiles.firstWhere((x) => x.nombre == perfil, orElse: () => c.perfiles.first), f,
        c.aperturas.contains(apertura) ? apertura! : c.aperturas.first,
        // un cuadro no puede durar abierto más de lo que dura: a 60 cuadros no hay 1/30
        metaPropia != null && metaPropia >= f ? metaPropia : null);
  }

  bool get lenta => modo.lenta.contains(fps);
  int get isoBase => perfil.isoMin;
  int get isoMax => lenta ? perfil.isoMaxLenta : perfil.isoMax;
  double get obturadorMin => 1 / (camara.rapido ?? 8000);
  /// La regla de 180°: el doble de los cuadros por segundo.
  double get meta180 => 1 / (2 * fps);
  /// Obturador (1/x) para que cada cuadro salga claro y no barrido: cuatro veces más rápido que el de 180°.
  int get nitido => math.min(8 * fps, camara.rapido ?? 8000);
  double get meta => metaPropia == null ? meta180 : 1 / metaPropia!;

  /// Cuánto pesa el video, en Mb/s, de menos a más. null si DJI no publica la tasa de esa cámara.
  /// DJI solo da el máximo; de ahí se baja según puntos y cuadros. El exponente 0.3 y el margen salen de 45 videos
  /// reales (Mini 4 Pro, FPV y Mavic Mini, 2026-12-26): todos cayeron dentro del rango.
  (double, double)? get tasa {
    final tope = (camara.mbpsReal ?? camara.mbps)?.toDouble();
    if (tope == null) return null;
    final mayor = camara.modos.map((m) => m.puntos * m.fps.last).reduce(math.max);
    final centro = tope * math.pow(modo.puntos * fps / mayor, 0.3);
    return (centro * 0.75, math.min(tope * 1.03, centro * 1.15));
  }
  double get campoGrados {
    final g = camara.campo ?? (camara.mm == null ? 83 : 2 * math.atan(43.27 / 2 / camara.mm!) * 180 / math.pi);
    return math.min(g.toDouble(), 155); // los de 360 no caben en un cuadro plano
  }
}

const filtrosTodos = <int>[4, 8, 16, 32, 64, 128, 256, 512, 1000];

/// Los que vienen marcados al empezar: un juego común (UV y CPL no cuentan como ND). Cada quien marca los suyos.
const filtrosIniciales = <int>[8, 16, 32, 64];

/// Una medición de luz: lo que usó una cámara para exponer bien la escena.
class Medida {
  final double t, iso, n; // obturador en segundos, ISO, apertura
  final double sesgo; // compensación de exposición, en pasos
  final int ndPuesto; // filtro que traía esa cámara (1 = ninguno)
  final String origen; // 'vivo' | 'celular' | 'dron' | 'mano'
  final String etiqueta; // clave del texto que dice de dónde salió
  final String modelo;
  final int cuadros;
  final double? evMin, evMax;
  const Medida({required this.t, required this.iso, required this.n, this.sesgo = 0, this.ndPuesto = 1,
      required this.origen, this.etiqueta = '', this.modelo = '', this.cuadros = 0, this.evMin, this.evMax});

  Medida con({int? ndPuesto, String? origen, String? etiqueta}) => Medida(t: t, iso: iso, n: n, sesgo: sesgo,
      ndPuesto: ndPuesto ?? this.ndPuesto, origen: origen ?? this.origen, etiqueta: etiqueta ?? this.etiqueta,
      modelo: modelo, cuadros: cuadros, evMin: evMin, evMax: evMax);

  /// Luz de la escena en EV a ISO 100, sin contar el filtro que traía.
  double get evCamara => log2(n * n / t) - log2(iso / 100) + sesgo;

  /// Luz real de la escena: si la cámara traía filtro, había más luz de la que vio.
  double get ev => evCamara + log2(ndPuesto);
}

/// Obturador del dron sin filtro, a ISO base, para una luz dada.
double obturadorSinFiltro(double ev, Toma d) => d.apertura * d.apertura / math.pow(2, ev) * (100 / d.isoBase);

// ---------- modo manual con candados ----------

enum Par { filtro, obturador, iso, apertura }

const _obturadores = [25, 30, 40, 50, 60, 80, 100, 120, 160, 200, 240, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000,
  6400, 8000, 10000, 12800, 16000];
const _isos = [100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400, 8000, 10000, 12800, 25600];

/// Obturadores que se pueden escoger (como 1/x), de lento a rápido. Siempre incluye los de las metas.
List<int> obturadoresDe(Toma d) {
  final tope = d.camara.rapido ?? 8000;
  return ({..._obturadores, 2 * d.fps, d.nitido, if (d.metaPropia != null) d.metaPropia!}.where((x) => x >= d.fps && x <= tope).toList())..sort();
}

List<int> isosDe(Toma d) => ({..._isos, d.isoBase, d.isoMax}.where((x) => x >= d.isoBase && x <= d.isoMax).toList())..sort();

/// Hasta un tercio de paso, que es lo que mueve cada clic del dron, se da por bien expuesto.
const tolerancia = 0.35;

/// Lo que se pone en el dron. [error]: pasos de más (+, claro) o de menos (−, oscuro) que quedan.
class Ajuste {
  final int nd, obturador, iso; // obturador como 1/x
  final double apertura, error, pasosNd; // pasosNd: lo que tendría que quitar el filtro con lo demás así
  const Ajuste(this.nd, this.obturador, this.iso, this.apertura, this.error, this.pasosNd);
}

/// Como una cámara en manual: lo cerrado se queda y lo abierto se acomoda a la luz.
/// Con varios abiertos, primero se busca el filtro; lo que falte lo pone el ISO si quedó oscuro, o el obturador si quedó claro.
/// [movido] es lo último que movió la persona: se respeta mientras haya otra cosa abierta que pueda ceder.
Ajuste resolver(double ev, Toma d, {required List<int> filtros, required Set<Par> cerrados, Par? movido, int? iso, int nd = 1}) {
  var t = obturadoresDe(d).reduce((a, b) => _lejos(a, 1 / d.meta) <= _lejos(b, 1 / d.meta) ? a : b);
  var n = d.apertura, f = nd;
  final libres = {for (final p in Par.values) if (!cerrados.contains(p) && !(p == Par.apertura && d.camara.aperturas.length == 1)) p};
  if (libres.length > 1) libres.remove(movido);
  var i = libres.contains(Par.iso) || iso == null ? d.isoBase : iso.clamp(d.isoBase, d.isoMax);
  double error() => exposicionRelativa(ev, d, obturador: 1 / t, iso: i.toDouble(), nd: f, apertura: n);
  // el valor de la lista que deja la exposición más cerca de cero
  T mejor<T>(List<T> lista, void Function(T) pon) {
    var m = lista.first;
    var e = double.infinity;
    for (final x in lista) {
      pon(x);
      if (error().abs() < e - 1e-9) { e = error().abs(); m = x; }
    }
    pon(m);
    return m;
  }

  if (libres.contains(Par.filtro)) mejor(<int>[1, ...filtros]..sort(), (x) => f = x);
  for (final p in error() > 0 ? [Par.obturador, Par.iso, Par.apertura] : [Par.iso, Par.obturador, Par.apertura]) {
    if (!libres.contains(p) || error().abs() <= 0.17) continue; // menos de un sexto de paso no se nota
    if (p == Par.obturador) mejor(obturadoresDe(d), (x) => t = x);
    if (p == Par.iso) mejor(isosDe(d), (x) => i = x);
    if (p == Par.apertura) mejor(d.camara.aperturas, (x) => n = x);
  }
  return Ajuste(f, t, i, n, error(), error() + log2(f));
}

double _lejos(num a, num b) => (log2(a) - log2(b)).abs();

/// Con esta luz, ¿cómo queda la exposición del dron con estos ajustes?
/// Devuelve pasos: 0 = bien, positivo = más claro de la cuenta (quemado), negativo = oscuro.
double exposicionRelativa(double ev, Toma d, {required double obturador, required double iso, required int nd, double? apertura}) {
  final n = apertura ?? d.apertura;
  final evAjustes = log2(n * n / obturador) - log2(iso / 100) + log2(nd);
  return ev - evAjustes;
}

/// Cuánto se barre la imagen durante un cuadro, como fracción del ancho, mirando al frente o abajo
/// a una distancia dada del suelo o del sujeto.
double barridoFraccion(Toma d, {required double velocidadMs, required double distanciaM, required double obturador}) {
  final ancho = 2 * distanciaM * math.tan(d.campoGrados / 2 * math.pi / 180);
  return velocidadMs * obturador / ancho;
}

int redondoNd(double pasos) => math.pow(2, math.max(1, pasos.round())).toInt();

String textoObturador(double t) {
  if (t >= 1) return '${(t * 10).round() / 10} s';
  final d = 1 / t;
  int r;
  if (d < 100) {
    r = d.round();
  } else if (d < 1000) {
    r = (d / 5).round() * 5;
  } else {
    r = (d / 100).round() * 100;
  }
  return '1/$r';
}

/// Clave del texto que describe esa luz.
String claveLuz(double ev) {
  if (ev >= 15.5) return 'luz.muy_fuerte';
  if (ev >= 14.5) return 'luz.pleno';
  if (ev >= 13.5) return 'luz.bruma';
  if (ev >= 12.5) return 'luz.nublado_claro';
  if (ev >= 11.5) return 'luz.nublado';
  if (ev >= 10) return 'luz.sombra';
  return 'luz.poca';
}

// ---------- EXIF ----------

class _Tiff {
  final ByteData dv;
  final int base;
  final Endian e;
  _Tiff(this.dv, this.base, this.e);
  static const _tam = [0, 1, 1, 2, 4, 8, 1, 1, 2, 4, 8, 4, 8];

  Map<int, Object> ifd(int pos) {
    final tags = <int, Object>{};
    if (pos <= 0 || base + pos + 2 > dv.lengthInBytes) return tags;
    final n = dv.getUint16(base + pos, e);
    for (var i = 0; i < n; i++) {
      final p0 = base + pos + 2 + i * 12;
      if (p0 + 12 > dv.lengthInBytes) break;
      final tag = dv.getUint16(p0, e), tipo = dv.getUint16(p0 + 2, e), cuenta = dv.getUint32(p0 + 4, e);
      if (tipo >= _tam.length) continue;
      final tam = _tam[tipo] * cuenta;
      if (tam == 0) continue;
      final p = tam <= 4 ? p0 + 8 : base + dv.getUint32(p0 + 8, e);
      if (p + tam > dv.lengthInBytes) continue;
      switch (tipo) {
        case 2:
          final sb = StringBuffer();
          for (var k = 0; k < cuenta; k++) {
            final c = dv.getUint8(p + k);
            if (c == 0) break;
            sb.writeCharCode(c);
          }
          tags[tag] = sb.toString().trim();
        case 3:
          tags[tag] = dv.getUint16(p, e).toDouble();
        case 4:
          tags[tag] = dv.getUint32(p, e).toDouble();
        case 5:
          final den = dv.getUint32(p + 4, e);
          tags[tag] = den == 0 ? double.nan : dv.getUint32(p, e) / den;
        case 9:
          tags[tag] = dv.getInt32(p, e).toDouble();
        case 10:
          final den = dv.getInt32(p + 4, e);
          tags[tag] = den == 0 ? double.nan : dv.getInt32(p, e) / den;
      }
    }
    return tags;
  }
}

int _buscarTiff(ByteData dv) {
  final n = dv.lengthInBytes;
  if (n < 12) return -1;
  if (dv.getUint16(0) == 0xffd8) {
    var p = 2;
    while (p + 4 < n) {
      if (dv.getUint8(p) != 0xff) break;
      final m = dv.getUint8(p + 1), largo = dv.getUint16(p + 2);
      if (m == 0xe1 && p + 10 < n && dv.getUint32(p + 4) == 0x45786966 && dv.getUint16(p + 8) == 0) return p + 10;
      if (m == 0xda) break;
      p += 2 + largo;
    }
  }
  final m0 = dv.getUint16(0);
  if ((m0 == 0x4949 || m0 == 0x4d4d) && dv.getUint16(2, m0 == 0x4949 ? Endian.little : Endian.big) == 42) return 0;
  final tope = math.min(n - 10, 4 * 1024 * 1024);
  for (var p = 0; p < tope; p++) {
    if (dv.getUint8(p) == 0x45 && dv.getUint32(p) == 0x45786966 && dv.getUint16(p + 4) == 0) {
      final t = dv.getUint16(p + 6);
      if (t == 0x4949 || t == 0x4d4d) return p + 6;
    }
  }
  return -1;
}

/// Lee ISO, obturador y apertura de una foto (JPG, DNG o HEIC). null si no los trae.
Medida? leerExif(Uint8List bytes) {
  final dv = ByteData.sublistView(bytes);
  final base = _buscarTiff(dv);
  if (base < 0 || base + 8 > dv.lengthInBytes) return null;
  final marca = dv.getUint16(base);
  if (marca != 0x4949 && marca != 0x4d4d) return null;
  final e = marca == 0x4949 ? Endian.little : Endian.big;
  if (dv.getUint16(base + 2, e) != 42) return null;
  final tiff = _Tiff(dv, base, e);
  final ifd0 = tiff.ifd(dv.getUint32(base + 4, e));
  final ptr = ifd0[0x8769];
  final x = ptr is double ? tiff.ifd(ptr.toInt()) : <int, Object>{};
  double? num_(int tag) {
    final v = x[tag];
    return v is double && v.isFinite ? v : null;
  }

  var t = num_(0x829a), n = num_(0x829d), iso = num_(0x8827);
  if ((t ?? 0) <= 0 && num_(0x9201) != null) t = math.pow(2, -num_(0x9201)!).toDouble();
  if ((n ?? 0) <= 0 && num_(0x9202) != null) n = math.pow(2, num_(0x9202)! / 2).toDouble();
  if ((iso ?? 0) <= 0) iso = num_(0x8833) ?? num_(0x8832);
  if ((t ?? 0) <= 0 || (n ?? 0) <= 0 || (iso ?? 0) <= 0) return null;
  final fab = '${ifd0[0x010f] ?? ''}', modelo = '${ifd0[0x0110] ?? ''}';
  final esDron = fab.toLowerCase().contains('dji') || RegExp(r'^FC\d{4}').hasMatch(modelo);
  return Medida(t: t!, iso: iso!, n: n!, sesgo: num_(0x9204) ?? 0, modelo: modelo,
      origen: esDron ? 'dron' : 'celular',
      etiqueta: esDron ? 'origen.foto_dron' : 'origen.foto');
}

/// Dron al que pertenece una foto según su modelo (vistos en fotos reales), o null.
String? dronDeModelo(String modelo) =>
    modelo.contains('FC8482') ? 'mini4pro' : modelo.contains('FC3305') ? 'fpv' : null;

// ---------- .SRT de DJI ----------

final _reSrt = RegExp(r'\[iso\s*:\s*(\d+)\]\s*\[shutter\s*:\s*1/([\d.]+)\]\s*\[fnum\s*:\s*([\d.]+)\]\s*\[ev\s*:\s*([-+\d./]+)\]');

/// Mediana de todos los cuadros de un .SRT de DJI. null si no trae exposición (los de las gafas).
Medida? leerSrt(String texto) {
  final cuadros = <Medida>[];
  for (final m in _reSrt.allMatches(texto)) {
    final iso = double.parse(m[1]!), den = double.tryParse(m[2]!) ?? 0;
    var n = double.tryParse(m[3]!) ?? 0;
    if (n > 50) n /= 100; // el FPV escribe 280 por f/2.8
    var sesgo = 0.0;
    final s = m[4]!;
    if (s.contains('/')) {
      final p = s.split('/');
      final b = double.tryParse(p[1]) ?? 0;
      sesgo = b == 0 ? 0 : (double.tryParse(p[0]) ?? 0) / b;
    } else {
      sesgo = double.tryParse(s) ?? 0;
    }
    if (iso > 0 && den > 0 && n > 0) cuadros.add(Medida(t: 1 / den, iso: iso, n: n, sesgo: sesgo, origen: 'dron'));
  }
  if (cuadros.isEmpty) return null;
  final evs = [for (final c in cuadros) c.evCamara]..sort();
  final m = evs.length >> 1;
  final med = evs.length.isOdd ? evs[m] : (evs[m - 1] + evs[m]) / 2;
  var rep = cuadros.first;
  for (final c in cuadros) {
    if ((c.evCamara - med).abs() < (rep.evCamara - med).abs()) rep = c;
  }
  return Medida(t: rep.t, iso: rep.iso, n: rep.n, sesgo: rep.sesgo, origen: 'dron', cuadros: cuadros.length,
      evMin: evs.first, evMax: evs.last, etiqueta: 'origen.srt');
}
