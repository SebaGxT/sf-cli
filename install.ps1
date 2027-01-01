# install.ps1 - instalador del CLI `sf` de Atlas SharingForge (plan "CLI
# instalable", Fase 1 / Ruta B).
#
#   iex (irm https://raw.githubusercontent.com/SebaGxT/sf-cli/main/install.ps1)
#   o:  powershell -ExecutionPolicy Bypass -File install.ps1
#
# Que hace: verifica Node >= 20, descarga el ULTIMO release (sf-cli.tgz,
# nombre fijo), comprueba el SHA256, extrae, crea el shim sf.cmd y agrega el
# directorio al PATH de usuario. Los comandos del cliente NO necesitan
# dependencias (son HTTP puro); `sf serve` las pide con un mensaje claro.
#
# Variables: SF_INSTALL_DIR / SF_BIN_DIR (para pruebas) o los switches
# -InstallDir / -BinDir.  SF_URL cambia la fuente de descarga (pruebas con
# un servidor local).  Desinstalar:  install.ps1 -Uninstall
#
# NOTA ASCII: PowerShell 5.1 lee los scripts SIN BOM como ANSI y un caracter
# multibyte (tilde, guion largo) rompe el parseo a mitad del archivo - leccion
# documentada del Atlas Vault. Este archivo va en ASCII puro a proposito.
param(
  [switch]$Uninstall,
  [string]$InstallDir = "",
  [string]$BinDir = ""
)
$ErrorActionPreference = "Stop"

$Repo = "SebaGxT/sf-cli"
if (-not $InstallDir) { $InstallDir = if ($env:SF_INSTALL_DIR) { $env:SF_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA "Atlas SharingForge CLI" } }
if (-not $BinDir) { $BinDir = if ($env:SF_BIN_DIR) { $env:SF_BIN_DIR } else { Join-Path $InstallDir "bin" } }
$UsaDefault = -not ($env:SF_INSTALL_DIR -or $env:SF_BIN_DIR)

# F58: corta los backends que corren DESDE esta carpeta antes de tocar
# archivos. Windows bloquea el modulo nativo (.node) mientras esta cargado, y
# sin esto reinstalar con el backend auto-arrancado vivo fallaba con "Access
# to the path ... is denied" y dejaba la instalacion a medias.
function Stop-BackendDeCarpeta([string]$dir) {
  if (-not $dir) { return }
  $marca = [System.Text.RegularExpressions.Regex]::Escape($dir)
  $procs = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match $marca })
  foreach ($p in $procs) {
    try { taskkill /PID $p.ProcessId /T /F 2>&1 | Out-Null } catch { }
  }
  if ($procs.Count -gt 0) { Write-Host "Backend detenido (corria desde $dir)." }
  # El proceso murio a la fuerza: su exit handler no corrio, asi que el
  # marcador queda orfano. Se borra aca (es nuestro archivo de estado).
  $datos = if ($env:ATLAS_SHARINGFORGE_DATA_DIR) { $env:ATLAS_SHARINGFORGE_DATA_DIR } else { Join-Path $env:APPDATA "Atlas-SharingForge" }
  $pidFile = Join-Path $datos "auto-start.pid"
  if (Test-Path $pidFile) { Remove-Item $pidFile -Force -ErrorAction SilentlyContinue }
}

# --- desinstalar -------------------------------------------------------------
if ($Uninstall) {
  Stop-BackendDeCarpeta $InstallDir
  $shim = Join-Path $BinDir "sf.cmd"
  if (Test-Path $shim) { Remove-Item $shim -Force }
  if (Test-Path $InstallDir) { Remove-Item $InstallDir -Recurse -Force }
  Write-Host "CLI desinstalado ($InstallDir y $shim)."
  exit 0
}

# --- node >= 20 -------------------------------------------------------------
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) { Write-Error "Se necesita Node.js >= 20. Instalalo desde https://nodejs.org"; exit 1 }
$mayor = [int]((node -v).TrimStart("v").Split(".")[0])
if ($mayor -lt 20) { Write-Error "Node.js >= 20 requerido (tenes $(node -v))."; exit 1 }

# --- descargar el ultimo release (nombre de asset FIJO) ----------------------
# SF_URL permite apuntar a otra fuente (pruebas con un servidor local);
# por defecto, el ultimo release de GitHub.
$Url = if ($env:SF_URL) { $env:SF_URL } else { "https://github.com/$Repo/releases/latest/download/sf-cli.tgz" }
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("sf-cli-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
try {
  Write-Host "Descargando $Url ..."
  Invoke-WebRequest -Uri $Url -OutFile (Join-Path $tmp "sf-cli.tgz") -UseBasicParsing
  # Checksum: si el archivo existe, es OBLIGATORIO que coincida (un mismatch
  # aborta); si no hay archivo, se instala sin verificar con aviso.
  $shaDescargado = $false
  try {
    Invoke-WebRequest -Uri "$Url.sha256" -OutFile (Join-Path $tmp "sf-cli.tgz.sha256") -UseBasicParsing
    $shaDescargado = $true
  } catch {
    Write-Warning "Sin archivo de checksum - se instala sin verificar (red de confianza)."
  }
  if ($shaDescargado) {
    $esperado = ((Get-Content (Join-Path $tmp "sf-cli.tgz.sha256") -Raw).Trim() -split "\s+")[0]
    # SHA256 via .NET puro: `Get-FileHash` no se resuelve cuando powershell
    # se spawnea desde otro proceso con PSModulePath heredado (hallazgo del
    # smoke-cli-install: funciona en la shell y falla spawneado; el cmdlet es
    # prescindible y este camino no depende de modulos).
    $stream = [System.IO.File]::OpenRead((Join-Path $tmp "sf-cli.tgz"))
    try {
      $sha256 = [System.Security.Cryptography.SHA256]::Create()
      try { $bytes = $sha256.ComputeHash($stream) } finally { $sha256.Dispose() }
    } finally {
      $stream.Dispose()
    }
    $real = ([System.BitConverter]::ToString($bytes) -replace "-", "").ToLower()
    if ($real -ne $esperado.ToLower()) {
      Write-Error "SHA256 NO coincide (esperado $esperado, obtuvo $real) - descarga corrupta."
      exit 1
    }
    Write-Host "Checksum verificado."
  }

  # --- extraer + shim --------------------------------------------------------
  # F58: primero se corta lo que corra desde aca (backend auto-arrancado):
  # Windows bloquea el .node cargado y el borrado fallaria a medias.
  Stop-BackendDeCarpeta $InstallDir
  if (Test-Path $InstallDir) { Remove-Item $InstallDir -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
  tar -xzf (Join-Path $tmp "sf-cli.tgz") -C $InstallDir
  if (-not (Test-Path (Join-Path $InstallDir "package\bin\sf.mjs"))) {
    Write-Error "El tarball no trae package\bin\sf.mjs"
    exit 1
  }
  New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
  $shim = Join-Path $BinDir "sf.cmd"
  $mjs = Join-Path $InstallDir "package\bin\sf.mjs"
  Set-Content -Path $shim -Value "@echo off`r`nrem shim de atlas-sharingforge-cli - generado por install.ps1`r`nnode `"$mjs`" %*" -Encoding ASCII

  # --- PATH de usuario (solo con los directorios por defecto) -----------------
  if ($UsaDefault) {
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if (-not $userPath) { $userPath = "" }
    if ($userPath -notlike "*$BinDir*") {
      [Environment]::SetEnvironmentVariable("Path", ($userPath.TrimEnd(";") + ";" + $BinDir), "User")
      Write-Host "PATH: agregado $BinDir (abri una terminal nueva para que aplique)."
    }
  }

  # --- verificar --------------------------------------------------------------
  & $shim --version
  Write-Host "instalado. Proba: sf help"
} finally {
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
