// Builds public/ and publishes it to Cloudflare Pages (project lumen-boss).
//
//   node tools/publicar.mjs            -> builds public/ and says what would go up
//   node tools/publicar.mjs --remote   -> also publishes it
//
// public/ holds web/ (the page), the icons and, when entregas/lumen-boss-<version>.apk exists for the version in
// movil/pubspec.yaml, the app: app/lumen-boss-<build>.apk and app/android.json (what the installed app reads to
// update itself). Pages only keeps what each deployment carries, so the APK always goes along.
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const raiz = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const pub = path.join(raiz, 'public');
const fin = m => { console.error(m); process.exit(1); };
fs.rmSync(pub, { recursive: true, force: true });
fs.cpSync(path.join(raiz, 'web'), pub, { recursive: true });
fs.cpSync(path.join(raiz, 'iconos'), path.join(pub, 'iconos'), { recursive: true });

// An APK signed with Android's shared debug key must never be handed out.
function revisarFirma(apk) {
  const sdk = process.env.ANDROID_HOME || path.join(process.env.LOCALAPPDATA || '', 'Android', 'Sdk');
  const bt = path.join(sdk, 'build-tools');
  const jar = fs.existsSync(bt) && fs.readdirSync(bt).sort().reverse().map(v => path.join(bt, v, 'lib', 'apksigner.jar')).find(f => fs.existsSync(f));
  if (!jar) fin('No encontré apksigner; no puedo comprobar la firma del APK.');
  const java = /^org\.gradle\.java\.home=(.*)$/m.exec(fs.readFileSync(path.join(raiz, 'movil', 'android', 'gradle.properties'), 'utf8'));
  const r = spawnSync(java ? path.join(java[1].trim(), 'bin', 'java') : 'java', ['-jar', jar, 'verify', '--print-certs', apk], { encoding: 'utf8' });
  if (r.status !== 0) fin('La firma del APK no se pudo comprobar:\n' + (r.stderr || r.error));
  if (/CN=Android Debug/i.test(r.stdout)) fin('El APK está firmado con la llave de prueba. Crea la llave propia (tools/crear-llave.ps1) y vuelve a compilar.');
}

const v = /^version:\s*([\d.]+)\+(\d+)/m.exec(fs.readFileSync(path.join(raiz, 'movil', 'pubspec.yaml'), 'utf8'));
const [nombre, codigo] = [v[1], Number(v[2])];
const apk = path.join(raiz, 'entregas', `lumen-boss-${nombre}.apk`);
if (fs.existsSync(apk)) {
  revisarFirma(apk);
  const bytes = fs.readFileSync(apk);
  if (bytes.length > 25 * 1024 * 1024) fin('El APK pasa de 25 MB y Cloudflare Pages no lo acepta.');
  const archivo = `lumen-boss-${codigo}.apk`;
  fs.mkdirSync(path.join(pub, 'app'));
  fs.writeFileSync(path.join(pub, 'app', archivo), bytes);
  const ficha = { codigo, nombre, apk: archivo, sha256: createHash('sha256').update(bytes).digest('hex'), bytes: bytes.length };
  fs.writeFileSync(path.join(pub, 'app', 'android.json'), JSON.stringify(ficha, null, 2));
  // Without this Pages could cache the old card and the app would not see the new version.
  fs.writeFileSync(path.join(pub, '_headers'), '/app/android.json\n  Cache-Control: no-store\n');
  console.log('App:', JSON.stringify(ficha));
} else {
  console.log(`Sin APK (${path.relative(raiz, apk)} no existe): se publica solo la página.`);
}

if (!process.argv.includes('--remote')) { console.log('Armado en public/. Para publicar: node tools/publicar.mjs --remote'); process.exit(0); }
const cache = path.join(process.env.LOCALAPPDATA, 'npm-cache', '_npx');
const wrangler = fs.readdirSync(cache).map(d => path.join(cache, d, 'node_modules', 'wrangler', 'bin', 'wrangler.js')).find(f => fs.existsSync(f));
if (!wrangler) fin('No encontré wrangler en la caché de npx.');
const r = spawnSync(process.execPath, [wrangler, 'pages', 'deploy', pub, '--project-name', 'lumen-boss', '--branch', 'main', '--commit-dirty=true'],
  { stdio: 'inherit', cwd: raiz, env: { ...process.env, WRANGLER_SEND_METRICS: 'false' } });
process.exit(r.status ?? 1);
