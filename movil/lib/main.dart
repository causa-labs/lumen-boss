// Lumen Boss: mide la luz con la cámara del celular y dice qué filtro ND poner al dron.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart';

import 'nd.dart';
import 'piezas.dart';
import 'textos.dart';

const canal = MethodChannel('lumenboss/canal');
const luz = EventChannel('lumenboss/luz');
const pagina = 'lumen-boss.pages.dev';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Lumen Boss',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: tinta, brightness: Brightness.light).copyWith(surface: alu, primary: tinta, onPrimary: Colors.white, secondary: indice),
          scaffoldBackgroundColor: alu,
          fontFamily: 'Atkinson',
          textTheme: Typography.blackMountainView.apply(bodyColor: tinta, displayColor: tinta, fontFamily: 'Atkinson'),
          sliderTheme: const SliderThemeData(activeTrackColor: tinta, thumbColor: tinta, inactiveTrackColor: alu2),
        ),
        home: const Inicio(),
      );
}

class Inicio extends StatefulWidget {
  const Inicio({super.key});
  @override
  State<Inicio> createState() => _Inicio();
}

class _Inicio extends State<Inicio> with WidgetsBindingObserver {
  // lo que se guarda
  Toma toma = Toma(); // dron, cámara, resolución, cuadros, color y apertura
  List<int> filtros = List.of(filtrosIniciales);
  double calibracion = 0; // pasos que se suman a lo que mide el celular
  String? idioma; // null = el del teléfono
  bool conDatos = false; // bajar las versiones nuevas también con datos
  bool vioPaseo = false;
  File? _archivo;
  bool listo = false;

  // cámara en vivo
  bool permiso = false, camaraAbierta = false, pausada = false, fijo = false, sinDatos = false;
  String? errorCamara;
  StreamSubscription? _sub;
  final _ultimas = <Medida>[];
  Medida? vivo;
  Offset? punto; // dónde se tocó la imagen, de 0 a 1; null = toda la imagen
  Uint8List? foto; // la foto abierta, en chico, para enseñarla en el cuadro
  bool sinZonas = false; // no se pudo medir la parte tocada

  Medida? medida; // la que manda en el resultado
  String? error;

  // modo manual: los candados y lo que quedó puesto. El obturador puesto es la meta de la toma. No se guarda al cerrar.
  Set<Par> cerrados = {Par.obturador, Par.iso, Par.apertura};
  Par? movido;
  int? isoPuesto;
  int ndPuesto = 1;

  // a mano y movimiento
  final _obt = TextEditingController(), _iso = TextEditingController(text: '100');
  int _ndMano = 1;
  double altura = 10, velocidad = 8;

  // Ajustes, paseo y actualización
  bool enAjustes = false;
  int? paso;
  Rect _donde = Rect.zero;
  final _corre = ScrollController();
  final _lugares = List.generate(5, (_) => GlobalKey());
  Map act = const {}; // lo último que dijo Android sobre la versión y la actualización
  Map? cruda; // la última lectura de la cámara tal como llegó
  DateTime? _ultimaRevision;
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cargar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _reloj?.cancel();
    _corre.dispose();
    _obt.dispose();
    _iso.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    if (permiso && !camaraAbierta && !pausada) _abrir();
    _estadoApp().then((_) => _revisar());
  }

  Future<void> _cargar() async {
    try {
      final carpeta = await canal.invokeMethod<String>('carpeta');
      _archivo = File('$carpeta/ajustes.json');
      if (_archivo!.existsSync()) {
        final j = jsonDecode(_archivo!.readAsStringSync()) as Map<String, dynamic>;
        toma = Toma(dron: '${j['dron']}', camara: j['camara'] as String?, modo: j['modo'] as String?, perfil: j['perfil'] as String?,
            fps: j['fps'] is int ? j['fps'] : 30, apertura: (j['apertura'] as num?)?.toDouble(), metaPropia: j['meta'] as int?);
        if (j['filtros'] is List && (j['filtros'] as List).isNotEmpty) filtros = [for (final f in j['filtros']) f as int];
        if (j['calibracion'] is num) calibracion = (j['calibracion'] as num).toDouble();
        if (idiomas.containsKey(j['idioma'])) idioma = j['idioma'] as String;
        conDatos = j['conDatos'] == true;
        vioPaseo = j['paseo'] == true;
      }
    } catch (_) {}
    await cargarIdioma(idioma ?? idiomaDelTelefono());
    if (!mounted) return;
    setState(() => listo = true);
    _sub = luz.receiveBroadcastStream().listen(_lectura);
    try {
      permiso = await canal.invokeMethod<bool>('permiso') ?? false;
    } catch (_) {}
    if (!mounted) return;
    setState(() {});
    if (!vioPaseo) _irAPaso(0);
    await _estadoApp();
    _revisar();
  }

  void _guardar() {
    try {
      _archivo?.writeAsStringSync(jsonEncode({'dron': toma.dron.clave, 'camara': toma.camara.nombre, 'modo': toma.modo.nombre,
          'perfil': toma.perfil.nombre, 'fps': toma.fps, 'apertura': toma.apertura, 'meta': toma.metaPropia, 'filtros': filtros,
          'calibracion': calibracion, 'idioma': idioma, 'conDatos': conDatos, 'paseo': vioPaseo}));
    } catch (_) {}
  }

  // ---------- versión nueva ----------

  // Pregunta a la bodega si hay versión nueva; sola, a lo mucho cada 30 minutos.
  Future<void> _revisar({bool aMano = false}) async {
    final ahora = DateTime.now();
    if (!aMano && _ultimaRevision != null && ahora.difference(_ultimaRevision!) < const Duration(minutes: 30)) return;
    _ultimaRevision = ahora;
    if (aMano && mounted) setState(() => act = {...act, 'estado': 'revisando'});
    await _estadoApp('revisar', {'conDatos': conDatos});
  }

  Future<void> _estadoApp([String metodo = 'actualizacion', Map? datos]) async {
    try {
      final r = await canal.invokeMethod<Map>(metodo, datos);
      if (r != null && mounted) setState(() => act = r);
    } catch (_) {}
  }

  // Con Ajustes abierto se va leyendo cómo va la descarga o la instalación.
  void _ajustesAbiertos(bool si) {
    _reloj?.cancel();
    _reloj = null;
    setState(() => enAjustes = si);
    if (!si) return;
    _estadoApp();
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) => _estadoApp());
  }

  // ---------- cámara y medida ----------

  Future<void> _abrir() async {
    try {
      final ok = await canal.invokeMethod<bool>('abrir') ?? false;
      if (mounted) setState(() { camaraAbierta = ok; errorCamara = ok ? null : tx('error.camara'); });
    } on PlatformException {
      if (mounted) setState(() => errorCamara = tx('error.camara'));
    }
  }

  Future<void> _pausar() async {
    if (pausada) {
      setState(() => pausada = false);
      return _abrir();
    }
    setState(() { pausada = true; camaraAbierta = false; });
    try { await canal.invokeMethod('cerrar'); } catch (_) {}
  }

  void _lectura(dynamic d) {
    if (d is! Map || pausada) return;
    cruda = d;
    final t = d['t'], iso = d['iso'], n = d['n'];
    if (t is! num || iso is! num || n is! num || t <= 0 || iso <= 0 || n <= 0) {
      if (!sinDatos) setState(() => sinDatos = true);
      return;
    }
    // si la cámara no mide por zonas, el obturador se corrige con lo clara u oscura que sale la parte tocada
    final zona = math.pow(2, (d['zona'] as num?)?.toDouble() ?? 0);
    _ultimas.add(Medida(t: t / zona, iso: iso.toDouble(), n: n.toDouble(),
        sesgo: (d['comp'] as num?)?.toDouble() ?? 0, origen: 'vivo', etiqueta: 'origen.camara'));
    if (_ultimas.length > 9) _ultimas.removeAt(0);
    // la de en medio de las últimas lecturas: quita los brincos
    final orden = List.of(_ultimas)..sort((a, b) => a.evCamara.compareTo(b.evCamara));
    if (fijo) return;
    setState(() {
      sinDatos = false;
      vivo = orden[orden.length >> 1];
      if (medida == null || medida!.origen == 'vivo') { medida = vivo; error = null; }
    });
  }

  bool get _delCelular => medida?.origen == 'vivo' || medida?.origen == 'celular';
  double? get ev => medida == null ? null : medida!.ev + (_delCelular ? calibracion : 0);

  // Como en cualquier cámara: se toca lo que importa y la medida se va a esa parte (null = toda la imagen).
  Future<void> _medirEn(Offset? p) async {
    if (pausada) await _pausar();
    setState(() {
      punto = p; foto = null; fijo = false; error = null; sinZonas = false;
      _ultimas.clear(); // lo leído antes era de otra parte
      if (vivo != null) medida = vivo;
    });
    var ok = false;
    try {
      ok = await canal.invokeMethod<bool>(p == null ? 'medirTodo' : 'medir', p == null ? null : {'x': p.dx, 'y': p.dy}) ?? false;
    } catch (_) {}
    if (!ok && mounted) setState(() { sinZonas = p != null; punto = null; });
  }

  Future<void> _elegir({required bool galeria}) async {
    try {
      final r = await canal.invokeMethod<Map>(galeria ? 'galeria' : 'elegir');
      if (r == null || !mounted) return;
      final bytes = r['bytes'] as Uint8List;
      final srt = '${r['nombre']}'.toLowerCase().endsWith('.srt');
      final m = srt ? leerSrt(utf8.decode(bytes, allowMalformed: true)) : leerExif(bytes);
      if (m == null) return setState(() => error = tx(srt ? 'error.srt' : 'error.foto'));
      final d = srt ? ((m.n - 1.7).abs() < 0.05 && !toma.camara.aperturas.contains(1.7) ? 'mini4pro' : null) : dronDeModelo(m.modelo);
      setState(() {
        if (d != null) _ponDron(d);
        medida = m; foto = r['mini'] as Uint8List?; error = null; fijo = true;
      });
    } on PlatformException {
      if (mounted) setState(() => error = tx('error.archivo'));
    }
  }

  void _elegirFoto() => _hoja((ctx, _) => [
        Collar(tx('ayuda.foto.titulo')),
        Margen(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Chico(tx('foto.explica')),
          Boton(tx('foto.galeria'), () { Navigator.of(ctx).pop(); _elegir(galeria: true); }, icono: Icons.photo_library_outlined),
          Boton(tx('foto.archivo'), () { Navigator.of(ctx).pop(); _elegir(galeria: false); }, icono: Icons.folder_open),
        ])),
      ], conListo: false);

  Medida? _deMano() {
    final d = double.tryParse(_obt.text.trim()) ?? 0, iso = double.tryParse(_iso.text.trim()) ?? 0;
    if (d <= 0 || iso <= 0) {
      setState(() => error = tx('error.mano'));
      return null;
    }
    return Medida(t: 1 / d, iso: iso, n: toma.apertura, origen: 'mano', ndPuesto: _ndMano, etiqueta: 'origen.mano');
  }

  // Al calibrar, el dron es la referencia: si el celular midió otra cosa en el mismo momento, se guarda la diferencia.
  void _usarMano({bool calibrar = false}) {
    final m = _deMano();
    if (m == null || (calibrar && vivo == null)) return;
    FocusScope.of(context).unfocus();
    setState(() { if (calibrar) calibracion = m.ev - vivo!.ev; medida = m; foto = null; error = null; fijo = true; });
    if (calibrar) _guardar();
    _corre.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  // ---------- la toma y los candados ----------

  /// Cambiar de dron, de cuadros o de meta deja los candados como al abrir la app.
  void _ponToma(Toma t) {
    toma = t;
    cerrados = {Par.obturador, Par.iso, Par.apertura};
    movido = null;
    isoPuesto = null;
    _guardar();
  }

  void _ponDron(String d) {
    if (d != toma.dron.clave) _ponToma(Toma(dron: d, modo: toma.modo.nombre, perfil: toma.perfil.nombre, fps: toma.fps));
  }

  /// La misma toma con un ajuste cambiado.
  Toma _con({String? camara, String? modo, String? perfil, int? fps, double? apertura}) => Toma(dron: toma.dron.clave,
      camara: camara ?? toma.camara.nombre, modo: modo ?? toma.modo.nombre, perfil: perfil ?? toma.perfil.nombre,
      fps: fps ?? toma.fps, apertura: apertura ?? toma.apertura, metaPropia: toma.metaPropia);

  Toma _conMeta(int? x) => Toma(dron: toma.dron.clave, camara: toma.camara.nombre, modo: toma.modo.nombre, perfil: toma.perfil.nombre,
      fps: toma.fps, apertura: toma.apertura, metaPropia: x == 2 * toma.fps ? null : x);

  bool get _aperturaFija => toma.camara.aperturas.length == 1;

  void _pon(Par p, num v) {
    if (p == Par.filtro) ndPuesto = v as int;
    if (p == Par.obturador) toma = _conMeta(v as int);
    if (p == Par.iso) isoPuesto = v as int;
    if (p == Par.apertura) toma = _con(apertura: v as double);
  }

  /// Mover algo lo abre si estaba cerrado, y lo demás se acomoda. Si no hay nada más abierto, cede el filtro (o el obturador).
  void _mover(Par p, num v) => setState(() {
        _pon(p, v);
        movido = p;
        cerrados.remove(p);
        final otros = Par.values.where((x) => x != p && !cerrados.contains(x) && !(x == Par.apertura && _aperturaFija));
        if (otros.isEmpty) cerrados.remove(p == Par.filtro ? Par.obturador : Par.filtro);
        _guardar();
      });

  void _candado(Par p, Ajuste a) => setState(() {
        if (movido == p) movido = null;
        if (cerrados.remove(p)) return;
        // al cerrar, se queda lo que se está viendo
        _pon(p, switch (p) { Par.filtro => math.max(1, a.nd), Par.obturador => a.obturador, Par.iso => a.iso, Par.apertura => a.apertura });
        cerrados.add(p);
        _guardar();
      });

  void _cambiaMeta(int i) {
    if (i == 2) return _elegirMeta();
    setState(() => _ponToma(_conMeta(i == 0 ? null : toma.nitido)));
  }

  Ajuste _ajuste({Set<Par>? con, int? nd}) => resolver(ev!, toma, filtros: filtros, cerrados: con ?? cerrados, movido: con == null ? movido : null, iso: isoPuesto, nd: nd ?? ndPuesto);

  // ---------- pantalla ----------

  @override
  Widget build(BuildContext context) {
    if (!listo) return const Scaffold(body: SizedBox());
    final a = ev == null
        ? Ajuste(0, (1 / toma.meta).round(), isoPuesto ?? toma.isoBase, toma.apertura, 0, 0)
        : _ajuste();
    return PopScope(
      canPop: !enAjustes && paso == null,
      onPopInvokedWithResult: (salio, _) { if (!salio) { paso != null ? _acabaPaseo() : _ajustesAbiertos(false); } },
      child: Scaffold(body: Stack(children: [
        ExcludeSemantics(excluding: enAjustes || paso != null, child: SafeArea(child: _principal(a))),
        if (enAjustes) Positioned.fill(child: Material(color: alu, child: SafeArea(child: _ajustes()))),
        if (paso != null) Positioned.fill(child: Paseo(paso: paso!, total: _lugares.length, donde: _donde, alSaltar: _acabaPaseo,
            alSeguir: () => paso! + 1 == _lugares.length ? _acabaPaseo() : _irAPaso(paso! + 1))),
      ])),
    );
  }

  Widget _principal(Ajuste a) {
    final d = toma, obts = obturadoresDe(d), isos = isosDe(d), aps = d.camara.aperturas;
    return ListView(controller: _corre, padding: const EdgeInsets.only(bottom: 40), children: [
      SizedBox(height: 48, child: Row(children: [
        IconButton(icon: const Icon(Icons.menu, color: tinta, size: 30), tooltip: tx('ajustes'), onPressed: () => _ajustesAbiertos(true)),
        Text('LUMEN BOSS', textScaler: TextScaler.noScaling, style: grande(21).copyWith(letterSpacing: 2)),
        if (act['estado'] == 'lista' || act['estado'] == 'pide_confirmar') const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.circle, size: 10, color: indice)),
        const SizedBox(width: 8),
        Expanded(child: Align(alignment: Alignment.centerRight, child: Ayuda('dron', child: Semantics(button: true, child: InkWell(
          key: _lugares[0], onTap: _elegirDron,
          child: Container(height: 48, padding: const EdgeInsets.symmetric(horizontal: 8), child: FittedBox(fit: BoxFit.scaleDown, child: Row(key: const Key('contexto'), children: [
            Text('${d.dron.nombre.toUpperCase()} · ${d.fps} ${tx('cuadros.corto')}', textScaler: TextScaler.noScaling, style: letraRotulo.copyWith(fontSize: 16, letterSpacing: 0.5)),
            const Icon(Icons.arrow_drop_down, color: tinta),
          ]))),
        ))))),
      ])),
      if (error != null) Aviso(error!),
      if (errorCamara != null) Aviso(errorCamara!),
      if (sinZonas) Aviso(tx('error.zona')),
      if (sinDatos && vivo == null) Aviso(tx('error.sin_datos')),
      // Sin este permiso la versión nueva se baja, pero Android no deja instalarla.
      if (act['estado'] == 'lista' && act['puedeInstalar'] == false)
        Aviso(tx('version.falta_permiso', {'v': '${act['nombreNuevo']}'}), boton: tx('version.dar_permiso'), alTocar: () => canal.invokeMethod('pedirPermisoInstalar')),
      _camara(),
      const SizedBox(height: 8),
      KeyedSubtree(key: _lugares[2], child: RenglonMeta(elegida: a.obturador == 2 * d.fps ? 0 : a.obturador == d.nitido ? 1 : 2, alCambiar: _cambiaMeta)),
      Column(key: _lugares[3], children: [
        Container(
          height: 34, padding: const EdgeInsets.symmetric(horizontal: 6), decoration: const BoxDecoration(color: alu2, border: Border.symmetric(horizontal: BorderSide(color: tinta, width: 2))),
          child: Row(children: [
            Expanded(child: Candado(Par.filtro, cerrado: cerrados.contains(Par.filtro), alTocar: () => _candado(Par.filtro, a))),
            const SizedBox(width: 8),
            if (ev != null) Expanded(child: Align(alignment: Alignment.centerRight, child: FittedBox(fit: BoxFit.scaleDown, child: Text(_exposicion(a), key: const Key('exposicion'),
                textScaler: TextScaler.noScaling, style: letraRotulo.copyWith(color: a.error.abs() > tolerancia ? const Color(0xFF9C1B12) : tinta))))),
          ]),
        ),
        Ayuda('fila', child: FilaFiltros(filtros: filtros, elegido: a.nd, pasos: a.pasosNd, alTocar: (f) => _mover(Par.filtro, f))),
        Container(key: _lugares[4], decoration: const BoxDecoration(border: Border(top: BorderSide(color: tinta, width: 2))), child: Column(children: [
          RenglonPar(key: const Key('obturador'), candado: Candado(Par.obturador, cerrado: cerrados.contains(Par.obturador), alTocar: () => _candado(Par.obturador, a)),
              escala: Escala(rotulo: tx('par.obturador'), valores: [for (final x in obts) '1/$x'], indice: _cerca(obts, a.obturador), alMover: (i) => _mover(Par.obturador, obts[i]))),
          RenglonPar(key: const Key('iso'), candado: Candado(Par.iso, cerrado: cerrados.contains(Par.iso), alTocar: () => _candado(Par.iso, a)),
              escala: Escala(rotulo: tx('par.iso'), valores: [for (final x in isos) '$x'], indice: _cerca(isos, a.iso), alMover: (i) => _mover(Par.iso, isos[i]))),
          RenglonPar(key: const Key('apertura'), candado: Candado(Par.apertura, cerrado: cerrados.contains(Par.apertura), delDron: _aperturaFija, alTocar: _aperturaFija ? null : () => _candado(Par.apertura, a)),
              escala: _aperturaFija ? ValorFijo('f/${decimal(a.apertura)}', tx('apertura.fija'))
                  : Escala(rotulo: tx('par.apertura'), valores: [for (final x in aps) 'f/${decimal(x)}'], indice: aps.indexOf(a.apertura), alMover: (i) => _mover(Par.apertura, aps[i]))),
        ])),
      ]),
      if (ev != null) ..._detalles(a),
      const SizedBox(height: 12),
      Seccion(tx('mano.titulo'), child: _mano()),
      if (ev != null) Seccion(tx('mov.titulo'), child: _movimiento(a)),
      Seccion(tx('ficha.titulo', {'dron': d.dron.nombre}), child: FichaDron(d.dron)),
      Seccion(tx('cuenta.titulo'), child: Chico(tx('cuenta.texto'))),
    ]);
  }

  /// El índice del valor más cercano: lo guardado puede no estar en la lista de otro dron.
  static int _cerca(List<int> l, int v) {
    var k = 0;
    for (var i = 1; i < l.length; i++) { if ((log2(l[i]) - log2(v)).abs() < (log2(l[k]) - log2(v)).abs()) k = i; }
    return k;
  }

  String _exposicion(Ajuste a) => a.error.abs() <= tolerancia ? tx('expo.bien')
      : tx(a.error > 0 ? 'expo.claro' : 'expo.oscuro', {'x': a.error.abs().toStringAsFixed(1)});

  Widget _camara() {
    // Lo que quede de pantalla después de la respuesta, para que la imagen sea lo más grande.
    final q = MediaQuery.of(context), ancho = q.size.width - 16;
    final alto = (q.size.height - q.padding.vertical - 48 - 8 - 50 - 34 - 134 - 2 - 3 * RenglonPar.alto).clamp(permiso ? 230.0 : 290.0, math.max(290.0, ancho * 1.25)).toDouble();
    final v = fijo || pausada ? medida : vivo; // fija, se enseña lo que manda; no lo que la cámara iba leyendo
    final ajena = foto != null || (fijo && medida != null && medida!.origen != 'vivo');
    final estado = foto != null ? 'foto' : ajena ? (medida!.origen == 'mano' ? 'mano' : 'dron') : pausada ? 'pausada' : fijo ? 'fija' : 'midiendo';
    return Container(
      key: const Key('cuadro'), height: alto, margin: const EdgeInsets.symmetric(horizontal: 8), clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: tinta, borderRadius: BorderRadius.circular(10)),
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: tinta, width: 3)),
      child: LayoutBuilder(builder: (_, c) => Stack(fit: StackFit.expand, children: [
        if (permiso) AndroidView(viewType: 'lumenboss/vista', onPlatformViewCreated: (_) { punto = null; if (!pausada) _abrir(); }),
        if (pausada) const ColoredBox(color: tinta, child: Icon(Icons.pause, color: Colors.white54, size: 60)),
        if (foto != null) ColoredBox(color: tinta, child: Image.memory(foto!, fit: BoxFit.contain, gaplessPlayback: true)),
        if (permiso && foto == null && !pausada)
          Semantics(button: true, label: tx('camara.toca'), child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _medirEn(Offset(d.localPosition.dx / c.maxWidth, d.localPosition.dy / c.maxHeight)),
          )),
        if (foto == null && !pausada && punto != null)
          Positioned(left: punto!.dx * c.maxWidth - 32, top: punto!.dy * c.maxHeight - 32, child: const IgnorePointer(child: Mira())),
        if (fijo) Positioned(left: 14, right: 14, top: 54, bottom: 98, child: IgnorePointer(child: CustomPaint(painter: Esquinas()))),
        if (!permiso && foto == null)
          Positioned(left: 20, right: 20, top: 46, bottom: 72, child: Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tx('camara.permiso'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.3)),
            const SizedBox(height: 10),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: tinta, minimumSize: const Size(48, 48)), onPressed: () async {
              permiso = await canal.invokeMethod<bool>('permiso') ?? false;
              if (mounted) setState(() {});
            }, child: Text(tx('camara.dar_permiso'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          ])))),
        Positioned(left: 10, right: 10, top: 10, child: IgnorePointer(child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          if (permiso || ajena) Flexible(child: Pastilla(tx('estado.$estado').toUpperCase(), punto: estado == 'midiendo')),
          const SizedBox(width: 8),
          if (v != null) Flexible(child: Pastilla('ISO ${v.iso.round()} · ${textoObturador(v.t)}')),
        ]))),
        if (foto == null && !pausada && !fijo && punto != null)
          Positioned(right: 10, top: 50, child: Redondo(Icons.fullscreen, 'toda', () => _medirEn(null), lado: 48)),
        Positioned(left: 14, right: 14, bottom: 12, height: 76, child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Redondo(Icons.add_photo_alternate_outlined, 'foto', _elegirFoto),
          SizedBox(key: _lugares[1], width: 76, child: permiso || ajena ? Disparador(cerrado: fijo, alTocar: () => fijo ? _medirEn(ajena ? null : punto) : setState(() => fijo = medida != null)) : null),
          permiso ? Redondo(pausada ? Icons.play_arrow : Icons.pause, pausada ? 'seguir' : 'pausa', _pausar) : const SizedBox(width: 56),
        ])),
      ])),
    );
  }

  List<Widget> _detalles(Ajuste a) {
    final m = medida!, mayor = filtros.isEmpty ? 1 : filtros.reduce(math.max);
    final arreglo = a.error.abs() <= tolerancia ? null : _ajuste(con: {Par.filtro, Par.apertura}, nd: a.nd);
    final sin = obturadorSinFiltro(ev!, toma);
    return [
      if (arreglo != null)
        Aviso('${tx(a.error > 0 ? 'aviso.claro' : 'aviso.oscuro', {'x': a.error.abs().toStringAsFixed(1)})}'
            '${arreglo.error.abs() <= tolerancia ? ' ${tx('aviso.arreglo', {'t': '1/${arreglo.obturador}', 'iso': arreglo.iso})}' : ''}',
          boton: arreglo.error.abs() < a.error.abs() - 0.05 ? tx('aviso.acomodar') : null,
          alTocar: () => setState(() {
            ndPuesto = a.nd;
            cerrados = {Par.filtro, Par.apertura};
            movido = null;
          })),
      if (a.pasosNd < -0.5) Aviso(tx('aviso.poca_luz')),
      if (a.nd == mayor && a.pasosNd > log2(mayor) + 1) Aviso(tx('aviso.corto', {'nd': redondoNd(a.pasosNd)})),
      if (m.origen == 'dron' && m.t <= 1 / 7900) Aviso(tx('aviso.tope')),
      if (m.cuadros > 0 && m.evMax! - m.evMin! > 1) Aviso(tx('aviso.cambio')),
      Margen(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (m.origen == 'dron') ...[
          Chico(tx('puesto.pregunta')),
          SelectorNd(valor: m.ndPuesto, alCambiar: (v) => setState(() => medida = m.con(ndPuesto: v))),
        ],
        Chico('${tx('detalle.luz', {'ev': ev!.toStringAsFixed(1), 'luz': tx(claveLuz(ev!))})}\n'
            '${tx('detalle.sin', {'dron': toma.dron.nombre, 't': textoObturador(sin), 'n': decimal(toma.apertura), 'iso': toma.isoBase})}\n'
            '${tx('detalle.leido', {'de': tx(m.etiqueta), 'iso': m.iso.round(), 't': textoObturador(m.t), 'n': decimal(m.n)})}'
            '${_delCelular ? '\n${tx('detalle.aproximado')}' : ''}'
            '${calibracion != 0 && _delCelular ? '\n${tx('detalle.calibrado', {'x': conSigno(calibracion)})}' : ''}'),
      ])),
    ];
  }

  Widget _mano() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Chico(tx('mano.explica')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Campo(tx('mano.obturador'), _obt, '2000')),
          const SizedBox(width: 10),
          Expanded(child: Campo('ISO', _iso, '100')),
        ]),
        const SizedBox(height: 8),
        Chico(tx('mano.filtro')),
        SelectorNd(valor: _ndMano, alCambiar: (v) => setState(() => _ndMano = v)),
        Boton(tx('mano.calcular'), _usarMano),
        if (vivo != null) ...[
          Boton(tx('mano.calibrar'), () => _usarMano(calibrar: true)),
          const SizedBox(height: 6),
          Chico(tx('mano.calibrar.explica')),
        ],
      ]);

  Widget _movimiento(Ajuste a) {
    double barre(double obturador) => barridoFraccion(toma, velocidadMs: velocidad, distanciaM: altura, obturador: obturador);
    final sin = math.max(obturadorSinFiltro(ev!, toma), toma.obturadorMin), con = 1 / a.obturador, avance = barre(1 / toma.fps);
    String cuanto(double f) => tx('mov.barre', {'x': (f * 100).toStringAsFixed(f < 0.1 ? 1 : 0), 'px': (f * 3840).round()});
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Chico(tx('mov.explica')),
      DeslizadorLibre(tx('mov.distancia'), '${altura.round()} m', altura, 2, 120, (v) => setState(() => altura = v), log: true),
      DeslizadorLibre(tx('mov.velocidad'), '${velocidad.round()} m/s (${(velocidad * 3.6).round()} km/h)', velocidad, 1, 30, (v) => setState(() => velocidad = v)),
      for (final (nombre, t) in [(nombreNd(1), sin), (nombreNd(math.max(1, a.nd)), con)]) ...[
        Text('$nombre · ${textoObturador(t)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Franja(avance: avance, barrido: barre(t), fps: toma.fps),
        Chico(cuanto(barre(t))),
        const SizedBox(height: 8),
      ],
      Text(tx(avance < 0.004 ? 'mov.poco' : avance < 0.02 ? 'mov.medio' : 'mov.mucho'), style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Chico(tx('mov.limite')),
    ]);
  }

  // ---------- hojas que suben desde abajo ----------

  void _hoja(List<Widget> Function(BuildContext ctx, ValueChanged<Toma> cambia) contenido, {bool conListo = true}) {
    showModalBottomSheet(
      context: context, backgroundColor: alu, shape: const RoundedRectangleBorder(), isScrollControlled: true, useSafeArea: true,
      builder: (_) => StatefulBuilder(builder: (ctx, pon) {
        void cambia(Toma t) { setState(() => _ponToma(t)); pon(() {}); }
        return SafeArea(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Flexible(child: SingleChildScrollView(padding: const EdgeInsets.only(bottom: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: contenido(ctx, cambia)))),
          if (conListo) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Boton(tx('listo'), () => Navigator.of(ctx).pop(), negro: true)),
        ]));
      }),
    );
  }

  void _elegirDron() => _hoja((ctx, cambia) {
        final c = toma.camara;
        Widget grupo(String titulo, Widget hijo) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Collar(titulo), Margen(child: hijo)]);
        return [
          grupo(tx('dron'), Boton(tx('dron.cambiar', {'dron': toma.dron.nombre}), () async {
            final d = await Navigator.of(ctx).push<String>(MaterialPageRoute(builder: (_) => ListaDrones(toma.dron.clave)));
            if (d != null && mounted) { _ponDron(d); if (ctx.mounted) cambia(toma); }
          })),
          // Siempre a la vista, aunque sea una: si se esconde, parece que falta.
          grupo(tx('camara'), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Fichas<String>(valor: c.nombre, opciones: {for (final x in toma.dron.camaras) x.nombre: '${datoDron(x.nombre)}${toma.dron.camaras.length > 1 || x.mm == null ? '' : ' ${x.mm} mm'}'},
                alCambiar: (v) => cambia(_con(camara: v))),
            if (toma.dron.camaras.length == 1) Padding(padding: const EdgeInsets.only(top: 6), child: Chico(tx('camara.una'))),
          ])),
          grupo(tx('resolucion'), Fichas<String>(valor: toma.modo.nombre, opciones: {for (final x in c.modos) x.nombre: datoDron(x.nombre)}, alCambiar: (v) => cambia(_con(modo: v)))),
          grupo(tx('cuadros'), Fichas<int>(valor: toma.fps, opciones: {for (final f in toma.modo.fps) f: '$f'}, alCambiar: (v) => cambia(_con(fps: v)))),
          grupo(tx('peso'), Peso(toma)),
          if (c.perfiles.length > 1)
            grupo(tx('color'), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Fichas<String>(valor: toma.perfil.nombre, opciones: {for (final x in c.perfiles) x.nombre: datoDron(x.nombre)}, alCambiar: (v) => cambia(_con(perfil: v))),
              if (toma.isoBase > 100) Chico(tx('color.iso', {'perfil': toma.perfil.nombre, 'iso': toma.isoBase})),
            ])),
        ];
      });

  void _elegirMeta() => _hoja((ctx, cambia) => [
        Collar(tx('meta.titulo')),
        Margen(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Chico(tx('meta.explica', {'t': '1/${2 * toma.fps}'})),
          const SizedBox(height: 10),
          Fichas<int>(valor: toma.metaPropia ?? 2 * toma.fps, opciones: {for (final x in obturadoresDe(toma)) if (x <= 2000) x: '1/$x'}, alCambiar: (v) => cambia(_conMeta(v))),
        ])),
      ]);

  // ---------- el paseo ----------

  void _irAPaso(int i) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final caja = _lugares[i].currentContext?.findRenderObject();
      if (caja is! RenderBox || !_corre.hasClients) return;
      if (i == 0) {
        _corre.jumpTo(0);
      } else {
        // en pantallas chicas lo señalado puede quedar abajo: se corre lo justo para que se vea entero
        final hasta = RenderAbstractViewport.of(caja).getOffsetToReveal(caja, 1).offset;
        if (hasta > _corre.offset) _corre.jumpTo(math.min(hasta, _corre.position.maxScrollExtent));
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        var r = caja.localToGlobal(Offset.zero) & caja.size;
        if (i == 4) r = Rect.fromLTWH(r.left + 3, r.top, RenglonPar.anchoRotulo - 6, r.height); // solo los candados
        if (i >= 2 && i < 4) r = r.deflate(4);
        setState(() { paso = i; _donde = r; });
      });
      WidgetsBinding.instance.scheduleFrame();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _acabaPaseo() {
    setState(() { paso = null; vioPaseo = true; });
    if (_corre.hasClients) _corre.jumpTo(0);
    _guardar();
  }

  // ---------- Ajustes: una sola pantalla ----------

  String get _estadoVersion {
    final e = '${act['estado'] ?? ''}', n = '${act['nombreNuevo'] ?? ''}';
    final clave = e.contains('VERIFICATION') ? 'play_protect' : e.startsWith('fallo') ? 'fallo'
        : const ['revisando', 'al_dia', 'espera_wifi', 'bajando', 'lista', 'instalando', 'pide_confirmar', 'instalada'].contains(e) ? e : 'sin_revisar';
    return tx('version.$clave', {'v': n, 'x': '${act['avance'] ?? 0}'});
  }

  Widget _renglon(String texto, Widget control, {VoidCallback? alTocar}) => InkWell(onTap: alTocar, child: Container(
      constraints: const BoxConstraints(minHeight: 56), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(children: [
        Expanded(child: Text(texto, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        const SizedBox(width: 10),
        control,
      ])));

  Future<void> _ponIdioma(String c) async {
    idioma = c.isEmpty ? null : c;
    await cargarIdioma(idioma ?? idiomaDelTelefono());
    if (mounted) setState(() {});
    _guardar();
  }

  Widget _ajustes() {
    final lista = act['estado'] == 'lista';
    return Column(children: [
      SizedBox(height: 48, child: Row(children: [
        IconButton(icon: const Icon(Icons.chevron_left, size: 34, color: tinta), tooltip: tx('cerrar'), onPressed: () => _ajustesAbiertos(false)),
        Expanded(child: Text(tx('ajustes').toUpperCase(), style: grande(21).copyWith(letterSpacing: 2))),
        IconButton(icon: const Icon(Icons.share_outlined, size: 27, color: tinta), tooltip: tx('compartir'),
            onPressed: () => canal.invokeMethod('compartir', {'titulo': tx('compartir'), 'texto': '${tx('compartir.texto')} https://$pagina/#app'})),
        const SizedBox(width: 6),
      ])),
      Expanded(child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        _renglon(tx('idioma'), PopupMenuButton<String>(
          key: const Key('idioma'), color: placa, tooltip: tx('idioma'), initialValue: idioma ?? '', onSelected: _ponIdioma, position: PopupMenuPosition.under,
          itemBuilder: (_) => [for (final e in {'': tx('idioma.telefono'), ...idiomas}.entries) PopupMenuItem(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 17)))],
          child: SizedBox(height: 48, child: Row(mainAxisSize: MainAxisSize.min, children: [Text(idioma == null ? tx('idioma.telefono') : idiomas[idioma]!, style: const TextStyle(fontSize: 17)), const Icon(Icons.arrow_drop_down)])),
        )),
        Collar(tx('mis_filtros')),
        Margen(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Chico(tx('mis_filtros.explica')),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final f in filtrosTodos)
              Semantics(button: true, checked: filtros.contains(f), label: 'ND$f', excludeSemantics: true, child: InkWell(
                key: Key('tengo$f'), borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() { if (!filtros.remove(f)) filtros.add(f); filtros.sort(); _ponToma(toma); }),
                child: SizedBox(width: 56, child: Column(children: [
                  Cuadrito(f, 46, tengo: filtros.contains(f)),
                  const SizedBox(height: 4),
                  Text('ND$f', textScaler: TextScaler.noScaling, style: grande(19, filtros.contains(f) ? tinta : vecino)),
                ])),
              )),
          ]),
        ])),
        Collar(tx('calibracion')),
        _renglon(calibracion == 0 ? tx('calibracion.no') : tx('calibracion.si', {'x': conSigno(calibracion)}),
            calibracion == 0 ? Flexible(child: Text(tx('calibracion.como'), textAlign: TextAlign.right, style: const TextStyle(fontSize: 15, color: vecino)))
                : TextButton(onPressed: () => setState(() { calibracion = 0; _guardar(); }), child: Text(tx('calibracion.quitar'), style: const TextStyle(color: tinta, fontSize: 16, decoration: TextDecoration.underline)))),
        Collar(tx('version')),
        _renglon('Lumen Boss ${act['nombre'] ?? ''}\n$_estadoVersion', OutlinedButton(
            style: OutlinedButton.styleFrom(side: const BorderSide(color: tinta, width: 3), minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            onPressed: lista ? () => _estadoApp('instalar') : () => _revisar(aMano: true),
            child: Text(tx(lista ? 'version.instalar' : 'version.buscar').toUpperCase(), style: grande(21)))),
        if (act['puedeInstalar'] == false)
          Aviso(tx('version.permiso'), boton: tx('version.dar_permiso'), alTocar: () => canal.invokeMethod('pedirPermisoInstalar')),
        _renglon(tx('version.con_datos'), Switch(value: conDatos, activeTrackColor: tinta, onChanged: (x) => setState(() { conDatos = x; _guardar(); }))),
        Collar(tx('avanzado')),
        Seccion(tx('avanzado.camara'), child: _avanzadoCamara()),
        Seccion(tx('avanzado.actualizacion'), child: Dato({
          tx('avanzado.instalada'): '${act['nombre'] ?? '—'} (${act['codigo'] ?? '—'})',
          tx('avanzado.nueva'): act['codigoNuevo'] is int && act['codigoNuevo'] > 0 ? '${act['nombreNuevo']} (${act['codigoNuevo']})' : '—',
          tx('avanzado.estado'): '${act['estado'] ?? '—'}',
          'Wi-Fi': tx(act['wifi'] == true ? 'si' : 'no'),
          tx('avanzado.puede'): tx(act['puedeInstalar'] == true ? 'si' : 'no'),
          'Android (SDK)': '${act['sdk'] ?? '—'}',
          tx('avanzado.telefono'): '${act['telefono'] ?? '—'}',
        })),
        Seccion(tx('avanzado.bitacora'), child: Chico(act['bitacora'] is List && (act['bitacora'] as List).isNotEmpty ? (act['bitacora'] as List).reversed.join('\n') : '—')),
        Collar(tx('ayuda')),
        Margen(arriba: 2, child: Boton(tx('ayuda.paseo'), () { _ajustesAbiertos(false); _irAPaso(0); }, negro: true, icono: Icons.play_arrow)),
        const SizedBox(height: 8),
        Seccion(tx('ayuda.como'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 1; i <= _lugares.length; i++) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 26, child: Text('$i', style: grande(26))),
            Expanded(child: Text(tx('paseo.$i'), style: const TextStyle(fontSize: 16, height: 1.35))),
          ])),
          Text(tx('ayuda.presionar'), style: const TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w700)),
        ])),
        _renglon(tx('ayuda.pagina'), const Row(children: [Text(pagina, style: TextStyle(fontSize: 15, decoration: TextDecoration.underline)), SizedBox(width: 4), Icon(Icons.open_in_new, size: 18)]),
            alTocar: () => canal.invokeMethod('pagina', {'url': 'https://$pagina'})),
      ])),
    ]);
  }

  Widget _avanzadoCamara() {
    final c = cruda;
    String n(dynamic x, [int d = 2]) => x is num ? x.toStringAsFixed(d) : '—';
    return Dato({
      tx('avanzado.obturador'): c?['t'] is num ? '${(c!['t'] as num).toStringAsExponential(3)} s' : '—',
      'ISO': n(c?['iso'], 0),
      tx('par.apertura'): n(c?['n']),
      tx('avanzado.compensacion'): n(c?['comp']),
      tx('avanzado.zona'): n(c?['zona']),
      tx('avanzado.medida'): n(vivo?.evCamara),
      tx('calibracion'): n(calibracion),
      tx('avanzado.usada'): n(ev),
    });
  }
}
