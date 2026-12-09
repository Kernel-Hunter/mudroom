[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | **Português (Brasil)** | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | [العربية](README.ar.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">Site</a> ·
  <a href="README.md">Documentação completa (em inglês)</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">Releases</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> Tradução resumida. O [README.md](README.md) em inglês é a versão completa e a de referência.

O **Mudroom** executa agentes de programação como Claude Code, Codex, Gemini CLI, opencode e Aider (ou qualquer comando) em um clone do seu projeto, dentro de uma micro-VM Linux, com acesso à rede limitado aos hosts que você permitir. Quando o agente termina, você revisa as mudanças como num pull request: aplica tudo, só alguns arquivos, só alguns hunks ou nada, e pode desfazer qualquer aplicação depois. É uma alternativa local e gratuita aos sandboxes de agentes na nuvem, e a sua pasta real nunca é montada.

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33 segundos, com som: o agente edita um clone em uma VM, só alcança os hosts que você permite e você aplica o que escolher.</sub></p>

> **Status:** protótipo inicial. Espere arestas e mudanças que quebram compatibilidade.

## Experimente em 30 segundos

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

Seu projeto não é tocado até você aplicar, e `mudroom undo last` desfaz. Linux, Windows e outras opções de instalação estão abaixo, em "Instalação".

## Instalação

O app para Mac e a CLI rodam em Macs com Apple silicon e macOS 26 ou posterior. No Linux, no Windows e em Macs com Intel, o Mudroom é uma CLI que usa Docker ou Podman.

### macOS

Com o Homebrew, que também instala a CLI `container` da Apple:

```sh
brew install --cask kernel-hunter/tap/mudroom
```

Ou com o script de instalação:

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

O script exige macOS 26 ou posterior em Apple silicon. Ele baixa a versão mais recente, confere o SHA-256 quando a release publica um, coloca o Mudroom.app em /Applications (ou em ~/Applications se /Applications não permitir escrita) e cria um link do comando `mudroom` em /opt/homebrew/bin, /usr/local/bin ou ~/.local/bin. Não usa sudo. Defina `MUDROOM_VERSION=0.1.1` para escolher uma versão. Para remover o Mudroom (suas sessões e configurações permanecem):

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

O Mudroom tem assinatura ad-hoc e não é notarizado. O script de instalação e o cask do Homebrew removem o sinalizador de quarentena, então o macOS o abre normalmente. Se você baixar o zip pelo navegador, use Ajustes do Sistema > Privacidade e Segurança > Abrir Mesmo Assim, ou execute `xattr -dr com.apple.quarantine /Applications/Mudroom.app`.

Em um Mac com Intel, a CLI funciona com Docker ou Podman; [compile a partir do código-fonte](README.md#build-from-source).

### Windows

Somente CLI, Windows 10/11 em x86_64 ou arm64. Com o [Scoop](https://scoop.sh):

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

Depois instale um runtime de contêineres: o [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) com o backend WSL 2 (contêineres Linux, o padrão) ou o [Podman](https://podman.io/docs/installation#windows) com uma Podman machine (`podman machine init` e depois `podman machine start`). Gere a imagem do agente uma vez e verifique a rede:

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

Execute `mudroom` no Windows Terminal ou em qualquer console com suporte a VT. Para instalar sem o Scoop (zip da release) e ver o que muda em relação ao macOS e ao Linux, consulte [Install on Windows](README.md#install-on-windows) e [Windows](README.md#windows-1) no README em inglês.

### Linux

Somente CLI, x86_64 e arm64, compilada a partir do código-fonte. Você precisa do Swift 6.2 ou posterior ([swift.org/install](https://www.swift.org/install/)) e do Docker Engine ou do Podman.

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## Início rápido

No app:

1. Abra o Mudroom e percorra a janela de configuração: instale e inicie o runtime de VM, gere a imagem do agente (alguns minutos, uma única vez) e faça login em um agente.
2. Clique em New Session, escolha uma pasta e um agente e comece.
3. Quando o agente terminar, revise o diff no Mudroom e aplique o que quiser.

Em um terminal. No Linux e no Windows, os mesmos comandos usam o Docker, ou o Podman quando o Docker não está presente; `--backend` permite escolher.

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

## Recursos

Agentes de programação funcionam melhor com os pedidos de permissão desativados, e isso significa que eles podem apagar arquivos ou alcançar qualquer host sem você ver. O Mudroom coloca um sandbox e uma etapa de revisão entre o agente e o seu projeto.

- **Sua pasta fica intacta.** O agente edita um clone copy-on-write (APFS, ou um reflink em btrfs e XFS), incluindo arquivos não rastreados e ignorados, menos os arquivos `.env` e as chaves. Seu projeto nunca é montado.
- **Uma VM por sessão.** O `container` da Apple inicia uma VM Linux leve para cada sessão. Docker e Podman também funcionam, com gVisor ou Kata se você os tiver.
- **Lista de hosts permitidos.** Bloqueada por padrão: sem DNS e sem rota de saída. A única saída é um proxy na sua máquina que deixa passar os hosts de API do agente e os que você adicionar.
- **Um registro de cada conexão.** No modo bloqueado: host, porta, bytes, permitida ou bloqueada, e qual programa do sandbox a abriu (`git-remote-https`, `node`, `python3`).
- **As chaves ficam de fora.** Arquivos `.env`, `*.pem`, chaves SSH e `.netrc` ficam fora da cópia do agente por padrão. Edite a lista por projeto ou com um `.mudroomignore`.
- **Revisão como num pull request.** Arquivos agrupados por tipo de mudança, diffs unificados ou lado a lado, e uma caixa de seleção por arquivo e por hunk. Suas próprias edições desde o início são sinalizadas e nunca sobrescritas.
- **Desfazer e snapshots.** Qualquer aplicação pode ser desfeita em um passo, mesmo uma interrompida no meio. Snapshots tirados a cada 5 minutos mostram o que mudou depois de qualquer ponto.
- **Qualquer agente, com o seu login.** Cinco agentes já configurados, ou qualquer comando. Faça login com a sua conta Claude, com os logins do ChatGPT e do Google que você já tem, com chaves de API ou com modelos locais.

## Comparação com outras opções

Como as formas usuais de executar um agente se diferenciam, na configuração padrão:

| | As edições chegam à sua pasta | Rede |
|---|---|---|
| Agente na sua máquina | Imediatamente | Tudo o que a sua máquina alcança |
| Dev container | Imediatamente | Aberta por padrão |
| Sandbox na nuvem | Quando você as baixa | Depende do provedor |
| **Mudroom** | **Quando você as aplica** | **Lista de permitidos, cada conexão registrada** |

Um dev container dá uma toolchain reproduzível, e um sandbox na nuvem executa muitos agentes em paralelo sem usar a sua máquina. O Mudroom não faz nenhuma das duas coisas: roda no seu próprio computador, o app de revisão exige um Mac com macOS 26 e a imagem do agente é uma imagem de uso geral, a menos que você passe a sua com `--image`.

### Outros sandboxes de agentes

Conferido com a documentação de cada projeto em 2026-09-30. Correções são bem-vindas.

- **Mudroom.** Micro-VM Linux, sobre um clone APFS; sua pasta nunca é montada. O que o agente escreve chega à sua pasta quando você aplica, depois de uma revisão do diff por arquivo e por hunk, com opção de desfazer.
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/).** Uma microVM, com a sua pasta montada em leitura e escrita por padrão, ou um clone git privado com `--clone`. As escritas chegam à sua pasta imediatamente por padrão; com `--clone`, quando você faz fetch. A revisão passa pelo git, no modo clone.
- **[O exemplo `sandboxy` da Apple](https://github.com/apple/containerization/tree/main/examples/sandboxy).** Uma VM Linux com a sua pasta compartilhada. As escritas chegam imediatamente, sem etapa de revisão.
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md).** Uma microVM sem nada montado. Só o que você copia para fora chega à sua pasta, sem etapa de revisão.
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing).** Sua pasta real, com limites no nível do sistema operacional (sem VM). As escritas chegam imediatamente, com confirmação a cada edição, a menos que você pule as permissões.

Se o seu projeto é um repositório git e você se contenta em revisar com git, o modo `--clone` do Docker Sandboxes chega perto. O Mudroom também cobre arquivos não rastreados e ignorados e pastas que não são repositórios, e oferece uma tela de revisão e desfazer por aplicação.

## Como funciona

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

1. O Mudroom clona o projeto duas vezes: `base/` é o ponto de partida e `work/` é o que o agente edita. No APFS, os clones não ocupam espaço extra em disco até que os arquivos mudem.
2. O agente roda em uma VM (ou contêiner) própria, com apenas `work/` dentro. No modo bloqueado, a única saída é o proxy, que confere cada host com a lista de permitidos do projeto e registra a conexão.
3. Você revisa `base/` contra `work/` no app ou no terminal e aplica o que escolher. O Mudroom verifica se cada arquivo do seu projeto ainda corresponde a `base/`, então suas próprias edições nunca são sobrescritas. Qualquer aplicação pode ser desfeita.

Mais detalhes em [Under the hood](README.md#under-the-hood), [Network](README.md#network) e [Review and apply](README.md#review-and-apply) no README em inglês.

## Requisitos

- **macOS 26+, Apple silicon:** app e CLI. Backend de sandbox `apple` (o `container` da Apple, uma VM por sessão), ou `docker`/`podman`.
- **macOS 26+, Intel:** somente CLI (compilada a partir do código-fonte), com `docker` ou `podman`.
- **Linux x86_64 e arm64:** somente CLI (compilada a partir do código-fonte), com `docker` ou `podman`.
- **Windows 10/11, x86_64 e arm64:** somente CLI ([zip da release](README.md#install-on-windows) ou compilada a partir do código-fonte), com `docker` (Docker Desktop) ou `podman` (Podman machine).

O backend `apple` exige a CLI [`container`](https://github.com/apple/container) da Apple, versão 1.5 ou posterior. O setup a instala com o Homebrew se você não a tiver.

A CLI escolhe um backend com `--backend apple|docker|podman|auto` (ou `MUDROOM_BACKEND`). O `auto`, que é o padrão, usa o `container` da Apple em um Mac com Apple silicon e macOS 26+ onde ele esteja instalado; caso contrário, o Docker; caso contrário, o Podman. Uma sessão lembra o seu backend, então `mudroom start` usa o mesmo de novo. Em [Docker and Podman](README.md#docker-and-podman), no README em inglês, está como o isolamento difere do backend de VM.

## Limitações

- **Com o backend apple, os serviços do próprio Mac são bloqueados por um firewall dentro da VM, não pela rede.** Nos modos bloqueado e offline, a VM só alcança a porta do proxy no Mac (veja [The firewall in the VM](README.md#the-firewall-in-the-vm) no README em inglês), e `network check` testa isso. As regras ficam no kernel da VM e o agente não pode alterá-las, mas qualquer coisa no seu Mac que consiga executar `container exec` (qualquer processo rodando como você) pode obter um shell root na VM e removê-las, assim como poderia parar a VM. O proxy em si continua acessível e, por meio de `host.mudroom.internal`, conecta-se ao Ollama e ao LM Studio no Mac quando os modelos locais estão ativados. No modo aberto nada é filtrado, então a VM alcança serviços que escutam em todas as interfaces do Mac. Com o Docker, a rede interna não tem endereço no host, então não há nada a filtrar, mas os contêineres têm um limite mais fraco no Linux. Uma rede do Podman pode ter um; `network check` mostra se o host é alcançável.
- **Enquanto uma sessão roda, seus tokens e chaves ficam em disco em texto simples.** O `container` da Apple guarda o ambiente da sessão em um `config.json` com permissão 0644, e o Docker o mostra em `docker inspect`. Veja [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox) no README em inglês.
- A lista de exclusão compara nomes, não conteúdo. Um hard link para `.env` com outro nome, ou uma chave colada em `config.yml`, é copiado. Arquivos fora do projeto para os quais um link simbólico aponta também não são copiados em nenhum caso, já que os links nunca são seguidos.
- A lista de permitidos trabalha com nomes de host. Um host permitido é permitido por completo: o Mudroom não olha dentro do TLS, então não sabe quais chamadas de API o agente faz nem o que ele envia.
- Ferramentas que ignoram as variáveis de proxy falham no modo bloqueado. É o comportamento pretendido, mas alguns instaladores (e qualquer coisa que abra sockets raw) vão precisar que o projeto seja colocado como aberto nessa execução.
- Um login feito em uma sessão é levado de volta ao diretório de configuração compartilhado do agente e usado pelas sessões seguintes. Todo o resto que uma sessão altera na sua cópia (configurações, hooks, servidores MCP) é descartado.
- Os snapshots pulam árvores sem mudanças comparando tamanho, modo e mtime. Uma edição que mantém o mesmo tamanho e o mesmo mtime não dispara um snapshot por si só. O diff de revisão sempre compara o conteúdo.
- Não há app de revisão no Linux nem no Windows. `mudroom review` é uma tela de terminal para arquivos, diffs e hunks individuais; `mudroom hunks` e `apply --hunks` são a forma de aplicar hunks por script.
- No Windows, os arquivos não têm bits de permissão para revisar, o login do Claude pela CLI `claude` do host ainda não está disponível e os clones são cópias completas, a menos que o projeto esteja em ReFS. Veja [Windows](README.md#windows-1) no README em inglês.
- O app tem assinatura ad-hoc e não é notarizado. Veja "Instalação" acima para saber o que isso significa ao baixá-lo.

## Contribuindo

Relatos de bugs, correções nas tabelas de comparação e pull requests são bem-vindos. Abra uma [issue](https://github.com/Kernel-Hunter/mudroom/issues) para um bug ou uma ideia. Para código, `swift build` e `swift test` rodam sem VM no macOS, no Linux e no Windows (veja [Development](README.md#development) no README em inglês), e `mudroom network check` testa o isolamento em um sandbox real.

Se o Mudroom for útil para você, uma estrela ajuda outras pessoas a encontrá-lo.

Traduções são bem-vindas, e correções de falantes nativos também, por pull request. O README em inglês é a fonte.

## Licença

MIT. Veja [LICENSE](LICENSE).

Criado por [Karim Masmoudi](https://github.com/Kernel-Hunter). Meus outros projetos estão em [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/).
