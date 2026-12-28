# Creates the release signing key, once. You type the password; it is never shown or sent anywhere.
# Writes the key to <home>\llaves\lumen-boss.jks (outside the repo) and movil\android\key.properties (ignored by git).
# Back both up somewhere safe: without them, installed apps can never be updated again.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$props = Join-Path $repo 'movil\android\key.properties'
$dir = Join-Path $HOME 'llaves'
$jks = Join-Path $dir 'lumen-boss.jks'
if ((Test-Path $jks) -or (Test-Path $props)) { throw "Ya existe $jks o $props. No se sobrescribe." }
$java = (Get-Content (Join-Path $repo 'movil\android\gradle.properties') | Where-Object { $_ -like 'org.gradle.java.home=*' }) -replace '^[^=]*=', ''
$keytool = if ($java) { Join-Path $java 'bin\keytool.exe' } else { 'keytool' }

function Read-Secret($text) {
  $s = Read-Host $text -AsSecureString
  [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
}
$p1 = Read-Secret 'Contraseña nueva para la llave (mínimo 8, sin \ )'
$p2 = Read-Secret 'Otra vez'
if ($p1 -cne $p2) { throw 'No coinciden.' }
if ($p1.Length -lt 8 -or $p1.Contains('\')) { throw 'Mínimo 8 caracteres y sin \.' }

New-Item -ItemType Directory -Force $dir | Out-Null
$env:LB_PASS = $p1
try {
  & $keytool -genkeypair -keystore $jks -alias lumenboss -keyalg RSA -keysize 4096 -validity 10000 `
    -dname 'CN=Lumen Boss, O=CAUSA LABS' -storepass:env LB_PASS -keypass:env LB_PASS
  if ($LASTEXITCODE -ne 0) { throw 'keytool falló.' }
} finally { Remove-Item Env:LB_PASS }
$lines = "storeFile=$($jks -replace '\\','/')", "storePassword=$p1", 'keyAlias=lumenboss', "keyPassword=$p1"
[IO.File]::WriteAllLines($props, [string[]]$lines, (New-Object Text.UTF8Encoding $false))
Write-Host "Listo. Guarda una copia de $jks y de la contraseña."
