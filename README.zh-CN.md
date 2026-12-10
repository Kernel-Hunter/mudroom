[English](README.md) | **简体中文** | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">官网</a> ·
  <a href="README.md">完整文档（英文）</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">发行版</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> 精简版翻译。英文 [README.md](README.md) 才是完整且具有权威性的版本。

**Mudroom** 会在一个 Linux 微型虚拟机里，对你项目的克隆副本运行 Claude Code、Codex、Gemini CLI、opencode、Aider 等编程智能体（或任意命令），网络只能访问你允许的主机。智能体完成后，你像审查 pull request 一样查看它的改动：可以全部应用、只应用部分文件、只应用部分 hunk，或者一个都不应用，之后还能撤销任何一次应用。它是云端智能体沙箱的免费本地替代方案，你的真实文件夹不会被挂载。

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33 秒，带声音：智能体在虚拟机里编辑克隆副本，只能访问你允许的主机，最后由你决定应用哪些改动。</sub></p>

> **状态：** 早期原型。可能有不完善之处，也可能出现不兼容的变更。

## 30 秒上手

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

在你应用之前，项目不会被改动，`mudroom undo last` 可以撤销。Linux、Windows 和其他安装方式见下面的“安装”。

## 安装

Mac 应用和 CLI 可在 macOS 26 或更高版本的 Apple silicon Mac 上运行。在 Linux、Windows 和 Intel Mac 上，Mudroom 是使用 Docker 或 Podman 的 CLI。

### macOS

用 Homebrew 安装，同时会安装 Apple 的 `container` CLI：

```sh
brew install --cask kernel-hunter/tap/mudroom
```

或者使用安装脚本：

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

安装脚本要求 Apple silicon 上的 macOS 26 或更高版本。它会下载最新发行版，在发行版提供 SHA-256 时进行校验，把 Mudroom.app 放进 /Applications（如果 /Applications 不可写，则放进 ~/Applications），并把 `mudroom` 命令链接到 /opt/homebrew/bin、/usr/local/bin 或 ~/.local/bin。它不使用 sudo。设置 `MUDROOM_VERSION=0.1.1` 可以指定版本。要卸载 Mudroom（你的会话和设置会保留）：

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

Mudroom 使用 ad-hoc 签名，没有经过公证（notarize）。安装脚本和 Homebrew cask 会移除隔离标记，所以 macOS 可以直接打开它。如果你在浏览器里下载 zip，请使用“系统设置 > 隐私与安全性 > 仍要打开”，或者运行 `xattr -dr com.apple.quarantine /Applications/Mudroom.app`。

在 Intel Mac 上，CLI 配合 Docker 或 Podman 使用，需要[从源码构建](README.md#build-from-source)。

### Windows

仅提供 CLI，支持 x86_64 或 arm64 的 Windows 10/11。用 [Scoop](https://scoop.sh) 安装：

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

然后安装容器运行时：使用 WSL 2 后端（Linux 容器，默认）的 [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/)，或者带 Podman machine 的 [Podman](https://podman.io/docs/installation#windows)（先 `podman machine init`，再 `podman machine start`）。构建一次智能体镜像并检查网络：

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

请在 Windows Terminal 或任何支持 VT 的控制台里运行 `mudroom`。不使用 Scoop 的安装方式（发行版 zip）以及与 macOS、Linux 的差异，见英文 README 的 [Install on Windows](README.md#install-on-windows) 和 [Windows](README.md#windows-1)。

### Linux

仅提供 CLI，支持 x86_64 和 arm64，需要从源码构建。你需要 Swift 6.2 或更高版本（[swift.org/install](https://www.swift.org/install/)）以及 Docker Engine 或 Podman。

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## 快速开始

在应用里：

1. 打开 Mudroom，完成“设置”窗口里的步骤：安装并启动虚拟机运行时，构建智能体镜像（需要几分钟，只需一次），并登录一个智能体。
2. 点击“新建会话”，选择文件夹和智能体，然后开始。
3. 智能体完成后，在 Mudroom 里查看 diff，并应用你想要的改动。

在终端里。在 Linux 和 Windows 上，同样的命令使用 Docker，没有 Docker 时使用 Podman；可以用 `--backend` 指定。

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

## 功能

编程智能体在关闭权限确认时效果最好，但这也意味着它们可能在你不注意时删除文件，或者访问任何主机。Mudroom 在智能体和你的项目之间放了一个沙箱和一个审查步骤。

- **你的文件夹保持原样。** 智能体编辑的是写时复制的克隆副本（APFS，或 btrfs 和 XFS 上的 reflink），包含未跟踪和被忽略的文件，但不含 `.env` 文件和密钥。你的项目从不被挂载。
- **每个会话一个虚拟机。** Apple 的 `container` 为每个会话启动一个轻量级 Linux 虚拟机。也支持 Docker 和 Podman，如果你安装了 gVisor 或 Kata 也可以搭配使用。
- **网络允许列表。** 默认锁定：没有 DNS，也没有出站路由。唯一的出口是你本机上的一个代理，它只放行智能体的 API 主机以及你添加的主机。
- **记录每一次连接。** 在锁定模式下：主机、端口、字节数、已允许或已拦截，以及沙箱里是哪个程序发起的连接（`git-remote-https`、`node`、`python3`）。
- **密钥留在外面。** `.env` 文件、`*.pem`、SSH 密钥和 `.netrc` 默认不会进入智能体的副本。可以按项目修改这个列表，或者使用 `.mudroomignore`。
- **像 pull request 一样审查。** 文件按改动类型分组，支持统一或并排的 diff，每个文件和每个 hunk 都有复选框。会话开始后你自己做的修改会被标记出来，绝不会被覆盖。
- **撤销与快照。** 任何一次应用都可以一步撤销，即使应用到一半被中断也可以。每 5 分钟生成一次快照，可以查看任意时间点之后发生了什么变化。
- **任意智能体，用你自己的登录。** 内置设置好五个智能体，也可以运行任意命令。可以用你的 Claude 账号、已有的 ChatGPT 和 Google 登录、API 密钥或本地模型登录。

## 与其他方案的比较

常见的几种运行智能体的方式，在默认配置下的区别：

| | 改动何时进入你的文件夹 | 网络 |
|---|---|---|
| 直接在你的机器上运行智能体 | 立即 | 你的机器能访问的任何地址 |
| Dev container | 立即 | 默认开放 |
| 云端沙箱 | 当你拉取它们时 | 取决于服务商 |
| **Mudroom** | **当你应用它们时** | **允许列表，每个连接都有记录** |

Dev container 提供可复现的工具链，云端沙箱可以并行运行许多智能体而不占用你的机器。Mudroom 两者都不做：它在你自己的电脑上运行，审查应用需要 macOS 26 的 Mac，而且智能体镜像是一个通用镜像，除非你用 `--image` 传入自己的镜像。

### 其他智能体沙箱

已于 2026-09-30 对照各项目的文档核对过。欢迎指正。

- **Mudroom。** Linux 微型虚拟机，使用 APFS 克隆；你的文件夹从不被挂载。智能体的写入在你应用之后才进入你的文件夹，应用前会按文件和 hunk 进行 diff 审查，并可撤销。
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/)。** microVM，默认以读写方式挂载你的文件夹，也可以用 `--clone` 使用私有的 git 克隆。默认情况下写入立即进入你的文件夹；使用 `--clone` 时，则在你 fetch 的时候进入。在克隆模式下，审查通过 git 进行。
- **[Apple 的 `sandboxy` 示例](https://github.com/apple/containerization/tree/main/examples/sandboxy)。** Linux 虚拟机，共享你的文件夹。写入立即生效，没有审查步骤。
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md)。** 不挂载任何内容的 microVM。只有你复制出来的内容才会进入你的文件夹，没有审查步骤。
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing)。** 使用你的真实文件夹，带有操作系统层面的限制（没有虚拟机）。写入立即生效，除非跳过权限确认，否则每次编辑都会提示。

如果你的项目是 git 仓库，并且乐于用 git 来审查，Docker Sandboxes 的 `--clone` 模式已经很接近。Mudroom 还涵盖未跟踪和被忽略的文件，以及不是仓库的文件夹，并提供审查界面和针对每次应用的撤销。

## 工作原理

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

1. Mudroom 会把项目克隆两份：`base/` 是起点，`work/` 是智能体编辑的内容。在 APFS 上，文件没有变化之前克隆不占用额外磁盘。
2. 智能体在自己的虚拟机（或容器）里运行，里面只有 `work/`。在锁定模式下，它唯一的出口是代理，代理会按项目的允许列表检查每个主机，并记录连接。
3. 你在应用或终端里对比 `base/` 和 `work/`，应用你选中的内容。Mudroom 会检查你项目里的每个文件是否仍与 `base/` 一致，所以你自己的修改不会被覆盖。任何一次应用都可以撤销。

更多细节见英文 README 的 [Under the hood](README.md#under-the-hood)、[Network](README.md#network) 和 [Review and apply](README.md#review-and-apply)。

## 系统要求

- **macOS 26+，Apple silicon：** 应用和 CLI。沙箱后端可用 `apple`（Apple 的 `container`，每个会话一个虚拟机），或 `docker`/`podman`。
- **macOS 26+，Intel：** 仅 CLI（从源码构建），搭配 `docker` 或 `podman`。
- **Linux x86_64 和 arm64：** 仅 CLI（从源码构建），搭配 `docker` 或 `podman`。
- **Windows 10/11，x86_64 和 arm64：** 仅 CLI（[发行版 zip](README.md#install-on-windows)或从源码构建），搭配 `docker`（Docker Desktop）或 `podman`（Podman machine）。

`apple` 后端需要 Apple 的 [`container`](https://github.com/apple/container) CLI，版本 1.5 或更高。如果你没有安装，setup 会用 Homebrew 安装它。

CLI 通过 `--backend apple|docker|podman|auto`（或 `MUDROOM_BACKEND`）选择后端。默认的 `auto` 会在安装了 Apple `container` 的、macOS 26+ 的 Apple silicon Mac 上使用它，否则使用 Docker，再否则使用 Podman。会话会记住自己的后端，所以 `mudroom start` 会再次使用同一个后端。隔离性与虚拟机后端有何不同，见英文 README 的 [Docker and Podman](README.md#docker-and-podman)。

## 限制

- **使用 apple 后端时，Mac 自身的服务是由虚拟机内部的防火墙拦截的，而不是由网络拦截。** 在锁定和离线模式下，虚拟机只能访问 Mac 上代理的端口（见英文 README 的 [The firewall in the VM](README.md#the-firewall-in-the-vm)），`network check` 会测试这一点。规则位于虚拟机的内核里，智能体无法修改，但你 Mac 上任何能运行 `container exec` 的程序（任何以你的身份运行的进程）都可以获得虚拟机的 root shell 并移除这些规则，就像它可以停止虚拟机一样。代理本身仍然可以访问，而且在启用本地模型时，它通过 `host.mudroom.internal` 连接到 Mac 上的 Ollama 和 LM Studio。在开放模式下不做任何过滤，所以虚拟机可以访问监听在 Mac 所有网络接口上的服务。使用 Docker 时，内部网络在主机上没有地址，因此没有什么需要过滤，但容器在 Linux 上的边界较弱。Podman 网络可能有地址；`network check` 会显示主机是否可达。
- **会话运行期间，它的令牌和密钥以明文保存在磁盘上。** Apple 的 `container` 把会话的环境变量保存在权限为 0644 的 `config.json` 里，Docker 会在 `docker inspect` 中显示它们。见英文 README 的 [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox)。
- 排除列表匹配的是名称，而不是内容。以其他名称指向 `.env` 的硬链接，或者粘贴进 `config.yml` 的密钥，都会被复制。符号链接指向的项目之外的文件无论如何都不会被复制，因为链接从不会被跟随。
- 允许列表基于主机名。被允许的主机是完全被允许的：Mudroom 不检查 TLS 内部，所以无法知道智能体调用了哪些 API，也无法知道它上传了什么。
- 忽略代理环境变量的工具在锁定模式下会失败。这是有意为之，但有些安装程序（以及任何打开原始套接字的程序）需要为这次运行把项目切换到开放模式。
- 在会话里完成的登录会被带回智能体共享的配置目录，供之后的会话使用。会话在它自己的副本里做的其他所有改动（设置、hooks、MCP 服务器）都会被丢弃。
- 快照通过比较文件大小、模式和 mtime 来跳过未变化的目录树。如果一次编辑后大小和 mtime 都没变，它本身不会触发快照。审查 diff 则始终比较内容。
- Linux 和 Windows 上没有审查应用。`mudroom review` 是用于查看文件、diff 和单个 hunk 的终端界面；`mudroom hunks` 和 `apply --hunks` 是可脚本化的 hunk 应用方式。
- 在 Windows 上，文件没有可供审查的权限位，通过主机的 `claude` CLI 登录 Claude 暂时不可用，而且除非项目位于 ReFS 上，克隆都是完整复制。见英文 README 的 [Windows](README.md#windows-1)。
- 应用使用 ad-hoc 签名，没有经过公证。下载时这意味着什么，见上面的“安装”。

## 参与贡献

欢迎提交 bug 报告、对比表的更正和 pull request。bug 或想法请提交 [issue](https://github.com/Kernel-Hunter/mudroom/issues)。对于代码，`swift build` 和 `swift test` 在 macOS、Linux 和 Windows 上都不需要虚拟机即可运行（见英文 README 的 [Development](README.md#development)），`mudroom network check` 会在真实沙箱上测试隔离。

如果 Mudroom 对你有用，点一个 star 能帮助更多人发现它。

欢迎参与翻译，也欢迎母语者通过 pull request 提出更正。英文 README 是源文档。

## 许可证

MIT。见 [LICENSE](LICENSE)。

作者 [Karim Masmoudi](https://github.com/Kernel-Hunter)。我的其他项目在 [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/)。
