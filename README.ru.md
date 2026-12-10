[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | **Русский** | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">Сайт</a> ·
  <a href="README.md">Полная документация (на английском)</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">Релизы</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> Сокращённый перевод. Полной и основной версией является английский [README.md](README.md).

**Mudroom** запускает coding-агентов, таких как Claude Code, Codex, Gemini CLI, opencode и Aider (или любую команду), на клоне вашего проекта внутри микро-ВМ с Linux. Доступ к сети ограничен хостами, которые вы разрешили. Когда агент закончит, вы просматриваете его изменения как pull request: применяете всё, часть файлов, часть hunk-ов или ничего, а любое применение позже можно отменить. Это бесплатная локальная альтернатива облачным песочницам для агентов, а ваша настоящая папка никогда не монтируется.

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33 секунды, со звуком: агент правит клон в ВМ, достаёт только до разрешённых хостов, а вы применяете то, что выберете.</sub></p>

> **Статус:** ранний прототип. Возможны шероховатости и изменения, ломающие совместимость.

## Попробуйте за 30 секунд

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

Ваш проект не затрагивается, пока вы не примените изменения, а `mudroom undo last` возвращает всё назад. Linux, Windows и другие способы установки описаны ниже, в разделе «Установка».

## Установка

Приложение для Mac и CLI работают на Mac с Apple silicon и macOS 26 или новее. На Linux, Windows и Mac с процессором Intel Mudroom представляет собой CLI, которая использует Docker или Podman.

### macOS

Через Homebrew, который заодно устанавливает Apple `container` CLI:

```sh
brew install --cask kernel-hunter/tap/mudroom
```

Или с помощью установочного скрипта:

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

Скрипту нужна macOS 26 или новее на Apple silicon. Он скачивает последний релиз, проверяет его SHA-256, если релиз его публикует, кладёт Mudroom.app в /Applications (или в ~/Applications, если в /Applications нельзя писать) и добавляет ссылку на команду `mudroom` в /opt/homebrew/bin, /usr/local/bin или ~/.local/bin. Sudo он не использует. Чтобы выбрать версию, задайте `MUDROOM_VERSION=0.1.1`. Чтобы удалить Mudroom (ваши сессии и настройки останутся):

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

Mudroom подписан ad-hoc и не нотаризован. Установочный скрипт и cask Homebrew снимают флаг карантина, поэтому macOS его открывает. Если вы скачали zip в браузере, воспользуйтесь пунктом «Системные настройки > Конфиденциальность и безопасность > Всё равно открыть» или выполните `xattr -dr com.apple.quarantine /Applications/Mudroom.app`.

На Mac с процессором Intel CLI работает с Docker или Podman; [соберите её из исходников](README.md#build-from-source).

### Windows

Только CLI, Windows 10/11 на x86_64 или arm64. Через [Scoop](https://scoop.sh):

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

Затем установите среду выполнения контейнеров: [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) с бэкендом WSL 2 (контейнеры Linux, по умолчанию) или [Podman](https://podman.io/docs/installation#windows) с Podman machine (`podman machine init`, затем `podman machine start`). Один раз соберите образ агента и проверьте сеть:

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

Запускайте `mudroom` из Windows Terminal или любой консоли с поддержкой VT. Установка без Scoop (zip из релиза) и отличия от macOS и Linux описаны в разделах [Install on Windows](README.md#install-on-windows) и [Windows](README.md#windows-1) английского README.

### Linux

Только CLI, x86_64 и arm64, сборка из исходников. Нужны Swift 6.2 или новее ([swift.org/install](https://www.swift.org/install/)) и Docker Engine или Podman.

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## Быстрый старт

В приложении:

1. Откройте Mudroom и пройдите окно настройки: установите и запустите среду выполнения ВМ, соберите образ агента (несколько минут, один раз) и войдите в аккаунт агента.
2. Нажмите New Session, выберите папку и агента и запустите.
3. Когда агент закончит, просмотрите diff в Mudroom и примените то, что нужно.

Из терминала. На Linux и Windows те же команды используют Docker, а если его нет, то Podman; выбрать можно через `--backend`.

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

## Возможности

Coding-агенты работают лучше всего с отключёнными запросами разрешений, а это значит, что они могут удалять файлы или обращаться к любому хосту, пока вы не смотрите. Mudroom ставит между агентом и вашим проектом песочницу и этап проверки.

- **Ваша папка остаётся нетронутой.** Агент правит клон с copy-on-write (APFS или reflink на btrfs и XFS), включая неотслеживаемые и игнорируемые файлы, но без файлов `.env` и ключей. Ваш проект никогда не монтируется.
- **Отдельная ВМ на каждую сессию.** Apple `container` запускает для каждой сессии одну лёгкую ВМ с Linux. Docker и Podman тоже работают, с gVisor или Kata, если они у вас есть.
- **Список разрешённых хостов.** По умолчанию всё закрыто: ни DNS, ни маршрута наружу. Единственный выход проходит через прокси на вашем компьютере, который пропускает хосты API самого агента и те, что вы добавили.
- **Журнал каждого соединения.** В режиме locked: хост, порт, объём в байтах, разрешено или заблокировано, и какая программа в песочнице его открыла (`git-remote-https`, `node`, `python3`).
- **Ключи остаются снаружи.** Файлы `.env`, `*.pem`, ключи SSH и `.netrc` по умолчанию не попадают в копию агента. Список можно менять для каждого проекта или через `.mudroomignore`.
- **Проверка как у pull request.** Файлы сгруппированы по типу изменения, есть unified и side-by-side diff, а также флажок на каждый файл и на каждый hunk. Ваши собственные правки с начала сессии помечаются и никогда не перезаписываются.
- **Отмена и снимки.** Любое применение можно отменить одним шагом, даже прерванное на середине. Снимки, которые делаются каждые 5 минут, показывают, что изменилось после любого момента.
- **Любой агент, с вашим входом.** Пять агентов уже настроены, либо можно запустить любую команду. Входите через аккаунт Claude, через уже имеющиеся входы ChatGPT и Google, по ключам API или с локальными моделями.

## Сравнение с другими способами

Чем отличаются обычные способы запуска агента при настройках по умолчанию:

| | Когда правки попадают в вашу папку | Сеть |
|---|---|---|
| Агент на вашем компьютере | Сразу | Всё, до чего достаёт ваш компьютер |
| Dev container | Сразу | По умолчанию открыта |
| Облачная песочница | Когда вы их забираете | Зависит от провайдера |
| **Mudroom** | **Когда вы их применяете** | **Список разрешённых, каждое соединение в журнале** |

Dev container даёт воспроизводимый набор инструментов, а облачная песочница запускает много агентов параллельно, не нагружая ваш компьютер. Mudroom не делает ни того, ни другого: он работает на вашем собственном компьютере, приложению для проверки нужен Mac с macOS 26, а образ агента один, универсальный, если вы не передадите свой через `--image`.

### Другие песочницы для агентов

Проверено по документации каждого проекта 2026-09-30. Поправки приветствуются.

- **Mudroom.** Микро-ВМ с Linux на клоне APFS; ваша папка никогда не монтируется. Записи агента попадают в вашу папку, когда вы их применяете, после проверки diff по файлам и по hunk-ам, с возможностью отмены.
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/).** microVM, ваша папка по умолчанию монтируется на чтение и запись, либо приватный git-клон с `--clone`. По умолчанию записи попадают в вашу папку сразу, с `--clone` когда вы делаете fetch. Проверка идёт через git, в режиме клона.
- **[Пример `sandboxy` от Apple](https://github.com/apple/containerization/tree/main/examples/sandboxy).** Виртуальная машина Linux с общей папкой. Записи попадают сразу, этапа проверки нет.
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md).** microVM, в которую ничего не смонтировано. В вашу папку попадает только то, что вы скопируете наружу, этапа проверки нет.
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing).** Ваша настоящая папка, ограничения на уровне ОС (без ВМ). Записи попадают сразу, с запросом на каждую правку, если вы не отключите разрешения.

Если ваш проект является git-репозиторием и вас устраивает проверка через git, режим `--clone` в Docker Sandboxes подходит довольно близко. Mudroom дополнительно охватывает неотслеживаемые и игнорируемые файлы, а также папки, не являющиеся репозиториями, и даёт экран проверки и отмену каждого применения.

## Как это работает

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

1. Mudroom клонирует проект дважды: `base/` это отправная точка, а `work/` то, что правит агент. На APFS клоны не занимают дополнительного места на диске, пока файлы не изменятся.
2. Агент работает в собственной ВМ (или контейнере), внутри которой есть только `work/`. В режиме locked его единственный выход проходит через прокси, который сверяет каждый хост со списком разрешённых для проекта и записывает соединение в журнал.
3. Вы сравниваете `base/` и `work/` в приложении или в терминале и применяете выбранное. Mudroom проверяет, что каждый файл в вашем проекте всё ещё совпадает с `base/`, поэтому ваши собственные правки никогда не перезаписываются. Любое применение можно отменить.

Подробнее в разделах [Under the hood](README.md#under-the-hood), [Network](README.md#network) и [Review and apply](README.md#review-and-apply) английского README.

## Требования

- **macOS 26+, Apple silicon:** приложение и CLI. Бэкенд песочницы `apple` (Apple `container`, одна ВМ на сессию) либо `docker`/`podman`.
- **macOS 26+, Intel:** только CLI (сборка из исходников), с `docker` или `podman`.
- **Linux x86_64 и arm64:** только CLI (сборка из исходников), с `docker` или `podman`.
- **Windows 10/11, x86_64 и arm64:** только CLI ([zip из релиза](README.md#install-on-windows) или сборка из исходников), с `docker` (Docker Desktop) или `podman` (Podman machine).

Бэкенду `apple` нужна Apple [`container`](https://github.com/apple/container) CLI версии 1.5 или новее. Setup установит её через Homebrew, если её у вас нет.

CLI выбирает бэкенд через `--backend apple|docker|podman|auto` (или `MUDROOM_BACKEND`). Значение `auto`, используемое по умолчанию, берёт Apple `container` на Mac с Apple silicon и macOS 26+, где он установлен, иначе Docker, иначе Podman. Сессия запоминает свой бэкенд, поэтому `mudroom start` снова использует тот же. Чем изоляция отличается от бэкенда с ВМ, описано в разделе [Docker and Podman](README.md#docker-and-podman) английского README.

## Ограничения

- **С бэкендом apple службы самого Mac блокирует межсетевой экран внутри ВМ, а не сеть.** В режимах locked и offline ВМ достаёт только до порта прокси на Mac (см. [The firewall in the VM](README.md#the-firewall-in-the-vm) в английском README), и `network check` это проверяет. Правила находятся в ядре ВМ, и агент не может их изменить, но всё на вашем Mac, что может выполнить `container exec` (любой процесс, запущенный от вашего имени), может получить root-оболочку в ВМ и убрать их, так же как может остановить ВМ. Сам прокси остаётся доступным и через `host.mudroom.internal` подключается к Ollama и LM Studio на Mac, когда включены локальные модели. В режиме open ничего не фильтруется, поэтому ВМ достаёт до служб, слушающих на всех интерфейсах Mac. С Docker у внутренней сети нет адреса на хосте, так что фильтровать нечего, но у контейнеров на Linux граница слабее. У сети Podman адрес может быть; `network check` показывает, доступен ли хост.
- **Пока сессия работает, её токены и ключи лежат на диске в открытом виде.** Apple `container` хранит окружение сессии в `config.json` с правами 0644, а Docker показывает его в `docker inspect`. См. [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox) в английском README.
- Список исключений сопоставляет имена, а не содержимое. Жёсткая ссылка на `.env` под другим именем или ключ, вставленный в `config.yml`, будут скопированы. Файлы вне проекта, на которые указывает симлинк, в любом случае не копируются, потому что ссылки никогда не разворачиваются.
- Список разрешённых работает с именами хостов. Разрешённый хост разрешён полностью: Mudroom не заглядывает внутрь TLS, поэтому не может определить, какие вызовы API делает агент и что он загружает.
- Инструменты, которые игнорируют переменные прокси, в режиме locked не работают. Так и задумано, но некоторым установщикам (и всему, что открывает raw-сокеты) потребуется на время этого запуска переключить проект в open.
- Вход, выполненный внутри сессии, переносится обратно в общий каталог конфигурации агента и используется в последующих сессиях. Всё остальное, что сессия меняет в своей копии (настройки, hooks, серверы MCP), отбрасывается.
- Снимки пропускают неизменившиеся деревья, сравнивая размер, режим и mtime. Правка, при которой размер и mtime остаются теми же, сама по себе снимок не вызывает. Diff при проверке всегда сравнивает содержимое.
- На Linux и Windows нет приложения для проверки. `mudroom review` это экран терминала для файлов, diff-ов и отдельных hunk-ов; `mudroom hunks` и `apply --hunks` позволяют применять hunk-и из скриптов.
- В Windows у файлов нет битов прав доступа, которые можно проверять, вход в Claude через `claude` CLI хоста пока недоступен, а клоны являются полными копиями, если проект не на ReFS. См. [Windows](README.md#windows-1) в английском README.
- Приложение подписано ad-hoc и не нотаризовано. Что это означает при скачивании, см. выше в разделе «Установка».

## Участие в проекте

Отчёты об ошибках, исправления в таблицах сравнения и pull request-ы приветствуются. Для ошибки или идеи откройте [issue](https://github.com/Kernel-Hunter/mudroom/issues). Для кода `swift build` и `swift test` работают без ВМ на macOS, Linux и Windows (см. [Development](README.md#development) в английском README), а `mudroom network check` проверяет изоляцию на настоящей песочнице.

Если Mudroom вам полезен, звёздочка поможет другим его найти.

Переводы приветствуются, как и исправления от носителей языка через pull request. Источником служит английский README.

## Лицензия

MIT. См. [LICENSE](LICENSE).

Автор: [Karim Masmoudi](https://github.com/Kernel-Hunter). Другие мои проекты находятся на [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/).
