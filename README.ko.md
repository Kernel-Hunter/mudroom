[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | **한국어** | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">웹사이트</a> ·
  <a href="README.md">전체 문서(영어)</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">릴리스</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> 요약 번역본입니다. 전체 내용과 기준이 되는 문서는 영어판 [README.md](README.md)입니다.

**Mudroom**은 Claude Code, Codex, Gemini CLI, opencode, Aider 같은 코딩 에이전트(또는 임의의 명령)를 프로젝트의 복제본에서 Linux 마이크로 VM 안에 실행하며, 네트워크는 허용한 호스트로만 나갈 수 있습니다. 에이전트가 끝나면 풀 리퀘스트처럼 변경 사항을 검토하고, 전부, 일부 파일, 일부 hunk를 적용하거나 아무것도 적용하지 않을 수 있으며, 적용한 뒤에도 되돌릴 수 있습니다. 클라우드 에이전트 샌드박스를 대신하는 무료 로컬 도구이며, 실제 폴더는 마운트되지 않습니다.

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33초, 소리 포함: 에이전트가 VM 안의 복제본을 편집하고, 허용한 호스트에만 접속하며, 고른 변경만 적용합니다.</sub></p>

> **상태:** 초기 프로토타입입니다. 거친 부분이 있을 수 있고, 호환되지 않는 변경이 생길 수 있습니다.

## 30초 만에 써 보기

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

적용하기 전까지 프로젝트는 건드리지 않으며, `mudroom undo last`로 되돌릴 수 있습니다. Linux, Windows 및 다른 설치 방법은 아래 "설치"를 참고하세요.

## 설치

Mac 앱과 CLI는 macOS 26 이상의 Apple silicon Mac에서 실행됩니다. Linux, Windows, Intel Mac에서는 Mudroom이 Docker 또는 Podman을 사용하는 CLI입니다.

### macOS

Homebrew를 쓰면 Apple의 `container` CLI도 함께 설치됩니다.

```sh
brew install --cask kernel-hunter/tap/mudroom
```

설치 스크립트를 쓸 수도 있습니다.

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

스크립트는 Apple silicon의 macOS 26 이상이 필요합니다. 최신 릴리스를 내려받고, 릴리스에 SHA-256이 게시되어 있으면 검증한 뒤, Mudroom.app을 /Applications에 둡니다(/Applications에 쓸 수 없으면 ~/Applications). `mudroom` 명령은 /opt/homebrew/bin, /usr/local/bin, ~/.local/bin 중 한 곳에 링크됩니다. sudo는 사용하지 않습니다. `MUDROOM_VERSION=0.1.1`을 설정하면 버전을 지정할 수 있습니다. Mudroom을 제거하려면 다음을 실행하세요(세션과 설정은 남습니다).

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

Mudroom은 ad-hoc 서명이며 공증(notarize)되지 않았습니다. 설치 스크립트와 Homebrew cask는 quarantine 플래그를 제거하므로 macOS에서 바로 열립니다. 브라우저에서 zip을 내려받았다면 "시스템 설정 > 개인정보 보호 및 보안 > 그래도 열기"를 사용하거나 `xattr -dr com.apple.quarantine /Applications/Mudroom.app`을 실행하세요.

Intel Mac에서는 CLI를 Docker 또는 Podman과 함께 사용하며, [소스에서 빌드](README.md#build-from-source)해야 합니다.

### Windows

CLI만 제공하며, x86_64 또는 arm64의 Windows 10/11을 지원합니다. [Scoop](https://scoop.sh)으로 설치합니다.

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

그다음 컨테이너 런타임을 설치합니다. WSL 2 백엔드(Linux 컨테이너, 기본값)를 사용하는 [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) 또는 Podman machine을 사용하는 [Podman](https://podman.io/docs/installation#windows)(`podman machine init` 후 `podman machine start`) 중 하나입니다. 에이전트 이미지를 한 번 빌드하고 네트워크를 확인합니다.

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

`mudroom`은 Windows Terminal이나 VT를 지원하는 콘솔에서 실행하세요. Scoop 없이 설치하는 방법(릴리스 zip)과 macOS, Linux와의 차이는 영어판 README의 [Install on Windows](README.md#install-on-windows)와 [Windows](README.md#windows-1)를 참고하세요.

### Linux

CLI만 제공하며, x86_64와 arm64를 지원하고 소스에서 빌드합니다. Swift 6.2 이상([swift.org/install](https://www.swift.org/install/))과 Docker Engine 또는 Podman이 필요합니다.

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## 빠른 시작

앱에서:

1. Mudroom을 열고 설정 창의 단계를 차례로 진행합니다. VM 런타임을 설치하고 시작하고, 에이전트 이미지를 빌드하고(몇 분, 한 번만), 에이전트에 로그인합니다.
2. New Session을 누르고 폴더와 에이전트를 고른 뒤 시작합니다.
3. 에이전트가 끝나면 Mudroom에서 diff를 검토하고 원하는 변경을 적용합니다.

터미널에서. Linux와 Windows에서도 같은 명령이 Docker를 쓰고, Docker가 없으면 Podman을 씁니다. `--backend`로 선택할 수 있습니다.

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

## 기능

코딩 에이전트는 권한 확인을 끄고 쓸 때 가장 잘 동작하는데, 그러면 사용자가 보지 않는 사이에 파일을 삭제하거나 어떤 호스트에든 접속할 수 있게 됩니다. Mudroom은 에이전트와 프로젝트 사이에 샌드박스와 검토 단계를 둡니다.

- **내 폴더는 그대로 유지됩니다.** 에이전트는 copy-on-write 복제본(APFS, 또는 btrfs와 XFS의 reflink)을 편집합니다. 추적되지 않는 파일과 무시된 파일도 포함되지만 `.env` 파일과 키는 제외됩니다. 프로젝트는 마운트되지 않습니다.
- **세션마다 VM 하나.** Apple의 `container`가 세션마다 가벼운 Linux VM을 하나씩 띄웁니다. Docker와 Podman도 쓸 수 있고, gVisor나 Kata가 있으면 함께 쓸 수 있습니다.
- **네트워크 허용 목록.** 기본적으로 잠겨 있어 DNS도 없고 바깥으로 나가는 경로도 없습니다. 유일한 출구는 사용자 컴퓨터의 프록시이며, 에이전트의 API 호스트와 사용자가 추가한 호스트만 통과시킵니다.
- **모든 연결의 기록.** 잠금 모드에서는 호스트, 포트, 바이트 수, 허용 또는 차단 여부, 그리고 샌드박스 안의 어느 프로그램이 연결을 열었는지(`git-remote-https`, `node`, `python3`)를 기록합니다.
- **키는 밖에 둡니다.** `.env` 파일, `*.pem`, SSH 키, `.netrc`는 기본적으로 에이전트의 복사본에서 제외됩니다. 목록은 프로젝트별로, 또는 `.mudroomignore`로 편집할 수 있습니다.
- **풀 리퀘스트처럼 검토.** 파일은 변경 유형별로 묶이고, unified 또는 side-by-side diff를 볼 수 있으며, 파일마다 hunk마다 체크박스가 있습니다. 시작 이후 사용자가 직접 한 수정은 표시되고 덮어쓰이지 않습니다.
- **되돌리기와 스냅샷.** 어떤 적용이든 한 번에 되돌릴 수 있으며, 도중에 중단된 적용도 마찬가지입니다. 5분마다 찍는 스냅샷으로 특정 시점 이후에 무엇이 바뀌었는지 볼 수 있습니다.
- **어떤 에이전트든, 내 로그인으로.** 설정이 끝난 에이전트가 다섯 개 있고, 임의의 명령도 실행할 수 있습니다. Claude 계정, 이미 가지고 있는 ChatGPT와 Google 로그인, API 키, 로컬 모델로 로그인할 수 있습니다.

## 다른 방식과의 비교

에이전트를 실행하는 일반적인 방식이 기본 설정에서 어떻게 다른지 정리했습니다.

| | 편집이 내 폴더에 반영되는 시점 | 네트워크 |
|---|---|---|
| 내 컴퓨터에서 실행하는 에이전트 | 즉시 | 내 컴퓨터가 닿는 모든 곳 |
| Dev container | 즉시 | 기본적으로 열려 있음 |
| 클라우드 샌드박스 | 내가 pull할 때 | 제공자에 따라 다름 |
| **Mudroom** | **내가 적용할 때** | **허용 목록, 모든 연결 기록** |

Dev container는 재현 가능한 툴체인을 제공하고, 클라우드 샌드박스는 내 컴퓨터를 쓰지 않고 여러 에이전트를 병렬로 실행합니다. Mudroom은 둘 다 하지 않습니다. 내 컴퓨터에서 실행되고, 검토 앱에는 macOS 26이 설치된 Mac이 필요하며, 에이전트 이미지는 `--image`로 직접 지정하지 않는 한 범용 이미지 하나입니다.

### 다른 에이전트 샌드박스

2026-09-30에 각 프로젝트의 문서와 대조해 확인했습니다. 바로잡을 내용이 있으면 알려 주세요.

- **Mudroom.** APFS 복제본 위의 Linux 마이크로 VM이며, 내 폴더는 마운트되지 않습니다. 에이전트가 쓴 내용은 파일별, hunk별 diff 검토를 거친 뒤 적용할 때 내 폴더에 반영되며 되돌릴 수 있습니다.
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/).** microVM이며, 기본적으로 내 폴더가 읽기/쓰기로 마운트되고, `--clone`을 쓰면 비공개 git 복제본을 사용합니다. 기본적으로 쓰기는 내 폴더에 즉시 반영되고, `--clone`에서는 fetch할 때 반영됩니다. 검토는 clone 모드에서 git으로 합니다.
- **[Apple의 `sandboxy` 예제](https://github.com/apple/containerization/tree/main/examples/sandboxy).** 내 폴더를 공유하는 Linux VM입니다. 쓰기는 즉시 반영되며 검토 단계가 없습니다.
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md).** 아무것도 마운트하지 않는 microVM입니다. 복사해 꺼낸 것만 내 폴더에 반영되며 검토 단계가 없습니다.
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing).** 실제 폴더를 쓰며 OS 수준의 제한이 있습니다(VM 없음). 쓰기는 즉시 반영되고, 권한을 건너뛰지 않으면 편집마다 확인을 묻습니다.

프로젝트가 git 저장소이고 git으로 검토해도 충분하다면 Docker Sandboxes의 `--clone` 모드가 꽤 비슷합니다. Mudroom은 추적되지 않는 파일과 무시된 파일, 저장소가 아닌 폴더도 다루며, 검토 화면과 적용별 되돌리기를 제공합니다.

## 동작 방식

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

1. Mudroom은 프로젝트를 두 번 복제합니다. `base/`는 출발점이고 `work/`는 에이전트가 편집하는 곳입니다. APFS에서는 파일이 바뀌기 전까지 복제본이 추가 디스크 공간을 쓰지 않습니다.
2. 에이전트는 `work/`만 들어 있는 자신의 VM(또는 컨테이너)에서 실행됩니다. 잠금 모드에서 유일한 출구는 프록시이며, 프록시는 모든 호스트를 프로젝트의 허용 목록과 대조하고 연결을 기록합니다.
3. 앱이나 터미널에서 `base/`와 `work/`를 비교해 고른 변경을 적용합니다. Mudroom은 프로젝트의 각 파일이 여전히 `base/`와 같은지 확인하므로 사용자가 직접 한 수정은 덮어쓰이지 않습니다. 어떤 적용이든 되돌릴 수 있습니다.

더 자세한 내용은 영어판 README의 [Under the hood](README.md#under-the-hood), [Network](README.md#network), [Review and apply](README.md#review-and-apply)를 참고하세요.

## 요구 사항

- **macOS 26+, Apple silicon:** 앱과 CLI. 샌드박스 백엔드는 `apple`(Apple의 `container`, 세션마다 VM 하나) 또는 `docker`/`podman`.
- **macOS 26+, Intel:** CLI만(소스에서 빌드), `docker` 또는 `podman`과 함께.
- **Linux x86_64 및 arm64:** CLI만(소스에서 빌드), `docker` 또는 `podman`과 함께.
- **Windows 10/11, x86_64 및 arm64:** CLI만([릴리스 zip](README.md#install-on-windows) 또는 소스에서 빌드), `docker`(Docker Desktop) 또는 `podman`(Podman machine)과 함께.

`apple` 백엔드에는 Apple의 [`container`](https://github.com/apple/container) CLI 버전 1.5 이상이 필요합니다. 설치되어 있지 않으면 setup이 Homebrew로 설치합니다.

CLI는 `--backend apple|docker|podman|auto`(또는 `MUDROOM_BACKEND`)로 백엔드를 고릅니다. 기본값인 `auto`는 Apple의 `container`가 설치된 macOS 26+ Apple silicon Mac에서는 그것을 쓰고, 그렇지 않으면 Docker, 그것도 없으면 Podman을 씁니다. 세션은 자신의 백엔드를 기억하므로 `mudroom start`는 같은 백엔드를 다시 사용합니다. VM 백엔드와 격리 수준이 어떻게 다른지는 영어판 README의 [Docker and Podman](README.md#docker-and-podman)을 참고하세요.

## 제한 사항

- **apple 백엔드에서는 Mac 자체의 서비스를 네트워크가 아니라 VM 안의 방화벽이 차단합니다.** 잠금 모드와 오프라인 모드에서 VM은 Mac의 프록시 포트에만 접근할 수 있으며(영어판 README의 [The firewall in the VM](README.md#the-firewall-in-the-vm) 참고) `network check`가 이를 테스트합니다. 규칙은 VM의 커널 안에 있어 에이전트가 바꿀 수 없지만, Mac에서 `container exec`를 실행할 수 있는 것(사용자 권한으로 실행되는 모든 프로세스)은 VM의 root 셸을 얻어 규칙을 제거할 수 있습니다. VM을 중지할 수 있는 것과 같습니다. 프록시 자체에는 여전히 접근할 수 있고, 로컬 모델이 켜져 있으면 프록시가 `host.mudroom.internal`을 통해 Mac의 Ollama와 LM Studio에 연결합니다. 열림 모드에서는 아무것도 필터링되지 않으므로, VM은 Mac의 모든 인터페이스에서 수신 중인 서비스에 접근할 수 있습니다. Docker에서는 내부 네트워크가 호스트에 주소를 갖지 않아 필터링할 것이 없지만, Linux에서는 컨테이너의 경계가 더 약합니다. Podman 네트워크에는 주소가 있을 수 있으며, 호스트에 닿는지는 `network check`가 보여 줍니다.
- **세션이 실행되는 동안 토큰과 키는 디스크에 평문으로 있습니다.** Apple의 `container`는 세션의 환경 변수를 0644 권한의 `config.json`에 보관하고, Docker는 `docker inspect`에 보여 줍니다. 영어판 README의 [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox)를 참고하세요.
- 제외 목록은 내용이 아니라 이름을 기준으로 일치시킵니다. 다른 이름으로 `.env`에 걸린 하드 링크나 `config.yml`에 붙여 넣은 키는 복사됩니다. 심볼릭 링크가 가리키는 프로젝트 밖의 파일은 링크를 따라가지 않으므로 어느 쪽이든 복사되지 않습니다.
- 허용 목록은 호스트 이름 기준으로 동작합니다. 허용된 호스트는 완전히 허용됩니다. Mudroom은 TLS 내부를 들여다보지 않으므로, 에이전트가 어떤 API를 호출하는지, 무엇을 업로드하는지는 알 수 없습니다.
- 프록시 변수를 무시하는 도구는 잠금 모드에서 실패합니다. 의도된 동작이지만, 일부 설치 프로그램(과 raw 소켓을 여는 모든 것)은 그 실행 동안 프로젝트를 열림으로 바꿔야 합니다.
- 세션에서 한 로그인은 에이전트의 공유 설정 디렉터리로 옮겨져 이후 세션에서 사용됩니다. 세션이 자신의 복사본에서 바꾼 나머지(설정, hook, MCP 서버)는 버려집니다.
- 스냅샷은 파일 크기, 모드, mtime을 비교해 바뀌지 않은 트리를 건너뜁니다. 크기와 mtime이 그대로인 편집은 그것만으로는 스냅샷을 만들지 않습니다. 검토 diff는 항상 내용을 비교합니다.
- Linux와 Windows에는 검토 앱이 없습니다. `mudroom review`는 파일, diff, 개별 hunk를 다루는 터미널 화면이고, `mudroom hunks`와 `apply --hunks`는 스크립트로 hunk를 적용하는 방법입니다.
- Windows에서는 파일에 검토할 권한 비트가 없고, 호스트의 `claude` CLI를 통한 Claude 로그인은 아직 지원되지 않으며, 프로젝트가 ReFS에 있지 않으면 복제본은 전체 복사입니다. 영어판 README의 [Windows](README.md#windows-1)를 참고하세요.
- 앱은 ad-hoc 서명이며 공증되지 않았습니다. 내려받을 때 그것이 무슨 의미인지는 위의 "설치"를 참고하세요.

## 기여하기

버그 보고, 비교 표 수정, 풀 리퀘스트를 환영합니다. 버그나 아이디어는 [이슈](https://github.com/Kernel-Hunter/mudroom/issues)로 남겨 주세요. 코드의 경우 `swift build`와 `swift test`는 macOS, Linux, Windows에서 VM 없이 실행되며(영어판 README의 [Development](README.md#development) 참고), `mudroom network check`는 실제 샌드박스에서 격리를 테스트합니다.

Mudroom이 도움이 되셨다면 스타를 눌러 주시면 다른 사람이 찾는 데 도움이 됩니다.

번역을 환영하며, 원어민의 수정도 풀 리퀘스트로 보내 주시면 감사하겠습니다. 영어판 README가 원본입니다.

## 라이선스

MIT. [LICENSE](LICENSE)를 참고하세요.

만든 사람은 [Karim Masmoudi](https://github.com/Kernel-Hunter)입니다. 다른 프로젝트는 [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/)에 있습니다.
