# sf-cli — instalador público del CLI de Atlas SharingForge

Repositorio **público de distribución** del cliente de terminal `sf` de
[Atlas SharingForge](https://github.com/SebaGxT/Atlas-SharingForge) (el código
fuente vive en ese repo, privado). Acá viven solo los instaladores y los
releases, para que el `curl | sh` y las descargas funcionen sin autenticación.

## Instalar

Requisito: **Node.js ≥ 20** (https://nodejs.org).

### Linux / macOS / WSL

```sh
curl -fsSL https://raw.githubusercontent.com/SebaGxT/sf-cli/main/install.sh | sh
```

Verifica el SHA256 del release, instala en `~/.local/share/atlas-sharingforge`,
crea el shim `sf` en `~/.local/bin` y agrega ese directorio al PATH si hace
falta. Desinstalar: `sh install.sh --uninstall`.

### Windows

```powershell
irm https://raw.githubusercontent.com/SebaGxT/sf-cli/main/install.ps1 | iex
```

Instala en `%LOCALAPPDATA%\Atlas SharingForge CLI` con `sf.cmd` y agrega el
directorio al PATH de usuario. Desinstalar: `install.ps1 -Uninstall`.

### Windows — instalador con doble clic

Descargá `sf-cli-Setup.exe` de la release y hacé doble clic (o `/S` para
silencioso). Mismo destino y mismo PATH que el de PowerShell; trae su
`sf-cli-Setup.exe.sha256`.

### winget (portable, sin Node)

El paquete `SebaGxT.SharingForge.CLI` usa **`sf-cli-portable.zip`**: un
`sf.exe` autocontenido (Node SEA) del que winget crea el alias `sf`. **No
requiere Node instalado ni permisos de administrador.**

```powershell
winget install SebaGxT.SharingForge.CLI   # cuando se merge el PR a winget-pkgs
```

Mientras tanto, el manifest vive en el repo principal
(`Atlas SharingForge/winget/manifests/`). Cada release sube el zip con su
`.sha256`.

### Verificación

Cada release trae `sf-cli.tgz.sha256`, `sf-cli-Setup.exe.sha256` y
`sf-cli-portable.zip.sha256` (formato `sha256sum -c`). El instalador
lo verifica siempre que exista; si querés verificarlo a mano:

```sh
sha256sum -c sf-cli.tgz.sha256
```

## Cómo se publica

Los releases se generan desde el repo principal
(`Atlas SharingForge/scripts/release-cli.mjs`): validan, buildean, empaquetan
`sf-cli.tgz` + checksum y los suben **acá** con `gh release create … -R
SebaGxT/sf-cli`. Después se sincronizan los instaladores de este repo desde
los del principal (son la fuente de verdad).

```sh
# desde Atlas SharingForge/
node scripts/release-cli.mjs --sync-installers "ruta/a/este/repo"
```

## Versiones

Tag `cli-v<semver>` (la versión vive en el `package.json` del repo principal).
