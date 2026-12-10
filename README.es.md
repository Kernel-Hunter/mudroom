[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | **Español** | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">Sitio web</a> ·
  <a href="README.md">Documentación completa (en inglés)</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">Versiones</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> Traducción resumida. El [README.md](README.md) en inglés es la versión completa y la de referencia.

**Mudroom** ejecuta agentes de programación como Claude Code, Codex, Gemini CLI, opencode y Aider (o cualquier comando) sobre un clon de tu proyecto, dentro de una micro-VM Linux, con acceso a la red limitado a los hosts que tú permitas. Cuando el agente termina, revisas sus cambios como si fueran un pull request: aplicas todo, solo algunos archivos, solo algunos hunks o nada, y puedes deshacer cualquier aplicación más adelante. Es una alternativa local y gratuita a los sandboxes de agentes en la nube, y tu carpeta real nunca se monta.

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33 segundos, con sonido: el agente edita un clon en una VM, solo llega a los hosts que permites y tú aplicas lo que eliges.</sub></p>

> **Estado:** prototipo temprano. Espera asperezas y cambios que rompan la compatibilidad.

## Pruébalo en 30 segundos

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

Tu proyecto no se toca hasta que apliques, y `mudroom undo last` lo revierte. Linux, Windows y otras opciones de instalación están más abajo, en "Instalación".

## Instalación

La app para Mac y la CLI funcionan en Macs con Apple silicon y macOS 26 o posterior. En Linux, Windows y Macs con Intel, Mudroom es una CLI que usa Docker o Podman.

### macOS

Con Homebrew, que además instala la CLI `container` de Apple:

```sh
brew install --cask kernel-hunter/tap/mudroom
```

O con el script de instalación:

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

El script necesita macOS 26 o posterior en Apple silicon. Descarga la última versión, comprueba su SHA-256 cuando la versión publica uno, coloca Mudroom.app en /Applications (o en ~/Applications si /Applications no admite escritura) y enlaza el comando `mudroom` en /opt/homebrew/bin, /usr/local/bin o ~/.local/bin. No usa sudo. Define `MUDROOM_VERSION=0.1.1` para elegir una versión. Para desinstalar Mudroom (tus sesiones y ajustes se conservan):

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

Mudroom está firmado ad-hoc, no notarizado. El script de instalación y el cask de Homebrew quitan la marca de cuarentena, así que macOS lo abre. Si descargas el zip desde un navegador, usa Ajustes del Sistema > Privacidad y seguridad > Abrir de todos modos, o ejecuta `xattr -dr com.apple.quarantine /Applications/Mudroom.app`.

En un Mac con Intel, la CLI funciona con Docker o Podman; [compílala desde el código fuente](README.md#build-from-source).

### Windows

Solo CLI, Windows 10/11 en x86_64 o arm64. Con [Scoop](https://scoop.sh):

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

Después instala un runtime de contenedores: [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) con el backend de WSL 2 (contenedores Linux, el predeterminado) o [Podman](https://podman.io/docs/installation#windows) con una Podman machine (`podman machine init` y luego `podman machine start`). Compila la imagen del agente una vez y comprueba la red:

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

Ejecuta `mudroom` desde Windows Terminal o cualquier consola con soporte de VT. Para instalar sin Scoop (zip de la versión) y ver qué cambia respecto a macOS y Linux, consulta [Install on Windows](README.md#install-on-windows) y [Windows](README.md#windows-1) en el README en inglés.

### Linux

Solo CLI, x86_64 y arm64, compilada desde el código fuente. Necesitas Swift 6.2 o posterior ([swift.org/install](https://www.swift.org/install/)) y Docker Engine o Podman.

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## Inicio rápido

En la app:

1. Abre Mudroom y recorre la ventana de configuración: instala e inicia el runtime de VM, compila la imagen del agente (unos minutos, una sola vez) e inicia sesión en un agente.
2. Haz clic en New Session, elige una carpeta y un agente, y empieza.
3. Cuando el agente termine, revisa el diff en Mudroom y aplica lo que quieras.

Desde una terminal. En Linux y Windows los mismos comandos usan Docker, o Podman cuando Docker no está; `--backend` permite elegir.

```sh
# Once: start the VM runtime, build the agent image, sign in an agent
mudroom setup

# Run an agent on a clone of your project
mudroom run ~/code/myapp -- claude --dangerously-skip-permissions

# Read the diff, pick files or hunks, press x to apply
mudroom review last

# See what the agent connected to, and what was blocked
mudroom network log last

# Changed your mind
mudroom undo last
```

## Funciones

Los agentes de programación funcionan mejor con los avisos de permisos desactivados, y eso significa que pueden borrar archivos o llegar a cualquier host sin que te des cuenta. Mudroom pone un sandbox y un paso de revisión entre el agente y tu proyecto.

- **Tu carpeta queda intacta.** El agente edita un clon copy-on-write (APFS, o un reflink en btrfs y XFS), con los archivos sin seguimiento e ignorados incluidos, salvo los archivos `.env` y las claves. Tu proyecto nunca se monta.
- **Una VM por sesión.** El `container` de Apple arranca una VM Linux ligera por cada sesión. Docker y Podman también funcionan, con gVisor o Kata si los tienes.
- **Lista de hosts permitidos.** Bloqueada por defecto: sin DNS y sin ruta de salida. La única salida es un proxy en tu máquina que deja pasar los hosts de API del agente y los que tú añadas.
- **Un registro de cada conexión.** En modo bloqueado: host, puerto, bytes, permitida o bloqueada, y qué programa del sandbox la abrió (`git-remote-https`, `node`, `python3`).
- **Las claves se quedan fuera.** Los archivos `.env`, `*.pem`, las claves SSH y `.netrc` se dejan fuera de la copia del agente por defecto. Puedes editar la lista por proyecto o con un `.mudroomignore`.
- **Revisión como en un pull request.** Archivos agrupados por tipo de cambio, diffs unificados o en paralelo, y una casilla por archivo y por hunk. Tus propias ediciones desde el inicio se marcan y nunca se sobrescriben.
- **Deshacer e instantáneas.** Cualquier aplicación se puede deshacer en un paso, incluso una interrumpida a medias. Las instantáneas, tomadas cada 5 minutos, muestran qué cambió después de cualquier punto.
- **Cualquier agente, con tu inicio de sesión.** Cinco agentes ya configurados, o cualquier comando. Inicia sesión con tu cuenta de Claude, con los accesos de ChatGPT y Google que ya tienes, con claves de API o con modelos locales.

## Comparación con otras opciones

Cómo se diferencian las formas habituales de ejecutar un agente, en su configuración por defecto:

| | Las ediciones llegan a tu carpeta | Red |
|---|---|---|
| Agente en tu máquina | Al instante | Todo lo que tu máquina alcanza |
| Dev container | Al instante | Abierta por defecto |
| Sandbox en la nube | Cuando las descargas | Depende del proveedor |
| **Mudroom** | **Cuando las aplicas** | **Lista de permitidos, cada conexión registrada** |

Un dev container te da una cadena de herramientas reproducible, y un sandbox en la nube ejecuta muchos agentes en paralelo sin usar tu máquina. Mudroom no hace ninguna de las dos cosas: se ejecuta en tu propio ordenador, la app de revisión necesita un Mac con macOS 26 y la imagen del agente es una imagen de propósito general, salvo que pases la tuya con `--image`.

### Otros sandboxes de agentes

Comprobado con la documentación de cada proyecto el 2026-09-30. Se agradecen las correcciones.

- **Mudroom.** Micro-VM Linux, sobre un clon APFS; tu carpeta nunca se monta. Lo que escribe el agente llega a tu carpeta cuando lo aplicas, tras una revisión del diff por archivo y por hunk, con posibilidad de deshacer.
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/).** Una microVM, con tu carpeta montada en lectura y escritura por defecto, o un clon git privado con `--clone`. Las escrituras llegan a tu carpeta al instante por defecto; con `--clone`, cuando haces fetch. La revisión pasa por git, en modo clon.
- **[El ejemplo `sandboxy` de Apple](https://github.com/apple/containerization/tree/main/examples/sandboxy).** Una VM Linux con tu carpeta compartida. Las escrituras llegan al instante, sin paso de revisión.
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md).** Una microVM sin nada montado. Solo lo que copias hacia fuera llega a tu carpeta, sin paso de revisión.
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing).** Tu carpeta real, con límites a nivel de sistema operativo (sin VM). Las escrituras llegan al instante, con avisos por cada edición salvo que omitas los permisos.

Si tu proyecto es un repositorio git y te basta con revisar con git, el modo `--clone` de Docker Sandboxes se acerca bastante. Mudroom además cubre los archivos sin seguimiento e ignorados y las carpetas que no son repositorios, y ofrece una pantalla de revisión y deshacer por cada aplicación.

## Cómo funciona

```mermaid
flowchart TD
    P["Your project"] -->|"copy-on-write clone"| W["Session copy"]
    W -->|"mounted at /workspace"| A
    subgraph VM["Linux micro-VM or container"]
        A["Coding agent"]
    end
    A -->|"only way out"| X["Allowlist proxy"]
    X -->|"allowed hosts"| N(("Internet"))
    W --> R["Diff review"]
    R -->|"apply what you pick"| P
    R -.->|"undo"| P
```

1. Mudroom clona el proyecto dos veces: `base/` es el punto de partida y `work/` es lo que edita el agente. En APFS los clones no ocupan disco extra hasta que los archivos cambian.
2. El agente se ejecuta en su propia VM (o contenedor) con solo `work/` dentro. En modo bloqueado, su única salida es el proxy, que comprueba cada host contra la lista de permitidos del proyecto y registra la conexión.
3. Revisas `base/` frente a `work/` en la app o en la terminal y aplicas lo que elijas. Mudroom comprueba que cada archivo de tu proyecto siga coincidiendo con `base/`, así que tus propias ediciones nunca se sobrescriben. Cualquier aplicación se puede deshacer.

Más detalles en [Under the hood](README.md#under-the-hood), [Network](README.md#network) y [Review and apply](README.md#review-and-apply) del README en inglés.

## Requisitos

- **macOS 26+, Apple silicon:** app y CLI. Backend de sandbox `apple` (el `container` de Apple, una VM por sesión), o `docker`/`podman`.
- **macOS 26+, Intel:** solo CLI (compilada desde el código fuente), con `docker` o `podman`.
- **Linux x86_64 y arm64:** solo CLI (compilada desde el código fuente), con `docker` o `podman`.
- **Windows 10/11, x86_64 y arm64:** solo CLI ([zip de la versión](README.md#install-on-windows) o compilada desde el código fuente), con `docker` (Docker Desktop) o `podman` (Podman machine).

El backend `apple` necesita la CLI [`container`](https://github.com/apple/container) de Apple, versión 1.5 o posterior. Setup la instala con Homebrew si no la tienes.

La CLI elige un backend con `--backend apple|docker|podman|auto` (o `MUDROOM_BACKEND`). `auto`, el valor por defecto, usa el `container` de Apple en un Mac con Apple silicon y macOS 26+ donde esté instalado; si no, Docker; si no, Podman. Una sesión recuerda su backend, así que `mudroom start` usa el mismo de nuevo. En [Docker and Podman](README.md#docker-and-podman) del README en inglés se explica en qué se diferencia el aislamiento respecto al backend de VM.

## Limitaciones

- **Con el backend apple, los servicios del propio Mac los bloquea un firewall dentro de la VM, no la red.** En modo bloqueado y sin conexión, la VM solo puede llegar al puerto del proxy en el Mac (consulta [The firewall in the VM](README.md#the-firewall-in-the-vm) en el README en inglés), y `network check` lo comprueba. Las reglas viven en el kernel de la VM y el agente no puede cambiarlas, pero cualquier cosa de tu Mac que pueda ejecutar `container exec` (cualquier proceso que se ejecute como tú) puede obtener una shell de root en la VM y quitarlas, igual que podría detener la VM. El propio proxy sigue siendo accesible y, a través de `host.mudroom.internal`, se conecta a Ollama y LM Studio en el Mac cuando los modelos locales están activados. En modo abierto no se filtra nada, así que la VM puede llegar a los servicios que escuchan en todas las interfaces del Mac. Con Docker, la red interna no tiene dirección en el host, así que no hay nada que filtrar, pero los contenedores tienen un límite más débil en Linux. Una red de Podman puede tener una; `network check` muestra si el host es accesible.
- **Mientras una sesión se ejecuta, sus tokens y claves están en disco en texto plano.** El `container` de Apple guarda el entorno de la sesión en un `config.json` con permisos 0644, y Docker lo muestra en `docker inspect`. Consulta [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox) en el README en inglés.
- La lista de exclusión compara nombres, no contenidos. Un enlace duro a `.env` con otro nombre, o una clave pegada en `config.yml`, se copia. Los archivos fuera del proyecto a los que apunta un enlace simbólico tampoco se copian en ningún caso, porque los enlaces nunca se siguen.
- La lista de permitidos trabaja con nombres de host. Un host permitido lo está por completo: Mudroom no mira dentro de TLS, así que no puede saber qué llamadas de API hace el agente ni qué sube.
- Las herramientas que ignoran las variables de proxy fallan en modo bloqueado. Es lo previsto, pero algunos instaladores (y cualquier cosa que abra sockets raw) necesitarán que el proyecto pase a abierto durante esa ejecución.
- Un inicio de sesión hecho en una sesión se traslada al directorio de configuración compartido del agente y lo usan las sesiones posteriores. Todo lo demás que una sesión cambia en su copia (ajustes, hooks, servidores MCP) se descarta.
- Las instantáneas omiten los árboles sin cambios comparando tamaño, modo y mtime. Una edición que mantenga el mismo tamaño y el mismo mtime no provoca por sí sola una instantánea. El diff de revisión siempre compara el contenido.
- No hay app de revisión en Linux ni en Windows. `mudroom review` es una pantalla de terminal para archivos, diffs y hunks individuales; `mudroom hunks` y `apply --hunks` son la forma de aplicar hunks mediante scripts.
- En Windows, los archivos no tienen bits de permisos que revisar, el inicio de sesión de Claude mediante la CLI `claude` del host todavía no está disponible y los clones son copias completas salvo que el proyecto esté en ReFS. Consulta [Windows](README.md#windows-1) en el README en inglés.
- La app está firmada ad-hoc, no notarizada. Consulta "Instalación" más arriba para saber qué implica eso al descargarla.

## Contribuir

Los informes de errores, las correcciones de las tablas de comparación y los pull requests son bienvenidos. Abre un [issue](https://github.com/Kernel-Hunter/mudroom/issues) para un error o una idea. Para el código, `swift build` y `swift test` funcionan sin VM en macOS, Linux y Windows (consulta [Development](README.md#development) en el README en inglés), y `mudroom network check` prueba el aislamiento en un sandbox real.

Si Mudroom te resulta útil, una estrella ayuda a que otras personas lo encuentren.

Las traducciones son bienvenidas, y también las correcciones de hablantes nativos mediante pull request. El README en inglés es la fuente.

## Licencia

MIT. Consulta [LICENSE](LICENSE).

Creado por [Karim Masmoudi](https://github.com/Kernel-Hunter). Mis otros proyectos están en [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/).
