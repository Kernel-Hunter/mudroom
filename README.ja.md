[English](README.md) | [简体中文](README.zh-CN.md) | **日本語** | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">Webサイト</a> ·
  <a href="README.md">完全版ドキュメント（英語）</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">リリース</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> 抄訳です。完全で正式な内容は英語版の [README.md](README.md) です。

**Mudroom** は、Claude Code、Codex、Gemini CLI、opencode、Aider などのコーディングエージェント（または任意のコマンド）を、プロジェクトのクローンに対して Linux のマイクロ VM 内で実行します。ネットワークは許可したホストにしか届きません。エージェントが終わったら、プルリクエストのように変更をレビューし、すべて、一部のファイル、一部のハンク、または何も適用しない、を選べます。適用したあとから取り消すこともできます。クラウド型エージェントサンドボックスの無料のローカル代替で、本物のフォルダはマウントされません。

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33秒、音声あり。エージェントが VM 内のクローンを編集し、許可したホストにだけ接続し、選んだ変更だけを適用します。</sub></p>

> **ステータス:** 初期のプロトタイプです。粗い部分や、互換性のない変更があるかもしれません。

## 30秒で試す

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

適用するまでプロジェクトには手が加わりません。`mudroom undo last` で元に戻せます。Linux、Windows、その他のインストール方法は下の「インストール」を参照してください。

## インストール

Mac アプリと CLI は、macOS 26 以降の Apple silicon Mac で動作します。Linux、Windows、Intel Mac では、Mudroom は Docker または Podman を使う CLI になります。

### macOS

Homebrew を使う場合は次のとおりです。Apple の `container` CLI も一緒にインストールされます。

```sh
brew install --cask kernel-hunter/tap/mudroom
```

インストールスクリプトを使う場合は次のとおりです。

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

スクリプトには Apple silicon 上の macOS 26 以降が必要です。最新のリリースをダウンロードし、リリースに SHA-256 が公開されていればそれを検証し、Mudroom.app を /Applications に置きます（/Applications に書き込めない場合は ~/Applications）。`mudroom` コマンドは /opt/homebrew/bin、/usr/local/bin、~/.local/bin のいずれかにリンクされます。sudo は使いません。`MUDROOM_VERSION=0.1.1` を設定するとバージョンを指定できます。Mudroom を削除するには次のようにします（セッションと設定は残ります）。

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

Mudroom は ad-hoc 署名で、公証（notarize）はされていません。インストールスクリプトと Homebrew の cask は quarantine フラグを外すので、macOS でそのまま開けます。ブラウザで zip をダウンロードした場合は、「システム設定 > プライバシーとセキュリティ > このまま開く」を使うか、`xattr -dr com.apple.quarantine /Applications/Mudroom.app` を実行してください。

Intel Mac では、CLI を Docker または Podman と組み合わせて使います。[ソースからビルド](README.md#build-from-source)してください。

### Windows

CLI のみ。x86_64 または arm64 の Windows 10/11 が対象です。[Scoop](https://scoop.sh) でインストールします。

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

次にコンテナランタイムをインストールします。WSL 2 バックエンド（Linux コンテナ、デフォルト）の [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/)、または Podman machine を使う [Podman](https://podman.io/docs/installation#windows)（`podman machine init` のあとに `podman machine start`）のどちらかです。エージェントイメージを一度ビルドし、ネットワークを確認します。

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

`mudroom` は Windows Terminal など、VT に対応したコンソールで実行してください。Scoop を使わない方法（リリースの zip）や、macOS・Linux との違いは、英語版 README の [Install on Windows](README.md#install-on-windows) と [Windows](README.md#windows-1) を参照してください。

### Linux

CLI のみ。x86_64 と arm64 に対応し、ソースからビルドします。Swift 6.2 以降（[swift.org/install](https://www.swift.org/install/)）と、Docker Engine または Podman が必要です。

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## クイックスタート

アプリの場合:

1. Mudroom を開き、セットアップ画面を順に進めます。VM ランタイムのインストールと起動、エージェントイメージのビルド（数分、一度だけ）、エージェントへのサインインです。
2. 「New Session」をクリックし、フォルダとエージェントを選んで開始します。
3. エージェントが終わったら、Mudroom で diff を確認し、必要な変更を適用します。

ターミナルの場合。Linux と Windows でも同じコマンドを使います。Docker を使い、Docker がなければ Podman を使います。`--backend` で選べます。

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

## 機能

コーディングエージェントは権限の確認を切ったときに最も力を発揮しますが、そうすると、目を離している間にファイルを削除したり、任意のホストに接続したりできてしまいます。Mudroom は、エージェントとプロジェクトの間にサンドボックスとレビューの手順を置きます。

- **フォルダには触れません。** エージェントはコピーオンライトのクローン（APFS、または btrfs と XFS の reflink）を編集します。追跡されていないファイルや無視されたファイルも含まれますが、`.env` ファイルと鍵は除かれます。プロジェクトがマウントされることはありません。
- **セッションごとに VM。** Apple の `container` が、セッションごとに軽量な Linux VM を1つ起動します。Docker と Podman も使え、gVisor や Kata があればそれも使えます。
- **ネットワークの許可リスト。** デフォルトではロックされ、DNS もなく、外へのルートもありません。唯一の出口はお使いのマシン上のプロキシで、エージェントの API ホストと、追加したホストだけを通します。
- **すべての接続のログ。** ロックモードでは、ホスト、ポート、バイト数、許可かブロックか、そしてサンドボックス内のどのプログラムが開いたか（`git-remote-https`、`node`、`python3`）を記録します。
- **鍵は持ち込まない。** `.env` ファイル、`*.pem`、SSH 鍵、`.netrc` は、デフォルトでエージェントのコピーから除外されます。リストはプロジェクトごとに、または `.mudroomignore` で編集できます。
- **プルリクエストのようにレビュー。** ファイルは変更の種類ごとにまとめられ、unified と side-by-side の diff を切り替えられ、ファイルごとにもハンクごとにもチェックボックスがあります。開始後にあなた自身が行った編集にはフラグが付き、上書きされません。
- **取り消しとスナップショット。** どの適用も1ステップで取り消せます。途中で止まった適用も同様です。5分ごとに取るスナップショットで、ある時点以降に何が変わったかを確認できます。
- **どのエージェントでも、あなたのサインインで。** 設定済みのエージェントが5つあり、任意のコマンドも実行できます。Claude アカウント、すでにお持ちの ChatGPT や Google のログイン、API キー、ローカルモデルでサインインできます。

## 他の方法との比較

エージェントを動かす一般的な方法の、デフォルト設定での違いです。

| | 編集が自分のフォルダに届くとき | ネットワーク |
|---|---|---|
| 自分のマシン上のエージェント | すぐに | マシンが到達できるすべて |
| Dev container | すぐに | デフォルトでオープン |
| クラウドサンドボックス | 自分で pull したとき | プロバイダーによる |
| **Mudroom** | **自分で適用したとき** | **許可リスト、すべての接続を記録** |

Dev container は再現可能なツールチェーンを提供し、クラウドサンドボックスは自分のマシンを使わずに多数のエージェントを並列で動かせます。Mudroom はどちらもしません。自分のコンピュータ上で動き、レビューアプリには macOS 26 の Mac が必要で、エージェントイメージは `--image` で自分のものを渡さない限り、汎用の1種類です。

### 他のエージェントサンドボックス

2026-09-30 時点で、各プロジェクトのドキュメントと照合しました。誤りがあればご指摘ください。

- **Mudroom。** APFS のクローン上の Linux マイクロ VM で、フォルダはマウントされません。エージェントの書き込みは、ファイル単位・ハンク単位の diff レビューのあとで適用したときに初めてフォルダに届き、取り消せます。
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/)。** microVM で、デフォルトではフォルダが読み書き可能でマウントされます。`--clone` を使うとプライベートな git クローンになります。デフォルトでは書き込みがすぐにフォルダに届き、`--clone` では fetch したときに届きます。レビューはクローンモードで git を通じて行います。
- **[Apple の `sandboxy` サンプル](https://github.com/apple/containerization/tree/main/examples/sandboxy)。** フォルダを共有した Linux VM です。書き込みはすぐに反映され、レビューの手順はありません。
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md)。** 何もマウントしない microVM です。コピーして取り出したものだけがフォルダに届き、レビューの手順はありません。
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing)。** 本物のフォルダを使い、OS レベルの制限があります（VM なし）。書き込みはすぐに反映され、権限をスキップしない限り編集ごとに確認が入ります。

プロジェクトが git リポジトリで、git でのレビューで十分なら、Docker Sandboxes の `--clone` モードがかなり近い選択肢です。Mudroom は、追跡されていないファイルや無視されたファイル、リポジトリではないフォルダにも対応し、レビュー画面と適用ごとの取り消しがあります。

## 仕組み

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

1. Mudroom はプロジェクトを2つクローンします。`base/` が出発点で、`work/` がエージェントの編集対象です。APFS では、ファイルが変わるまでクローンは追加のディスク容量を使いません。
2. エージェントは専用の VM（またはコンテナ）で動き、中には `work/` だけがあります。ロックモードでは、外への道はプロキシだけで、プロキシはすべてのホストをプロジェクトの許可リストと照合し、接続を記録します。
3. アプリまたはターミナルで `base/` と `work/` を比べ、選んだ変更を適用します。Mudroom は、プロジェクト内の各ファイルが `base/` と一致していることを確認するので、あなた自身の編集が上書きされることはありません。どの適用も取り消せます。

詳細は、英語版 README の [Under the hood](README.md#under-the-hood)、[Network](README.md#network)、[Review and apply](README.md#review-and-apply) を参照してください。

## 動作要件

- **macOS 26+、Apple silicon:** アプリと CLI。サンドボックスのバックエンドは `apple`（Apple の `container`、セッションごとに1つの VM）、または `docker`/`podman`。
- **macOS 26+、Intel:** CLI のみ（ソースからビルド）。`docker` または `podman` を使います。
- **Linux x86_64 と arm64:** CLI のみ（ソースからビルド）。`docker` または `podman` を使います。
- **Windows 10/11、x86_64 と arm64:** CLI のみ（[リリースの zip](README.md#install-on-windows)またはソースからビルド）。`docker`（Docker Desktop）または `podman`（Podman machine）を使います。

`apple` バックエンドには、Apple の [`container`](https://github.com/apple/container) CLI のバージョン 1.5 以降が必要です。インストールされていなければ、setup が Homebrew でインストールします。

CLI は `--backend apple|docker|podman|auto`（または `MUDROOM_BACKEND`）でバックエンドを選びます。デフォルトの `auto` は、Apple の `container` がインストールされた macOS 26+ の Apple silicon Mac ではそれを使い、それ以外では Docker、さらにそれがなければ Podman を使います。セッションは自分のバックエンドを記憶しているため、`mudroom start` は同じバックエンドを再び使います。VM バックエンドとの分離の違いは、英語版 README の [Docker and Podman](README.md#docker-and-podman) を参照してください。

## 制限事項

- **apple バックエンドでは、Mac 自身のサービスはネットワークではなく、VM 内のファイアウォールによってブロックされます。** ロックモードとオフラインモードでは、VM から到達できるのは Mac 上のプロキシのポートだけで（英語版 README の [The firewall in the VM](README.md#the-firewall-in-the-vm) を参照）、`network check` がそれをテストします。ルールは VM のカーネル内にあり、エージェントは変更できません。ただし、Mac 上で `container exec` を実行できるもの（あなたとして動くあらゆるプロセス）は、VM で root シェルを得てルールを削除できます。VM を停止できるのと同じです。プロキシ自体には引き続き到達でき、ローカルモデルが有効なときは、プロキシが `host.mudroom.internal` を通じて Mac 上の Ollama と LM Studio に接続します。オープンモードでは何もフィルタされないため、VM は Mac のすべてのインターフェースで待ち受けているサービスに到達できます。Docker では、内部ネットワークにホスト上のアドレスがないためフィルタするものがありませんが、Linux ではコンテナの境界が弱くなります。Podman のネットワークにはアドレスがある場合があります。ホストに到達できるかどうかは `network check` で確認できます。
- **セッションの実行中、そのトークンと鍵はディスク上に平文で置かれます。** Apple の `container` はセッションの環境変数を 0644 の `config.json` に保持し、Docker は `docker inspect` で表示します。英語版 README の [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox) を参照してください。
- 除外リストが照合するのは名前であり、内容ではありません。別の名前の `.env` へのハードリンクや、`config.yml` に貼り付けた鍵はコピーされます。シンボリックリンクが指すプロジェクト外のファイルは、リンクをたどらないため、どちらにしてもコピーされません。
- 許可リストはホスト名で動作します。許可したホストは完全に許可されます。Mudroom は TLS の中身を見ないため、エージェントがどの API を呼んでいるか、何をアップロードしているかは分かりません。
- プロキシ用の環境変数を無視するツールは、ロックモードでは失敗します。これは意図した動作ですが、一部のインストーラー（や、raw ソケットを開くもの）では、その実行のためだけにプロジェクトをオープンに切り替える必要があります。
- セッション内で行ったサインインは、エージェントの共有設定ディレクトリに持ち帰られ、以降のセッションで使われます。セッションがそのコピーで行ったそれ以外の変更（設定、フック、MCP サーバー）は破棄されます。
- スナップショットは、ファイルサイズ、モード、mtime を比較して、変更のないツリーをスキップします。サイズと mtime が同じままの編集は、それだけではスナップショットのきっかけになりません。レビューの diff は常に内容を比較します。
- Linux と Windows にはレビューアプリがありません。`mudroom review` は、ファイル、diff、個々のハンクを扱うターミナル画面で、`mudroom hunks` と `apply --hunks` がスクリプトからハンクを適用する方法です。
- Windows では、ファイルにレビューできるパーミッションビットがなく、ホストの `claude` CLI 経由の Claude サインインはまだ使えず、プロジェクトが ReFS 上にない限りクローンは完全なコピーになります。英語版 README の [Windows](README.md#windows-1) を参照してください。
- アプリは ad-hoc 署名で、公証はされていません。ダウンロード時にそれが何を意味するかは、上の「インストール」を参照してください。

## コントリビュート

バグ報告、比較表の訂正、プルリクエストを歓迎します。バグやアイデアは [issue](https://github.com/Kernel-Hunter/mudroom/issues) で報告してください。コードについては、`swift build` と `swift test` が macOS、Linux、Windows で VM なしで動きます（英語版 README の [Development](README.md#development) を参照）。`mudroom network check` は実際のサンドボックスで分離をテストします。

Mudroom が役に立ったら、スターを付けてもらえると、ほかの人が見つけやすくなります。

翻訳を歓迎します。ネイティブスピーカーの方からの訂正も、プルリクエストで歓迎します。英語版 README が原文です。

## ライセンス

MIT。[LICENSE](LICENSE) を参照してください。

作者は [Karim Masmoudi](https://github.com/Kernel-Hunter) です。ほかのプロジェクトは [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/) にあります。
