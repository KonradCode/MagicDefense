# Budowanie gry "Magia i Miecz" przy uzyciu narzedzi z c:\lazarus4
$ErrorActionPreference = 'Stop'

$lazarus = 'C:\lazarus4'
$fpc = Join-Path $lazarus 'fpc\3.2.2\bin\x86_64-win64\fpc.exe'
$root = $PSScriptRoot

if (-not (Test-Path $fpc)) { throw "Nie znaleziono kompilatora: $fpc" }

New-Item -ItemType Directory -Force -Path (Join-Path $root 'build') | Out-Null

& $fpc (Join-Path $root 'MagiaIObrona.lpr') `
  "-Fu$(Join-Path $root 'src')" `
  "-Fu$lazarus\lcl\units\x86_64-win64" `
  "-Fu$lazarus\lcl\units\x86_64-win64\win32" `
  "-Fu$lazarus\components\lazutils\lib\x86_64-win64" `
  "-FU$(Join-Path $root 'build')" `
  "-FE$root" `
  '-oMagiaIObrona.exe'

if ($LASTEXITCODE -ne 0) { throw 'Kompilacja nie powiodla sie!' }
Write-Host ''
Write-Host 'OK: zbudowano MagiaIObrona.exe' -ForegroundColor Green
Write-Host 'Uruchom: C:\Users\konze\github\Gra1\MagiaIObrona\MagiaIObrona.exe'
