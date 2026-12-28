// Las piezas de la pantalla. Diseño «Aro grabado»: aluminio claro con grabado negro.
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'nd.dart';
import 'textos.dart';

const alu = Color(0xFFD7D8D4), alu2 = Color(0xFFC2C3BF), tinta = Color(0xFF0E0E0D), indice = Color(0xFFC4261A);
const vecino = Color(0xFF4A4A47), placa = Color(0xFFF4F4F0), naranja = Color(0xFFB8560F);
const velo = Color(0x8C0E0E0D), vidrio = Color(0xD90E0E0D), puntoRojo = Color(0xFFFF5A4A);
const _linea = BorderSide(color: tinta, width: 2);

const letraRotulo = TextStyle(fontFamily: 'Atkinson', fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: tinta);
TextStyle grande(double t, [Color c = tinta]) =>
    TextStyle(fontFamily: 'Hombros', fontSize: t, height: 1, fontWeight: FontWeight.w800, letterSpacing: t * 0.02, color: c);

String decimal(double n) => ((n * 100).round() / 100).toString();
String conSigno(double x) => '${x >= 0 ? '+' : '−'}${x.abs().toStringAsFixed(1)}';
String nombreNd(int nd) => nd == 1 ? tx('filtro.sin') : 'ND$nd';

/// Al mantenerlo presionado, un globo dice qué es y qué hace.
class Ayuda extends StatelessWidget {
  final String clave; // ayuda.<clave>.titulo y ayuda.<clave>.texto
  final Widget child;
  const Ayuda(this.clave, {super.key, required this.child});
  @override
  Widget build(BuildContext context) => Tooltip(
      richMessage: TextSpan(children: [
        TextSpan(text: '${tx('ayuda.$clave.titulo')}\n', style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: tx('ayuda.$clave.texto')),
      ]),
      triggerMode: TooltipTriggerMode.longPress, showDuration: const Duration(seconds: 6),
      margin: const EdgeInsets.symmetric(horizontal: 14), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      textStyle: const TextStyle(fontFamily: 'Atkinson', color: Colors.white, fontSize: 16, height: 1.3),
      decoration: BoxDecoration(color: vidrio, borderRadius: BorderRadius.circular(12)),
      child: child);
}

/// Título de grupo: una franja de aluminio oscuro entre dos rayas.
class Collar extends StatelessWidget {
  final String texto;
  const Collar(this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      width: double.infinity, decoration: const BoxDecoration(color: alu2, border: Border(top: _linea, bottom: _linea)),
      child: Semantics(header: true, child: Text(texto.toUpperCase(), style: letraRotulo.copyWith(fontSize: 15))));
}

/// Con aire a los lados: casi todo, menos los collares y la cámara.
class Margen extends StatelessWidget {
  final Widget child;
  final double arriba;
  const Margen({super.key, required this.child, this.arriba = 10});
  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.fromLTRB(14, arriba, 14, 0), child: child);
}

class Chico extends StatelessWidget {
  final String texto;
  const Chico(this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Text(texto, style: const TextStyle(fontSize: 16, color: vecino, height: 1.35));
}

class Aviso extends StatelessWidget {
  final String texto;
  final String? boton;
  final VoidCallback? alTocar;
  const Aviso(this.texto, {super.key, this.boton, this.alTocar});
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 0), padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: const BoxDecoration(color: placa, border: Border(left: BorderSide(color: indice, width: 8))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(texto, style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w700)),
        if (boton != null) Boton(boton!, alTocar!),
      ]));
}

class Boton extends StatelessWidget {
  final String texto;
  final VoidCallback alTocar;
  final bool negro;
  final IconData? icono;
  const Boton(this.texto, this.alTocar, {super.key, this.negro = false, this.icono});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: OutlinedButton(
          onPressed: alTocar,
          style: OutlinedButton.styleFrom(backgroundColor: negro ? tinta : Colors.transparent, foregroundColor: negro ? Colors.white : tinta,
              minimumSize: const Size.fromHeight(54), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), side: const BorderSide(color: tinta, width: 3),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
            if (icono != null) ...[Icon(icono, size: 28), const SizedBox(width: 8)],
            Flexible(child: Text(texto.toUpperCase(), textAlign: TextAlign.center, style: grande(23, negro ? Colors.white : tinta))),
          ])));
}

/// Opciones en fichas que pasan al siguiente renglón si no caben.
class Fichas<T> extends StatelessWidget {
  final T valor;
  final Map<T, String> opciones;
  final ValueChanged<T> alCambiar;
  const Fichas({super.key, required this.valor, required this.opciones, required this.alCambiar});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in opciones.entries)
          Semantics(button: true, selected: e.key == valor, child: Material(
            color: e.key == valor ? tinta : alu,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: _linea),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: () => alCambiar(e.key), child: Container(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 54), padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(widthFactor: 1, heightFactor: 1, child: Text(e.value,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: e.key == valor ? Colors.white : tinta))),
            )),
          )),
      ]);
}

/// Renglón que se despliega ahí mismo.
class Seccion extends StatelessWidget {
  final String titulo;
  final Widget child;
  const Seccion(this.titulo, {super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFA9AAA6)))),
      child: ExpansionTile(
        shape: const Border(), collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14), childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch, iconColor: tinta, collapsedIconColor: tinta,
        title: Text(titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: tinta)),
        children: [child],
      ));
}

/// Renglones «nombre: valor».
class Dato extends StatelessWidget {
  final Map<String, String> datos;
  const Dato(this.datos, {super.key});
  @override
  Widget build(BuildContext context) => Column(children: [
        for (final e in datos.entries)
          Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 5, child: Text(e.key, style: const TextStyle(fontSize: 15, color: vecino))),
            const SizedBox(width: 8),
            Expanded(flex: 6, child: Text(e.value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          ])),
      ]);
}

// ---------- encima de la cámara ----------

class Pastilla extends StatelessWidget {
  final String texto;
  final bool punto;
  const Pastilla(this.texto, {super.key, this.punto = false});
  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, child: Container(
      height: 32, padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: velo, borderRadius: BorderRadius.circular(16)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (punto) const Padding(padding: EdgeInsets.only(right: 7), child: Icon(Icons.circle, size: 9, color: puntoRojo)),
        Text(texto, textScaler: TextScaler.noScaling, style: const TextStyle(color: Colors.white, fontSize: 15, letterSpacing: 0.6,
            fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
      ])));
}

/// Botón redondo y translúcido, con icono y sin palabra; su nombre sale al mantenerlo presionado y en el lector de pantalla.
class Redondo extends StatelessWidget {
  final IconData icono;
  final String ayuda;
  final VoidCallback alTocar;
  final double lado;
  const Redondo(this.icono, this.ayuda, this.alTocar, {super.key, this.lado = 56});
  @override
  Widget build(BuildContext context) => Ayuda(ayuda, child: Semantics(button: true, label: tx('ayuda.$ayuda.titulo'), child: Material(
      color: velo, shape: const CircleBorder(), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: alTocar, child: SizedBox.square(dimension: lado, child: Icon(icono, color: Colors.white, size: lado * 0.54))))));
}

/// El botón que fija la medida, como el disparador de una cámara.
class Disparador extends StatelessWidget {
  final bool cerrado;
  final VoidCallback alTocar;
  const Disparador({super.key, required this.cerrado, required this.alTocar});
  @override
  Widget build(BuildContext context) => Ayuda(cerrado ? 'soltar' : 'fijar', child: Semantics(
      button: true, label: tx('ayuda.${cerrado ? 'soltar' : 'fijar'}.titulo'),
      child: GestureDetector(onTap: alTocar, child: Container(
        width: 76, height: 76, padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4),
            boxShadow: const [BoxShadow(color: Color(0x33000000), spreadRadius: 1)]),
        child: DecoratedBox(decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
            child: Icon(cerrado ? Icons.lock : Icons.lock_open, size: 34, color: tinta)),
      ))));
}

class Mira extends StatelessWidget {
  const Mira({super.key});
  @override
  Widget build(BuildContext context) => Container(
      width: 64, height: 64,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0x99000000))),
      child: Container(
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
          child: const Icon(Icons.add, color: Colors.white, size: 30, shadows: [Shadow(color: Color(0x99000000), blurRadius: 2)])));
}

/// Cuatro esquinas blancas: la medida está fija.
class Esquinas extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    for (final (color, ancho) in [(const Color(0x99000000), 7.0), (Colors.white, 4.0)]) {
      final p = Paint()..color = color..strokeWidth = ancho..style = PaintingStyle.stroke;
      for (final (x, y, dx, dy) in [(0.0, 0.0, 26.0, 26.0), (s.width, 0.0, -26.0, 26.0), (0.0, s.height, 26.0, -26.0), (s.width, s.height, -26.0, -26.0)]) {
        c.drawPath(Path()..moveTo(x + dx, y)..lineTo(x, y)..lineTo(x, y + dy), p);
      }
    }
  }
  @override
  bool shouldRepaint(Esquinas o) => false;
}

// ---------- la respuesta ----------

class Triangulo extends StatelessWidget {
  final double ancho;
  const Triangulo({super.key, this.ancho = 16});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(ancho, ancho * 0.65), painter: _Marca());
}

class _Marca extends CustomPainter {
  @override
  void paint(Canvas c, Size s) =>
      c.drawPath(Path()..moveTo(0, 0)..lineTo(s.width, 0)..lineTo(s.width / 2, s.height)..close(), Paint()..color = indice);
  @override
  bool shouldRepaint(_Marca o) => false;
}

/// Cine, nítido o a mano: qué se busca.
class RenglonMeta extends StatelessWidget {
  final int elegida; // 0 cine, 1 nítido, 2 a mano
  final ValueChanged<int> alCambiar;
  const RenglonMeta({super.key, required this.elegida, required this.alCambiar});
  @override
  Widget build(BuildContext context) => Container(
      height: 50, decoration: const BoxDecoration(color: alu2, border: Border(top: _linea)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(width: 58, color: tinta, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 3),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(tx('meta'), textScaler: TextScaler.noScaling, style: letraRotulo.copyWith(color: Colors.white)))),
        for (final (i, c) in const ['cine', 'nitido', 'mano'].indexed)
          Expanded(child: Ayuda('meta_$c', child: Semantics(button: true, selected: i == elegida, child: InkWell(
            key: Key('meta_$c'), onTap: () => alCambiar(i),
            child: Container(
              decoration: BoxDecoration(color: i == elegida ? alu : null, border: const Border(left: _linea)),
              child: Stack(alignment: Alignment.topCenter, children: [
                if (i == elegida) const Triangulo(),
                Positioned.fill(top: 8, left: 3, right: 3, child: FittedBox(fit: BoxFit.scaleDown, child: Column(children: [
                  Text(tx('meta.$c'), textScaler: TextScaler.noScaling, style: grande(23, i == elegida ? tinta : vecino)),
                  Text(tx('meta.$c.nota'), textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w700, color: i == elegida ? tinta : vecino)),
                ]))),
              ]),
            ),
          )))),
      ]));
}

/// El rótulo de un parámetro con su candado. Negro = cerrado; hueco y gris = lo fija el dron.
class Candado extends StatelessWidget {
  final Par par;
  final bool cerrado, delDron;
  final VoidCallback? alTocar;
  const Candado(this.par, {super.key, required this.cerrado, this.delDron = false, this.alTocar});
  @override
  Widget build(BuildContext context) {
    final color = delDron ? vecino : cerrado ? Colors.white : tinta;
    return Ayuda(delDron ? 'apertura_fija' : par.name, child: Semantics(
      button: !delDron, toggled: cerrado,
      label: '${tx('par.${par.name}')}, ${tx(delDron ? 'candado.dron' : cerrado ? 'candado.cerrado' : 'candado.abierto')}', excludeSemantics: true,
      child: InkWell(onTap: alTocar, child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: Container(
        height: 26, padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(color: cerrado && !delDron ? tinta : null, borderRadius: BorderRadius.circular(5), border: delDron ? Border.all(color: vecino, width: 2) : null),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(tx('par.${par.name}').toUpperCase(), textScaler: TextScaler.noScaling, style: letraRotulo.copyWith(color: color)),
          const SizedBox(width: 5),
          Icon(cerrado || delDron ? Icons.lock : Icons.lock_open, size: 18, color: color),
        ]),
      )))),
    ));
  }
}

class Cuadrito extends StatelessWidget {
  final int nd;
  final double lado;
  final bool tengo;
  const Cuadrito(this.nd, this.lado, {super.key, this.tengo = true});

  static Color centro(int nd) => switch (nd) {
        1 => Colors.transparent, 4 => const Color(0xFFC9CAC6), 8 => const Color(0xFFB4B5B0), 16 => const Color(0xFF8A8B87),
        32 => const Color(0xFF5A5A57), 64 => const Color(0xFF262624), 128 => const Color(0xFF161615), _ => tinta };

  @override
  Widget build(BuildContext context) => tengo
      ? Container(width: lado, height: lado, decoration: BoxDecoration(color: centro(nd), borderRadius: BorderRadius.circular(lado * 0.26),
          border: Border.all(color: naranja, width: lado * 0.092)))
      : CustomPaint(size: Size.square(lado), painter: _Punteado());
}

class _Punteado extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = vecino..style = PaintingStyle.stroke..strokeWidth = 3;
    final camino = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & s).deflate(1.5), Radius.circular(s.width * 0.26)));
    for (final m in camino.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) { c.drawPath(m.extractPath(d, d + 5.5), p); }
    }
  }
  @override
  bool shouldRepaint(_Punteado o) => false;
}

/// Los filtros de la persona, de claro a oscuro. El que toca crece; el triángulo dice dónde cayó la luz.
/// Si no caben, la fila corre a los lados y el elegido queda al centro.
class FilaFiltros extends StatefulWidget {
  final List<int> filtros;
  final int elegido; // 0 = todavía no se mide
  final double pasos; // pasos de luz que habría que quitar
  final ValueChanged<int> alTocar;
  const FilaFiltros({super.key, required this.filtros, required this.elegido, required this.pasos, required this.alTocar});
  @override
  State<FilaFiltros> createState() => _FilaFiltros();
}

class _FilaFiltros extends State<FilaFiltros> {
  final _corre = ScrollController();
  int? _centrado;

  @override
  void dispose() { _corre.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => SizedBox(height: 134, child: LayoutBuilder(builder: (context, c) {
        final lista = <int>[1, ...widget.filtros]..sort();
        final n = lista.length, i = lista.indexOf(widget.elegido);
        final celda = n < 2 ? 66.0 : ((c.maxWidth - 100) / (n - 1)).clamp(54.0, 80.0).toDouble();
        final total = celda * (n - 1) + 100, corre = total > c.maxWidth + 0.5;
        final orilla = corre ? 0.0 : (c.maxWidth - total) / 2;
        // el elegido ocupa 100 y los demás una celda
        double x(int k) => orilla + (i < 0 ? (k + 0.5) * (total / n) : k * celda + (k > i ? 100 - celda / 2 : k == i ? 50 : celda / 2));
        var marca = x(0);
        for (var k = 0; k < n - 1; k++) {
          final a = log2(lista[k]), b = log2(lista[k + 1]);
          if (widget.pasos >= a) marca = x(k) + (x(k + 1) - x(k)) * ((widget.pasos - a) / (b - a)).clamp(0.0, 1.0);
        }
        if (corre && i >= 0 && _centrado != widget.elegido) {
          _centrado = widget.elegido;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_corre.hasClients) {
              _corre.animateTo((x(i) - c.maxWidth / 2).clamp(0.0, _corre.position.maxScrollExtent), duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
            }
          });
        }
        final fila = SizedBox(width: math.max(total, c.maxWidth), height: 134, child: Stack(children: [
          for (var k = 0; k < n; k++) () {
            final si = k == i, ancho = si ? 100.0 : celda;
            return Positioned(left: x(k) - ancho / 2, width: ancho, top: 0, bottom: 0, child: Semantics(
              button: true, selected: si, label: nombreNd(lista[k]), excludeSemantics: true,
              child: GestureDetector(key: Key('filtro${lista[k]}'), behavior: HitTestBehavior.opaque, onTap: () => widget.alTocar(lista[k]),
                child: Column(children: [
                  SizedBox(height: si ? 13 : 27),
                  Cuadrito(lista[k], si ? 80 : math.min(52, celda - 10)),
                  SizedBox(height: si ? 3 : 8),
                  SizedBox(height: si ? 36 : 20, width: ancho, child: FittedBox(fit: BoxFit.scaleDown, child: Text(nombreNd(lista[k]).toUpperCase(),
                      textScaler: TextScaler.noScaling, style: grande(si ? 38 : 20, si ? tinta : vecino)))),
                ])),
            ));
          }(),
          if (i >= 0) Positioned(left: marca - 10, top: 0, child: const IgnorePointer(child: Triangulo(ancho: 20))),
        ]));
        if (!corre) return fila;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent], stops: [0, 0.1, 0.9, 1]).createShader(r),
          child: SingleChildScrollView(controller: _corre, scrollDirection: Axis.horizontal, child: fila));
      }));
}

/// Un parámetro: su candado y su escala.
class RenglonPar extends StatelessWidget {
  final Widget candado, escala;
  const RenglonPar({super.key, required this.candado, required this.escala});
  static const alto = 64.0, anchoRotulo = 140.0;
  @override
  Widget build(BuildContext context) => Container(
      height: alto, decoration: const BoxDecoration(border: Border(bottom: _linea)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(width: anchoRotulo, padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: const BoxDecoration(color: alu2, border: Border(right: _linea)), child: candado),
        Expanded(child: escala),
      ]));
}

/// Valores que se deslizan a los lados bajo la marca roja; tocar una orilla mueve uno.
class Escala extends StatefulWidget {
  final String rotulo;
  final List<String> valores;
  final int indice;
  final ValueChanged<int> alMover;
  const Escala({super.key, required this.rotulo, required this.valores, required this.indice, required this.alMover});
  @override
  State<Escala> createState() => _Escala();
}

class _Escala extends State<Escala> {
  double _dx = 0;

  void _ve(int i) {
    if (i < 0 || i >= widget.valores.length || i == widget.indice) return;
    HapticFeedback.selectionClick();
    widget.alMover(i);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.valores, i = widget.indice;
    return Semantics(
      slider: true, label: widget.rotulo, value: v[i], excludeSemantics: true,
      increasedValue: i + 1 < v.length ? v[i + 1] : null, decreasedValue: i > 0 ? v[i - 1] : null,
      onIncrease: i + 1 < v.length ? () => _ve(i + 1) : null, onDecrease: i > 0 ? () => _ve(i - 1) : null,
      child: LayoutBuilder(builder: (_, c) {
        final paso = c.maxWidth * 0.41;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) {
            setState(() => _dx += d.delta.dx);
            var k = i;
            while (_dx > paso / 2 && k > 0) { k--; _dx -= paso; }
            while (_dx < -paso / 2 && k < v.length - 1) { k++; _dx += paso; }
            _dx = _dx.clamp(-paso / 2, paso / 2);
            _ve(k);
          },
          onHorizontalDragEnd: (_) => setState(() => _dx = 0),
          onHorizontalDragCancel: () => setState(() => _dx = 0),
          onTapUp: (d) => d.localPosition.dx < c.maxWidth * 0.27 ? _ve(i - 1) : d.localPosition.dx > c.maxWidth * 0.73 ? _ve(i + 1) : null,
          child: Container(
            clipBehavior: Clip.hardEdge,
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [alu2, alu, alu, alu2], stops: [0, 0.22, 0.78, 1])),
            child: Stack(alignment: Alignment.topCenter, children: [
              for (var k = math.max(0, i - 2); k <= math.min(v.length - 1, i + 2); k++)
                Positioned(left: c.maxWidth / 2 + (k - i) * paso + _dx - 65, width: 130, top: 6, bottom: 0, child: Center(child: FittedBox(fit: BoxFit.scaleDown,
                    child: Text(v[k], key: k == i ? const Key('valor') : null, textScaler: TextScaler.noScaling, style: grande(k == i ? 48 : 23, k == i ? tinta : vecino))))),
              const Triangulo(ancho: 14),
            ]),
          ),
        );
      }),
    );
  }
}

/// La apertura que el dron no deja mover: renglón rayado.
class ValorFijo extends StatelessWidget {
  final String valor, nota;
  const ValorFijo(this.valor, this.nota, {super.key});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Rayado(), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Row(children: [
        Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(valor, textScaler: TextScaler.noScaling, style: grande(48)))),
        const SizedBox(width: 6),
        SizedBox(width: 62, child: FittedBox(fit: BoxFit.scaleDown, child: Text(nota, textAlign: TextAlign.right, textScaler: TextScaler.noScaling,
            style: const TextStyle(fontSize: 14, height: 1.1, fontWeight: FontWeight.w700)))),
      ])));
}

class _Rayado extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.clipRect(Offset.zero & s);
    final p = Paint()..color = alu2..strokeWidth = 6;
    for (var x = -s.height; x < s.width; x += 17) { c.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p); }
  }
  @override
  bool shouldRepaint(_Rayado o) => false;
}

// ---------- el paseo ----------

/// Un globo por paso que señala cada cosa en la pantalla. [donde]: el lugar señalado, en coordenadas de la pantalla.
class Paseo extends StatelessWidget {
  final int paso, total;
  final Rect donde;
  final VoidCallback alSeguir, alSaltar;
  const Paseo({super.key, required this.paso, required this.total, required this.donde, required this.alSeguir, required this.alSaltar});
  @override
  Widget build(BuildContext context) {
    final s = MediaQuery.of(context).size, p = MediaQuery.of(context).padding;
    final ancho = math.min(300.0, s.width - 24), r = donde.inflate(3);
    final arriba = r.top - p.top > s.height - p.bottom - r.bottom; // donde haya más lugar
    final izq = (r.center.dx - ancho / 2).clamp(12.0, s.width - ancho - 12).toDouble();
    return Semantics(scopesRoute: true, explicitChildNodes: true, child: Stack(children: [
      const Positioned.fill(child: ModalBarrier(dismissible: false, color: Color(0x330E0E0D))),
      Positioned.fromRect(rect: r, child: IgnorePointer(child: Container(padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(11), border: Border.all(color: tinta, width: 2)),
          child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white, width: 3)))))),
      Positioned(
        left: izq, width: ancho, top: arriba ? null : r.bottom + 12, bottom: arriba ? s.height - r.top + 12 : null,
        child: ClipRRect(borderRadius: BorderRadius.circular(14), child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
          child: Container(width: ancho, color: vidrio, padding: const EdgeInsets.fromLTRB(14, 12, 12, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(tx('paseo.cual', {'n': paso + 1, 'total': total}), style: letraRotulo.copyWith(color: Colors.white)),
            const SizedBox(height: 4),
            Text(tx('paseo.${paso + 1}'), style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.3)),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
              TextButton(onPressed: alSaltar, style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(48, 48), padding: EdgeInsets.zero),
                  child: Text(tx('paseo.saltar'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              FilledButton(onPressed: alSeguir, style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: tinta, minimumSize: const Size(90, 48)),
                  child: Text(tx(paso + 1 == total ? 'listo' : 'paseo.siguiente').toUpperCase(), style: grande(22))),
            ])),
          ])),
        )),
      ),
    ]));
  }
}

// ---------- dron ----------

/// Todos los drones por serie; al tocar uno, regresa su clave.
class ListaDrones extends StatelessWidget {
  final String actual;
  const ListaDrones(this.actual, {super.key});
  @override
  Widget build(BuildContext context) {
    final series = <String, List<Dron>>{};
    for (final d in drones.values) { (series[d.serie] ??= []).add(d); }
    return Scaffold(
      appBar: AppBar(backgroundColor: alu, surfaceTintColor: alu, foregroundColor: tinta, title: Text(tx('dron.cual').toUpperCase(), style: grande(24))),
      body: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        for (final s in series.entries) ...[
          Collar(datoDron(s.key)),
          Margen(child: Fichas<String>(valor: actual, opciones: {for (final d in s.value) d.clave: d.nombre}, alCambiar: (v) => Navigator.of(context).pop(v))),
        ],
      ]),
    );
  }
}

/// Todo lo que DJI publica de cómo graba un dron.
class FichaDron extends StatelessWidget {
  final Dron dron;
  const FichaDron(this.dron, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final c in dron.camaras) ...[
          Padding(padding: const EdgeInsets.only(top: 10, bottom: 4), child: Text((dron.camaras.length > 1 ? datoDron(c.nombre) : tx('camara')).toUpperCase(), style: letraRotulo)),
          Dato({
            tx('ficha.sensor'): c.sensor,
            if (c.mm != null) tx('ficha.lente'): '${c.mm} mm',
            tx('par.apertura'): c.aperturas.length > 1 ? 'f/${decimal(c.aperturas.first)} – f/${decimal(c.aperturas.last)}' : 'f/${decimal(c.aperturas.first)}',
            tx('par.obturador'): c.rapido == null ? tx('ficha.sin_obturador') : '${c.lento} – 1/${c.rapido} s',
            for (final p in c.perfiles)
              'ISO ${datoDron(p.nombre)}': '${p.isoMin} – ${p.isoMax}${p.isoMaxLenta != p.isoMax ? ' (${tx('ficha.lenta')}: ${p.isoMaxLenta})' : ''}',
            if (c.mbps != null) tx('ficha.datos'): '≤ ${c.mbps} Mb/s',
          }),
          const SizedBox(height: 6),
          Dato({for (final m in c.modos) '${datoDron(m.nombre)}${m.px.isEmpty ? '' : '\n${m.px}'}':
              '${m.fps.where((f) => !m.lenta.contains(f)).join(', ')}${m.lenta.isEmpty ? '' : '\n${tx('ficha.lenta')}: ${m.lenta.join(', ')}'}'}),
        ],
        const SizedBox(height: 8),
        if (dron.juegoOficial != null) Chico(tx('ficha.juego', {'filtros': dron.juegoOficial!.map((f) => 'ND$f').join(', ')})),
        if (dron.nota != null) Chico(datoDron(dron.nota!)),
        Chico(tx('ficha.fuente', {'fuente': dron.fuente.replaceFirst('https://', '')})),
      ]);
}

/// Cuánto va a pesar el video con esa resolución y esos cuadros.
class Peso extends StatelessWidget {
  final Toma toma;
  const Peso(this.toma, {super.key});
  @override
  Widget build(BuildContext context) {
    final t = toma.tasa;
    if (t == null) return Chico(tx('peso.no_hay'));
    String gb(double mbps) { final g = mbps * 60 / 8000; return g < 1 ? g.toStringAsFixed(2) : g.toStringAsFixed(1); }
    int minutos(double mbps) => (128000 * 8 / mbps / 60 / 5).round() * 5;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tx('peso.gb', {'a': gb(t.$1), 'b': gb(t.$2)}), key: const Key('peso'), style: grande(26)),
      const SizedBox(height: 4),
      Chico(tx('peso.detalle', {'a': (t.$1 / 8).round(), 'b': (t.$2 / 8).round(), 'c': minutos(t.$2), 'd': minutos(t.$1)})),
    ]);
  }
}

// ---------- escribir a mano y movimiento ----------

class Campo extends StatelessWidget {
  final String rotulo, pista;
  final TextEditingController control;
  const Campo(this.rotulo, this.control, this.pista, {super.key});
  @override
  Widget build(BuildContext context) => TextField(
      controller: control, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      decoration: InputDecoration(labelText: rotulo, hintText: pista, filled: true, fillColor: placa,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: _linea),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: _linea)));
}

class SelectorNd extends StatelessWidget {
  final int valor;
  final ValueChanged<int> alCambiar;
  const SelectorNd({super.key, required this.valor, required this.alCambiar});
  @override
  Widget build(BuildContext context) => DropdownButton<int>(
      value: valor, isExpanded: true, dropdownColor: placa,
      style: const TextStyle(fontFamily: 'Atkinson', fontSize: 17, color: tinta, fontWeight: FontWeight.w700),
      items: [for (final f in [1, ...filtrosTodos]) DropdownMenuItem(value: f, child: Text(f == 1 ? tx('puesto.no') : tx('puesto.si', {'nd': f})))],
      onChanged: (v) { if (v != null) alCambiar(v); });
}

class DeslizadorLibre extends StatelessWidget {
  final String rotulo, texto;
  final double valor, min, max;
  final ValueChanged<double> alCambiar;
  final bool log;
  const DeslizadorLibre(this.rotulo, this.texto, this.valor, this.min, this.max, this.alCambiar, {super.key, this.log = false});
  @override
  Widget build(BuildContext context) {
    double a(double v) => log ? math.log(v) : v;
    double de(double v) => log ? math.exp(v) : v;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
        Expanded(child: Text(rotulo, style: const TextStyle(fontSize: 15, color: vecino))),
        Text(texto, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ])),
      Slider(value: a(valor), min: a(min), max: a(max), semanticFormatterCallback: (_) => '$rotulo $texto',
          onChanged: (v) => alCambiar(de(v).clamp(min, max).roundToDouble())),
    ]);
  }
}

/// Una franja animada: rayas fijas en el suelo que cruzan el cuadro al ritmo de los cuadros del video,
/// cada una estirada lo que se barre mientras el obturador está abierto.
class Franja extends StatefulWidget {
  final double avance; // fracción del ancho que la imagen se mueve entre un cuadro y el siguiente
  final double barrido; // fracción del ancho que se barre durante el obturador
  final int fps;
  const Franja({super.key, required this.avance, required this.barrido, required this.fps});
  @override
  State<Franja> createState() => _Franja();
}

class _Franja extends State<Franja> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _cuadro = ValueNotifier<int>(0);
  @override
  void initState() {
    super.initState();
    _ticker = createTicker((t) => _cuadro.value = (t.inMicroseconds * widget.fps / 1e6).floor())..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _cuadro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(height: 64, child: CustomPaint(painter: _Pintor(_cuadro, widget.avance, widget.barrido), size: Size.infinite)));
}

class _Pintor extends CustomPainter {
  final ValueNotifier<int> cuadro;
  final double avance, barrido;
  _Pintor(this.cuadro, this.avance, this.barrido) : super(repaint: cuadro);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2B2A26));
    const separacion = 0.23, grosor = 0.012; // en fracciones del ancho
    final desplazado = (cuadro.value * avance) % separacion;
    final largo = grosor + barrido;
    // la misma luz repartida en más ancho: una raya barrida se ve más tenue
    final pintura = Paint()..color = Color.fromRGBO(244, 241, 234, (grosor / largo).clamp(0.12, 1.0));
    for (var x = -separacion * 2 + desplazado; x < 1 + largo; x += separacion) {
      canvas.drawRect(Rect.fromLTWH((x - largo) * size.width, 8, largo * size.width, size.height - 16), pintura);
    }
  }

  @override
  bool shouldRepaint(_Pintor o) => o.avance != avance || o.barrido != barrido;
}
