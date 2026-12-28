// Los drones DJI y sus modos de grabación: la única lista. De aquí salen drones.js (página) y movil/lib/drones.dart (app).
//
//   node tools/drones.mjs            -> escribe los dos archivos
//   node tools/drones.mjs --revisar  -> solo dice si están al día (sale con error si no)
//
// Todo se leyó en las páginas de DJI (campo `fuente`) el 2026-12-26. Lo que DJI no publica no se inventa:
// va null o se dice en `nota`. Si DJI no da el obturador de video, se supone 1/8000 y la ficha lo avisa.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const TRES = [24, 25, 30], SEIS = [24, 25, 30, 48, 50, 60], CINCO = [24, 25, 30, 48, 50];
const m = (nombre, px, fps, lenta = []) => ({ nombre, px, fps: [...fps, ...lenta], lenta });
const p = (nombre, isoMin, isoMax, isoMaxLenta = isoMax) => ({ nombre, isoMin, isoMax, isoMaxLenta });
const VARIABLE = n => [n, ...[2.8, 4, 5.6, 8, 11].filter(x => x > n)];
// cámara: aperturas (más de una = se puede escoger), campo en grados, mm equivalentes, obt = [más lento, más rápido] en 1/x (null = DJI no lo publica)
const c = (nombre, sensor, mm, campo, aperturas, mbps, obt, perfiles, modos) => ({ nombre, sensor, mm, campo, aperturas, mbps, obt, perfiles, modos });

const VERT27 = ['2.7K vertical', '1512×2688'], VERTFHD = ['FHD vertical', '1080×1920'];
const K4 = ['4K', '3840×2160'], FHD = ['FHD', '1920×1080'];
const s = n => `${n} s`;
const esp = x => `https://www.dji.com/${x}/specs`, sop = x => `https://www.dji.com/support/product/${x}`;

const M3PERFIL = [p('Normal', 100, 6400), p('D-Log', 400, 1600), p('D-Log M', 100, 1600), p('HLG', 100, 1600)];
const M3MODOS = [m('5.1K', '5120×2700', CINCO), m('4K DCI', '4096×2160', SEIS, [120]), m(...K4, SEIS, [120]), m(...FHD, SEIS, [120, 200])];
const M4 = (dl) => [p('Normal', 100, 12800, 6400), p('D-Log', 400, dl, 3200), p('D-Log M', 100, dl, 3200), p('HLG', 100, dl, 3200)];
const N = (max) => [p('Normal', 100, max)];
const MP = [m('4K DCI', '4096×2160', [24]), m(...K4, TRES), m('2.7K', '2720×1530', TRES), m(...FHD, [24, 25, 30, 48, 50, 60, 96]), m('HD', '1280×720', [...SEIS, 120])];
const P4 = (dci) => [m('4K DCI', '4096×2160', dci), m(...K4, SEIS), m('2.7K', '2720×1530', SEIS), m(...FHD, [...SEIS, 120]), m('HD', '1280×720', [...SEIS, 120])];
const FIJO = 'DJI dice que en este dron no se cambia el filtro del lente: un ND sería de otra marca.';

export const drones = [
  // ---- Mini ----
  { clave: 'mini5pro', nombre: 'Mini 5 Pro', serie: 'Mini', fuente: esp('mini-5-pro'), camaras: [
    c('Principal', '1"', 24, 84, [1.8], 130, null, [p('Normal', 100, 12800, 6400), p('D-Log M', 100, 3200), p('HLG', 100, 3200)],
      [m(...K4, SEIS, [120]), m(...FHD, SEIS, [120, 240])])] },
  { clave: 'mini4pro', nombre: 'Mini 4 Pro', serie: 'Mini', juego: [16, 64, 256], fuente: esp('mini-4-pro'), nota: 'En modo Noche el ISO va de 800 a 12800.', camaras: [
    c('Principal', '1/1.3"', 24, 82.1, [1.7], 150, null, [p('Normal', 100, 6400), p('D-Log M', 100, 1600), p('HLG', 100, 1600)],
      [m(...K4, SEIS, [100]), m(...FHD, SEIS, [100, 200])])] },
  { clave: 'mini4k', nombre: 'Mini 4K', serie: 'Mini', fuente: 'https://store.dji.com/product/dji-mini-4k', camaras: [
    c('Principal', '1/2.3"', null, null, [2.8], 100, [s(4), 8000], N(3200), [m(...K4, TRES), m('2.7K', '2720×1530', SEIS), m(...FHD, SEIS)])] },
  { clave: 'mini3pro', nombre: 'Mini 3 Pro', serie: 'Mini', juego: [16, 64, 256], fuente: sop('mini-3-pro'), nota: 'También graba en D-Cinelike; DJI no da un ISO aparte para ese modo.', camaras: [
    c('Principal', '1/1.3"', 24, 82.1, [1.7], 150, [s(2), 8000], N(6400), [m(...K4, SEIS), m('2.7K', '2688×1512', SEIS), m(...FHD, SEIS, [120])])] },
  { clave: 'mini3', nombre: 'Mini 3', serie: 'Mini', fuente: esp('mini-3'), camaras: [
    c('Principal', '1/1.3"', 24, 82.1, [1.7], 100, [s(2), 8000], N(3200), [m(...K4, TRES), m('2.7K', '2688×1512', SEIS), m(...FHD, SEIS)])] },
  { clave: 'mini2', nombre: 'Mini 2', serie: 'Mini', fuente: sop('mini-2'), nota: FIJO, camaras: [
    c('Principal', '1/2.3"', 24, 83, [2.8], 100, [s(4), 8000], N(3200), [m(...K4, TRES), m('2.7K', '2720×1530', SEIS), m(...FHD, SEIS)])] },
  { clave: 'mini2se', nombre: 'Mini 2 SE', serie: 'Mini', fuente: esp('mini-2-se'), camaras: [
    c('Principal', '1/2.3"', 24, 83, [2.8], 40, [s(4), 8000], N(3200), [m('2.7K', '2720×1530', TRES), m(...FHD, SEIS)])] },
  { clave: 'minise', nombre: 'Mini SE', serie: 'Mini', fuente: sop('mini-se'), nota: FIJO, camaras: [
    c('Principal', '1/2.3"', 24, 83, [2.8], 40, [s(4), 8000], N(3200), [m('2.7K', '2720×1530', TRES), m(...FHD, SEIS)])] },
  { clave: 'mavicmini', nombre: 'Mavic Mini', serie: 'Mini', fuente: sop('mavic-mini'), camaras: [
    c('Principal', '1/2.3"', 24, 83, [2.8], 40, [s(4), 8000], N(3200), [m('2.7K', '2720×1530', TRES), m(...FHD, SEIS)])] },
  // ---- Mavic ----
  { clave: 'mavic4pro', nombre: 'Mavic 4 Pro', serie: 'Mavic', fuente: esp('mavic-4-pro'), nota: 'La versión Creator de 512 GB graba además en ALL-I, hasta 1200 Mb/s.', camaras: [
    c('Principal 28 mm', '4/3', 28, 72, VARIABLE(2), 180, null, M4(6400),
      [m('6K', '6016×3384', SEIS), m('4K DCI', '4096×2160', SEIS, [120]), m(...K4, SEIS, [120]), m(...FHD, SEIS), m('4K vertical', '2160×3840', SEIS)]),
    c('Tele 70 mm', '1/1.3"', 70, 35, [2.8], 180, null, M4(3200), [m(...K4, SEIS, [120]), m(...FHD, SEIS), m(...VERT27, SEIS)]),
    c('Tele 168 mm', '1/1.5"', 168, 15, [2.8], 180, null, M4(3200), [m(...K4, SEIS, [100]), m(...FHD, SEIS), m(...VERT27, SEIS)])] },
  { clave: 'mavic3pro', nombre: 'Mavic 3 Pro', serie: 'Mavic', fuente: esp('mavic-3-pro'), nota: 'En modo Noche el ISO va de 800 a 12800. La versión Cine graba además en ProRes.', camaras: [
    c('Principal 24 mm', '4/3', 24, 84, VARIABLE(2.8), 200, [s(8), 8000], M3PERFIL, M3MODOS),
    c('Tele 70 mm', '1/1.3"', 70, 35, [2.8], 160, [s(2), 8000], [p('Normal', 100, 6400), p('D-Log M', 100, 1600), p('HLG', 100, 1600)], [m(...K4, SEIS), m(...FHD, SEIS)]),
    c('Tele 166 mm', '1/2"', 166, 15, [3.4], 160, [s(2), 8000], [p('Normal', 100, 6400), p('D-Log M', 100, 1600), p('HLG', 100, 1600)], [m(...K4, [24, 25, 30, 50, 60]), m(...FHD, [24, 25, 30, 50, 60])])] },
  { clave: 'mavic3', nombre: 'Mavic 3', serie: 'Mavic', fuente: sop('mavic-3'), nota: 'DJI solo publica el ISO de video en general. El de D-Log se tomó del Mavic 3 Classic. La versión Cine graba además en ProRes.', camaras: [
    c('Principal 24 mm', '4/3', 24, 84, VARIABLE(2.8), 200, [s(8), 8000], [p('Normal', 100, 6400), p('D-Log', 400, 1600)], M3MODOS),
    c('Tele 162 mm', '1/2"', 162, 15, [4.4], null, [s(2), 8000], N(6400), [m(...K4, [25, 30, 50]), m(...FHD, [25, 30, 50])])] },
  { clave: 'mavic3classic', nombre: 'Mavic 3 Classic', serie: 'Mavic', fuente: sop('mavic-3-classic'), nota: 'En modo Noche el ISO va de 800 a 12800.', camaras: [
    c('Principal', '4/3', 24, 84, VARIABLE(2.8), 200, [s(8), 8000], M3PERFIL, M3MODOS)] },
  { clave: 'mavic2pro', nombre: 'Mavic 2 Pro', serie: 'Mavic', fuente: 'https://www.dji.com/mavic-2/info', nota: 'También graba en D-Log M y HLG; DJI no da un ISO aparte para esos modos.', camaras: [
    c('Principal', '1"', 28, 77, VARIABLE(2.8), 100, [s(8), 8000], N(6400), [m(...K4, TRES), m('2.7K', '2688×1512', SEIS), m(...FHD, [...SEIS, 120])])] },
  { clave: 'mavic2zoom', nombre: 'Mavic 2 Zoom', serie: 'Mavic', fuente: 'https://www.dji.com/mavic-2/info', nota: 'Al acercar el zoom entra menos luz: por eso los dos extremos van aparte. También graba en D-Cinelike.', camaras: [
    c('Zoom en 24 mm', '1/2.3"', 24, 83, [2.8], 100, [s(8), 8000], N(3200), [m(...K4, TRES), m('2.7K', '2688×1512', SEIS), m(...FHD, [...SEIS, 120])]),
    c('Zoom en 48 mm', '1/2.3"', 48, null, [3.8], 100, [s(8), 8000], N(3200), [m(...K4, TRES), m('2.7K', '2688×1512', SEIS), m(...FHD, [...SEIS, 120])])] },
  { clave: 'mavicpro', nombre: 'Mavic Pro', serie: 'Mavic', fuente: 'https://www.dji.com/mavic/info', camaras: [
    c('Principal', '1/2.3"', 26, 78.8, [2.2], 60, [s(8), 8000], N(3200), MP)] },
  { clave: 'mavicproplatinum', nombre: 'Mavic Pro Platinum', serie: 'Mavic', fuente: sop('mavic-pro-platinum'), camaras: [
    c('Principal', '1/2.3"', 26, 78.8, [2.2], 60, [s(8), 8000], N(3200), MP)] },
  // ---- Air ----
  { clave: 'air3s', nombre: 'Air 3S', serie: 'Air', fuente: esp('air-3s'), camaras: [
    ['Principal 24 mm', '1"', 24, 84, 1.8], ['Tele 70 mm', '1/1.3"', 70, 35, 2.8]].map(([n, se, mm, g, f]) =>
    c(n, se, mm, g, [f], 130, null, [p('Normal', 100, 12800, 6400), p('D-Log M', 100, 3200), p('HLG', 100, 3200)],
      [m(...K4, SEIS, [120]), m(...FHD, SEIS, [120, 240]), m(...VERT27, SEIS)])) },
  { clave: 'air3', nombre: 'Air 3', serie: 'Air', fuente: sop('air-3'), nota: 'En modo Noche el ISO va de 800 a 12800.', camaras: [
    ['Principal 24 mm', '1/1.3"', 24, 82, 1.7], ['Tele 70 mm', '1/1.3"', 70, 35, 2.8]].map(([n, se, mm, g, f]) =>
    c(n, se, mm, g, [f], 150, null, [p('Normal', 100, 6400), p('D-Log M', 100, 1600), p('HLG', 100, 1600)],
      [m(...K4, SEIS, [100]), m(...FHD, SEIS, [100, 200]), m(...VERT27, SEIS), m(...VERTFHD, SEIS)])) },
  { clave: 'air2s', nombre: 'Air 2S', serie: 'Air', fuente: sop('air-2s'), nota: 'Trae una sola cámara; lo que acerca es zoom digital, así que no cambia el filtro. Con ISO automático llega a 3200 (800 en D-Log M).', camaras: [
    c('Principal', '1"', 22, 88, [2.8], 150, null, [p('Normal', 100, 6400), p('D-Log M', 100, 1600)],
      [m('5.4K', '5472×3078', TRES), m(...K4, SEIS), m('2.7K', '2688×1512', SEIS), m(...FHD, [...SEIS, 120])])] },
  { clave: 'mavicair2', nombre: 'Mavic Air 2', serie: 'Air', fuente: sop('mavic-air-2'), nota: 'También graba en D-Cinelike, y en HDR a 24, 25 y 30.', camaras: [
    c('Principal', '1/2"', 24, 84, [2.8], 120, null, N(6400), [m(...K4, SEIS), m('2.7K', '2688×1512', SEIS), m(...FHD, [...SEIS, 120, 240])])] },
  { clave: 'mavicair', nombre: 'Mavic Air', serie: 'Air', fuente: sop('mavic-air'), camaras: [
    c('Principal', '1/2.3"', 24, 85, [2.8], 100, [s(8), 8000], N(3200), [m(...K4, TRES), m('2.7K', '2720×1530', SEIS), m(...FHD, [...SEIS, 120]), m('HD', '1280×720', [...SEIS, 120])])] },
  // ---- FPV y Avata ----
  { clave: 'fpv', nombre: 'DJI FPV', serie: 'FPV y Avata', fuente: sop('dji-fpv'), nota: 'También graba en D-Cinelike.', camaras: [
    c('Principal', '1/2.3"', 14.66, 150, [2.8], 120, ['1/50 s', 8000], N(12800), [m(...K4, [50, 60]), m(...FHD, [50, 60, 100, 120])])] },
  { clave: 'avata360', nombre: 'Avata 360', serie: 'FPV y Avata', fuente: esp('avata-360'), nota: 'En algunos modos de 360 el ISO llega a 25600.', camaras: [
    c('Un lente', '1/1.1"', 7.8, 200, [1.9], 180, ['1/25 s', 8000], [p('Normal', 100, 12800), p('D-Log M', 100, 12800)],
      [m(...K4, SEIS), m('4K 4:3', '3840×2880', SEIS), m('2.7K', '2688×1512', [...SEIS, 100, 120]), m('2.7K 4:3', '2688×2016', [...SEIS, 100, 120])]),
    c('360', '1/1.1"', 7.8, null, [1.9], 180, ['1/25 s', 8000], [p('Normal', 100, 12800), p('D-Log M', 100, 12800)],
      [m('8K 360', '7680×3840', SEIS), m('6K 360', '6000×3000', SEIS), m('4K 360', '3840×1920', [100])])] },
  { clave: 'avata2', nombre: 'Avata 2', serie: 'FPV y Avata', fuente: esp('avata-2'), nota: 'También graba en D-Log M; DJI no da un ISO aparte para ese modo.', camaras: [
    c('Principal', '1/1.3"', 12, 155, [2.8], 130, ['1/30 s', 8000], N(25600),
      [m(...K4, [30, 50, 60, 100]), m('4K 4:3', '3840×2880', [30, 50, 60]), m('2.7K', '2688×1512', [30, 50, 120]), m('2.7K 4:3', '2688×2016', [30, 50, 60]),
        m(...FHD, [30, 50, 120]), m('1080p 4:3', '1440×1080', [30, 50, 120])])] },
  { clave: 'avata', nombre: 'Avata', serie: 'FPV y Avata', fuente: sop('avata'), nota: 'Con ISO automático llega a 6400. También graba en D-Cinelike.', camaras: [
    c('Principal', '1/1.7"', 12.7, 155, [2.8], 150, ['1/50 s', 8000], N(25600), [m('4K', '', [30, 50, 60]), m('2.7K', '', [30, 50, 60, 100, 120]), m('1080p', '', [30, 50, 60, 100, 120])])] },
  // ---- Neo, Flip y Spark ----
  { clave: 'flip', nombre: 'Flip', serie: 'Neo, Flip y Spark', fuente: esp('flip'), camaras: [
    c('Principal', '1/1.3"', 24, 82.1, [1.7], 150, null, [p('Normal', 100, 6400), p('D-Log M', 100, 1600)],
      [m(...K4, [...SEIS, 100]), m(...FHD, [...SEIS, 100]), m(...VERT27, TRES), m(...VERTFHD, TRES)])] },
  { clave: 'neo2', nombre: 'Neo 2', serie: 'Neo, Flip y Spark', fuente: esp('neo-2'), nota: 'Los 100 cuadros solo salen con control o mando de movimiento, y el 4:3 solo con gafas.', camaras: [
    c('Principal', '1/2"', 16.5, 119.8, [2.2], 80, ['1/30 s', 8000], N(12800),
      [m(...K4, [30, 50, 60, 100]), m('4K 4:3', '3840×2880', [30, 50, 60]), m(...FHD, [30, 50, 60, 100]), m('1080p 4:3', '1440×1080', [30, 50, 60]), m(...VERT27, [30, 50, 60])])] },
  { clave: 'neo', nombre: 'Neo', serie: 'Neo, Flip y Spark', fuente: esp('neo'), nota: 'El 4:3 solo sale con la estabilización apagada.', camaras: [
    c('Principal', '1/2"', 14, 117.6, [2.8], 75, ['1/30 s', 8000], N(6400),
      [m(...K4, [30]), m('4K 4:3', '3840×2880', [30]), m(...FHD, [30, 50, 60]), m('1080p 4:3', '1440×1080', [30, 50, 60]), m(...VERTFHD, [30, 50, 60])])] },
  { clave: 'spark', nombre: 'Spark', serie: 'Neo, Flip y Spark', fuente: sop('spark'), camaras: [
    c('Principal', '1/2.3"', 25, 81.9, [2.6], 24, [s(2), 8000], N(3200), [m(...FHD, [30])])] },
  // ---- Phantom ----
  { clave: 'phantom4prov2', nombre: 'Phantom 4 Pro V2.0', serie: 'Phantom', fuente: sop('phantom-4-pro-v2'), nota: 'En H.265 el 4K llega a 30 cuadros; a 48, 50 y 60 solo en H.264. Con ISO automático llega a 3200.', camaras: [
    c('Principal', '1"', 24, 84, VARIABLE(2.8), 100, [s(8), 8000], N(6400), P4(SEIS))] },
  { clave: 'phantom4pro', nombre: 'Phantom 4 Pro', serie: 'Phantom', fuente: sop('phantom-4-pro'), nota: 'En H.265 el 4K llega a 30 cuadros; a 48, 50 y 60 solo en H.264. Con ISO automático llega a 3200.', camaras: [
    c('Principal', '1"', 24, 84, VARIABLE(2.8), 100, [s(8), 8000], N(6400), P4(CINCO))] },
];

// Tasa máxima vista en videos originales, cuando pasa de la que publica DJI (en Mb/s). FPV: 154 en 4K a 60, 20 videos de 2021 a 2025.
const REALES = { fpv: 154 };

// ---------- orden ----------
// Como los cuadros por segundo, todo va de menos a más: resoluciones por puntos (las verticales al final) y cámaras por mm.
const puntos = x => { const [a, b] = (x.px || { '1080p': '1920×1080', '2.7K': '2720×1530', '4K': '3840×2160' }[x.nombre]).split('×').map(Number); return a * b; };
const vertical = x => +x.nombre.includes('vertical');
for (const d of drones) {
  d.camaras.sort((a, b) => a.mm - b.mm);
  for (const k of d.camaras) k.modos = [...k.modos].sort((a, b) => vertical(a) - vertical(b) || puntos(a) - puntos(b)).map(x => ({ ...x, puntos: puntos(x) }));
  if (REALES[d.clave]) for (const k of d.camaras) k.mbpsReal = REALES[d.clave];
}

// ---------- comprobaciones y salida ----------
const claves = new Set();
for (const d of drones) {
  if (claves.has(d.clave)) throw new Error('clave repetida: ' + d.clave);
  claves.add(d.clave);
  for (const k of d.camaras) {
    if (!k.perfiles.length || !k.modos.length || !k.aperturas.length) throw new Error('cámara incompleta: ' + d.clave);
    for (const x of k.modos) if (x.fps.some((f, i) => i && f <= x.fps[i - 1])) throw new Error('cuadros en desorden: ' + d.clave + ' ' + x.nombre);
  }
}
const js = '// Generado por tools/drones.mjs; no se edita a mano.\n(function (raiz) {\n  const DRONES = {\n' +
  drones.map(d => `    ${d.clave}: ${JSON.stringify(d)},`).join('\n') +
  "\n  };\n  if (typeof module !== 'undefined' && module.exports) module.exports = DRONES;\n  raiz.DronesDJI = DRONES;\n})(typeof globalThis !== 'undefined' ? globalThis : this);\n";
const t = x => x == null ? 'null' : `'${String(x).replace(/\\/g, '\\\\').replace(/'/g, "\\'")}'`;
const l = a => '[' + a.join(', ') + ']';
const dart = "// Generado por tools/drones.mjs; no se edita a mano.\npart of 'nd.dart';\n\nconst drones = <String, Dron>{\n" + drones.map(d =>
  `  ${t(d.clave)}: Dron(${t(d.clave)}, ${t(d.nombre)}, ${t(d.serie)}, ${t(d.fuente)}, juegoOficial: ${d.juego ? l(d.juego) : 'null'}, nota: ${t(d.nota)}, camaras: [\n` +
  d.camaras.map(k => `    Camara(${t(k.nombre)}, ${t(k.sensor)}, mm: ${k.mm}, campo: ${k.campo}, aperturas: ${l(k.aperturas)}, mbps: ${k.mbps}, mbpsReal: ${k.mbpsReal ?? null}, lento: ${t(k.obt && k.obt[0])}, rapido: ${k.obt ? k.obt[1] : null},\n` +
    `      perfiles: [${k.perfiles.map(x => `Perfil(${t(x.nombre)}, ${x.isoMin}, ${x.isoMax}, ${x.isoMaxLenta})`).join(', ')}],\n` +
    `      modos: [${k.modos.map(x => `Modo(${t(x.nombre)}, ${t(x.px)}, ${l(x.fps)}, ${l(x.lenta)}, ${x.puntos})`).join(', ')}]),\n`).join('') + '  ]),').join('\n') + '\n};\n';

const raiz = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
let mal = 0;
// drones.js belongs to the old web meter; it is written only where that meter exists (nd.js).
const salidas = [['movil/lib/drones.dart', dart], ...(fs.existsSync(path.join(raiz, 'nd.js')) ? [['drones.js', js]] : [])];
for (const [f, texto] of salidas) {
  const ruta = path.join(raiz, f);
  if (process.argv.includes('--revisar')) {
    const igual = fs.existsSync(ruta) && fs.readFileSync(ruta, 'utf8').replace(/\r\n/g, '\n') === texto;
    console.log(f, igual ? 'al día' : 'VIEJO'); if (!igual) mal = 1;
  } else { fs.writeFileSync(ruta, texto); console.log('Escrito', f); }
}
console.log(drones.length, 'drones,', drones.reduce((a, d) => a + d.camaras.length, 0), 'cámaras');
process.exit(mal);
