[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | **Deutsch** | [Français](README.fr.md) | [العربية](README.ar.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">Website</a> ·
  <a href="README.md">Vollständige Dokumentation (englisch)</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">Releases</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> Gekürzte Übersetzung. Die englische [README.md](README.md) ist die vollständige und maßgebliche Fassung.

**Mudroom** führt Coding-Agenten wie Claude Code, Codex, Gemini CLI, opencode und Aider (oder jeden beliebigen Befehl) auf einem Klon deines Projekts in einer Linux-Micro-VM aus. Der Netzwerkzugriff ist auf die Hosts beschränkt, die du erlaubst. Wenn der Agent fertig ist, prüfst du seine Änderungen wie einen Pull Request: Du übernimmst alles, nur einzelne Dateien, nur einzelne Hunks oder nichts, und kannst jede Übernahme später rückgängig machen. Es ist eine kostenlose, lokale Alternative zu Cloud-Sandboxes für Agenten, und dein echter Ordner wird nie eingebunden.

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33 Sekunden, mit Ton: Der Agent bearbeitet einen Klon in einer VM, erreicht nur die erlaubten Hosts, und du übernimmst, was du auswählst.</sub></p>

> **Status:** früher Prototyp. Rechne mit Ecken und Kanten und mit inkompatiblen Änderungen.

## In 30 Sekunden ausprobieren

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

Dein Projekt bleibt unberührt, bis du übernimmst, und `mudroom undo last` macht es rückgängig. Linux, Windows und weitere Installationsmöglichkeiten stehen weiter unten unter „Installation“.

## Installation

Die Mac-App und die CLI laufen auf Macs mit Apple Silicon und macOS 26 oder neuer. Unter Linux, Windows und auf Intel-Macs ist Mudroom eine CLI, die Docker oder Podman verwendet.

### macOS

Mit Homebrew, das auch Apples `container`-CLI installiert:

```sh
brew install --cask kernel-hunter/tap/mudroom
```

Oder mit dem Installationsskript:

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

Das Skript braucht macOS 26 oder neuer auf Apple Silicon. Es lädt das neueste Release herunter, prüft dessen SHA-256, sofern das Release eine Prüfsumme veröffentlicht, legt Mudroom.app in /Applications ab (oder in ~/Applications, falls /Applications nicht beschreibbar ist) und verlinkt den Befehl `mudroom` nach /opt/homebrew/bin, /usr/local/bin oder ~/.local/bin. Es verwendet kein sudo. Mit `MUDROOM_VERSION=0.1.1` wählst du eine Version. So entfernst du Mudroom (deine Sitzungen und Einstellungen bleiben erhalten):

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

Mudroom ist ad-hoc signiert, nicht notarisiert. Das Installationsskript und der Homebrew-Cask entfernen das Quarantäne-Flag, sodass macOS die App öffnet. Wenn du die ZIP-Datei im Browser herunterlädst, nutze Systemeinstellungen > Datenschutz & Sicherheit > Trotzdem öffnen oder führe `xattr -dr com.apple.quarantine /Applications/Mudroom.app` aus.

Auf einem Intel-Mac läuft die CLI mit Docker oder Podman; [baue sie aus dem Quellcode](README.md#build-from-source).

### Windows

Nur CLI, Windows 10/11 auf x86_64 oder arm64. Mit [Scoop](https://scoop.sh):

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

Installiere dann eine Container-Laufzeit: [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) mit dem WSL-2-Backend (Linux-Container, der Standard) oder [Podman](https://podman.io/docs/installation#windows) mit einer Podman machine (`podman machine init`, dann `podman machine start`). Baue das Agent-Image einmal und prüfe das Netzwerk:

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

Starte `mudroom` im Windows Terminal oder in einer beliebigen Konsole mit VT-Unterstützung. Die Installation ohne Scoop (Release-ZIP) und die Unterschiede zu macOS und Linux findest du in der englischen README unter [Install on Windows](README.md#install-on-windows) und [Windows](README.md#windows-1).

### Linux

Nur CLI, x86_64 und arm64, aus dem Quellcode gebaut. Du brauchst Swift 6.2 oder neuer ([swift.org/install](https://www.swift.org/install/)) und Docker Engine oder Podman.

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## Schnellstart

In der App:

1. Öffne Mudroom und arbeite das Setup-Fenster durch: VM-Laufzeit installieren und starten, das Agent-Image bauen (einige Minuten, einmalig) und einen Agenten anmelden.
2. Klicke auf New Session, wähle einen Ordner und einen Agenten und starte.
3. Wenn der Agent fertig ist, prüfe den Diff in Mudroom und übernimm, was du möchtest.

Im Terminal. Unter Linux und Windows verwenden dieselben Befehle Docker, oder Podman, wenn Docker fehlt; mit `--backend` wählst du eines aus.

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

## Funktionen

Coding-Agenten arbeiten am besten ohne Rückfragen zu Berechtigungen, und das heißt, sie können Dateien löschen oder jeden Host erreichen, während du nicht hinsiehst. Mudroom setzt eine Sandbox und einen Prüfschritt zwischen den Agenten und dein Projekt.

- **Dein Ordner bleibt unberührt.** Der Agent bearbeitet einen Copy-on-Write-Klon (APFS oder ein Reflink unter btrfs und XFS), einschließlich nicht versionierter und ignorierter Dateien, aber ohne `.env`-Dateien und Schlüssel. Dein Projekt wird nie eingebunden.
- **Eine VM pro Sitzung.** Apples `container` startet für jede Sitzung eine leichtgewichtige Linux-VM. Docker und Podman funktionieren ebenfalls, mit gVisor oder Kata, falls vorhanden.
- **Netzwerk-Allowlist.** Standardmäßig gesperrt: kein DNS und keine Route nach außen. Der einzige Ausgang ist ein Proxy auf deinem Rechner, der die API-Hosts des Agenten und die von dir hinzugefügten durchlässt.
- **Ein Protokoll jeder Verbindung.** Im gesperrten Modus: Host, Port, Bytes, erlaubt oder blockiert und welches Programm in der Sandbox sie geöffnet hat (`git-remote-https`, `node`, `python3`).
- **Schlüssel bleiben draußen.** `.env`-Dateien, `*.pem`, SSH-Schlüssel und `.netrc` sind standardmäßig nicht in der Kopie des Agenten. Die Liste lässt sich pro Projekt oder mit einer `.mudroomignore` anpassen.
- **Prüfen wie einen Pull Request.** Dateien nach Art der Änderung gruppiert, Unified- oder Side-by-side-Diffs, ein Kontrollkästchen pro Datei und pro Hunk. Deine eigenen Änderungen seit dem Start werden markiert und nie überschrieben.
- **Rückgängig machen und Snapshots.** Jede Übernahme lässt sich in einem Schritt zurücknehmen, auch eine, die auf halbem Weg abgebrochen wurde. Snapshots, die alle 5 Minuten entstehen, zeigen, was sich nach einem beliebigen Zeitpunkt geändert hat.
- **Jeder Agent, mit deiner Anmeldung.** Fünf Agenten sind vorbereitet, oder du startest einen beliebigen Befehl. Melde dich mit deinem Claude-Konto, den bereits vorhandenen ChatGPT- und Google-Anmeldungen, API-Schlüsseln oder lokalen Modellen an.

## Vergleich mit anderen Ansätzen

Wie sich die üblichen Wege, einen Agenten auszuführen, in ihrer Standardkonfiguration unterscheiden:

| | Änderungen erreichen deinen Ordner | Netzwerk |
|---|---|---|
| Agent auf deinem Rechner | Sofort | Alles, was dein Rechner erreicht |
| Dev Container | Sofort | Standardmäßig offen |
| Cloud-Sandbox | Wenn du sie abholst | Hängt vom Anbieter ab |
| **Mudroom** | **Wenn du sie übernimmst** | **Allowlist, jede Verbindung protokolliert** |

Ein Dev Container liefert eine reproduzierbare Toolchain, und eine Cloud-Sandbox führt viele Agenten parallel aus, ohne deinen Rechner zu belasten. Mudroom tut beides nicht: Es läuft auf deinem eigenen Computer, die Prüf-App braucht einen Mac mit macOS 26, und das Agent-Image ist ein allgemeines Image, es sei denn, du übergibst mit `--image` ein eigenes.

### Andere Agent-Sandboxes

Geprüft anhand der Dokumentation des jeweiligen Projekts am 2026-09-30. Korrekturen sind willkommen.

- **Mudroom.** Linux-Micro-VM auf einem APFS-Klon; dein Ordner wird nie eingebunden. Die Schreibzugriffe des Agenten erreichen deinen Ordner, wenn du sie übernimmst, nach einer Diff-Prüfung pro Datei und pro Hunk, mit Rückgängig.
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/).** Eine microVM, standardmäßig mit deinem Ordner schreibend eingebunden, oder ein privater Git-Klon mit `--clone`. Schreibzugriffe erreichen deinen Ordner standardmäßig sofort; mit `--clone`, wenn du fetchst. Die Prüfung läuft im Clone-Modus über Git.
- **[Apples `sandboxy`-Beispiel](https://github.com/apple/containerization/tree/main/examples/sandboxy).** Eine Linux-VM mit freigegebenem Ordner. Schreibzugriffe wirken sofort, ohne Prüfschritt.
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md).** Eine microVM, in die nichts eingebunden ist. Nur was du herauskopierst, erreicht deinen Ordner, ohne Prüfschritt.
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing).** Dein echter Ordner, mit Beschränkungen auf Betriebssystemebene (keine VM). Schreibzugriffe wirken sofort, mit Rückfragen bei jeder Änderung, sofern du die Berechtigungen nicht überspringst.

Wenn dein Projekt ein Git-Repository ist und du gern mit Git prüfst, kommt der `--clone`-Modus von Docker Sandboxes ziemlich nah heran. Mudroom deckt zusätzlich nicht versionierte und ignorierte Dateien sowie Ordner ab, die keine Repositories sind, und bietet eine Prüfansicht und Rückgängig pro Übernahme.

## So funktioniert es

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

1. Mudroom klont das Projekt zweimal: `base/` ist der Ausgangspunkt, `work/` ist das, was der Agent bearbeitet. Unter APFS belegen die Klone keinen zusätzlichen Speicherplatz, bis sich Dateien ändern.
2. Der Agent läuft in einer eigenen VM (oder einem Container), in der nur `work/` liegt. Im gesperrten Modus ist der Proxy sein einziger Weg nach außen; er gleicht jeden Host mit der Allowlist des Projekts ab und protokolliert die Verbindung.
3. Du vergleichst `base/` mit `work/` in der App oder im Terminal und übernimmst, was du auswählst. Mudroom prüft, dass jede Datei in deinem Projekt noch mit `base/` übereinstimmt, sodass deine eigenen Änderungen nie überschrieben werden. Jede Übernahme lässt sich rückgängig machen.

Mehr dazu in der englischen README unter [Under the hood](README.md#under-the-hood), [Network](README.md#network) und [Review and apply](README.md#review-and-apply).

## Voraussetzungen

- **macOS 26+, Apple Silicon:** App und CLI. Sandbox-Backend `apple` (Apples `container`, eine VM pro Sitzung) oder `docker`/`podman`.
- **macOS 26+, Intel:** nur CLI (aus dem Quellcode gebaut), mit `docker` oder `podman`.
- **Linux x86_64 und arm64:** nur CLI (aus dem Quellcode gebaut), mit `docker` oder `podman`.
- **Windows 10/11, x86_64 und arm64:** nur CLI ([Release-ZIP](README.md#install-on-windows) oder aus dem Quellcode gebaut), mit `docker` (Docker Desktop) oder `podman` (Podman machine).

Das Backend `apple` braucht Apples [`container`](https://github.com/apple/container)-CLI in Version 1.5 oder neuer. Setup installiert sie mit Homebrew, falls du sie nicht hast.

Die CLI wählt ein Backend mit `--backend apple|docker|podman|auto` (oder `MUDROOM_BACKEND`). `auto`, der Standard, nimmt Apples `container` auf einem Apple-Silicon-Mac mit macOS 26+, auf dem es installiert ist, sonst Docker, sonst Podman. Eine Sitzung merkt sich ihr Backend, daher verwendet `mudroom start` dasselbe erneut. Wie sich die Isolation vom VM-Backend unterscheidet, steht in der englischen README unter [Docker and Podman](README.md#docker-and-podman).

## Einschränkungen

- **Beim Backend apple werden die eigenen Dienste des Macs von einer Firewall in der VM blockiert, nicht vom Netzwerk.** Im gesperrten und im Offline-Modus erreicht die VM nur den Port des Proxys auf dem Mac (siehe [The firewall in the VM](README.md#the-firewall-in-the-vm) in der englischen README), und `network check` testet das. Die Regeln liegen im Kernel der VM, und der Agent kann sie nicht ändern. Alles auf deinem Mac aber, das `container exec` ausführen kann (jeder Prozess, der als du läuft), kann eine Root-Shell in der VM bekommen und sie entfernen, so wie es die VM auch anhalten könnte. Der Proxy selbst bleibt erreichbar und verbindet sich über `host.mudroom.internal` mit Ollama und LM Studio auf dem Mac, wenn lokale Modelle aktiviert sind. Im offenen Modus wird nichts gefiltert, daher kann die VM Dienste erreichen, die auf allen Schnittstellen des Macs lauschen. Bei Docker hat das interne Netzwerk keine Adresse auf dem Host, es gibt also nichts zu filtern, aber Container haben unter Linux eine schwächere Grenze. Ein Podman-Netzwerk hat unter Umständen eine; `network check` zeigt, ob der Host erreichbar ist.
- **Solange eine Sitzung läuft, liegen ihre Tokens und Schlüssel im Klartext auf der Platte.** Apples `container` speichert die Umgebung der Sitzung in einer `config.json` mit den Rechten 0644, und Docker zeigt sie in `docker inspect`. Siehe [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox) in der englischen README.
- Die Ausschlussliste vergleicht Namen, keine Inhalte. Ein Hardlink auf `.env` unter anderem Namen oder ein in `config.yml` eingefügter Schlüssel wird kopiert. Dateien außerhalb des Projekts, auf die ein Symlink zeigt, werden in beiden Fällen nicht kopiert, da Links nie verfolgt werden.
- Die Allowlist arbeitet mit Hostnamen. Ein erlaubter Host ist vollständig erlaubt: Mudroom schaut nicht in TLS hinein und kann deshalb nicht erkennen, welche API-Aufrufe der Agent macht oder was er hochlädt.
- Werkzeuge, die Proxy-Variablen ignorieren, scheitern im gesperrten Modus. Das ist beabsichtigt, aber manche Installer (und alles, was Raw-Sockets öffnet) brauchen für diesen Lauf ein auf offen gestelltes Projekt.
- Eine in einer Sitzung vorgenommene Anmeldung wird in das gemeinsame Konfigurationsverzeichnis des Agenten zurückgeführt und von späteren Sitzungen verwendet. Alles andere, was eine Sitzung in ihrer Kopie ändert (Einstellungen, Hooks, MCP-Server), wird verworfen.
- Snapshots überspringen unveränderte Verzeichnisbäume, indem sie Größe, Modus und mtime vergleichen. Eine Änderung, bei der Größe und mtime gleich bleiben, löst allein keinen Snapshot aus. Der Prüf-Diff vergleicht immer den Inhalt.
- Unter Linux und Windows gibt es keine Prüf-App. `mudroom review` ist ein Terminal-Bildschirm für Dateien, Diffs und einzelne Hunks; `mudroom hunks` und `apply --hunks` sind der skriptfähige Weg, Hunks zu übernehmen.
- Unter Windows haben Dateien keine Berechtigungsbits, die man prüfen könnte, die Claude-Anmeldung über die `claude`-CLI des Hosts ist noch nicht verfügbar, und Klone sind vollständige Kopien, solange das Projekt nicht auf ReFS liegt. Siehe [Windows](README.md#windows-1) in der englischen README.
- Die App ist ad-hoc signiert, nicht notarisiert. Was das beim Herunterladen bedeutet, steht oben unter „Installation“.

## Mitwirken

Fehlerberichte, Korrekturen an den Vergleichstabellen und Pull Requests sind willkommen. Öffne ein [Issue](https://github.com/Kernel-Hunter/mudroom/issues) für einen Fehler oder eine Idee. Für Code laufen `swift build` und `swift test` ohne VM unter macOS, Linux und Windows (siehe [Development](README.md#development) in der englischen README), und `mudroom network check` testet die Isolation in einer echten Sandbox.

Wenn dir Mudroom nützt, hilft ein Stern anderen, es zu finden.

Übersetzungen sind willkommen, ebenso Korrekturen von Muttersprachlern per Pull Request. Die englische README ist die Quelle.

## Lizenz

MIT. Siehe [LICENSE](LICENSE).

Entwickelt von [Karim Masmoudi](https://github.com/Kernel-Hunter). Meine anderen Projekte findest du auf [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/).
