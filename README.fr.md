[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | **Français** | [العربية](README.ar.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/mudroom-banner-dark.png">
  <img alt="Mudroom: run coding agents in a sandbox and review their changes before they touch your project" src="docs/assets/mudroom-banner-light.png">
</picture>

<p align="center">
  <a href="https://kernel-hunter.github.io/mudroom/">Site web</a> ·
  <a href="README.md">Documentation complète (en anglais)</a> ·
  <a href="https://github.com/Kernel-Hunter/mudroom/releases">Versions</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/Kernel-Hunter/mudroom?color=17647d"></a>
  <a href="https://github.com/Kernel-Hunter/mudroom/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Kernel-Hunter/mudroom?color=17647d"></a>
</p>

> Traduction condensée. Le [README.md](README.md) en anglais est la version complète et la référence.

**Mudroom** exécute des agents de programmation comme Claude Code, Codex, Gemini CLI, opencode et Aider (ou n'importe quelle commande) sur un clone de votre projet, dans une micro-VM Linux, avec un accès réseau limité aux hôtes que vous autorisez. Quand l'agent a terminé, vous relisez ses changements comme une pull request : vous appliquez tout, seulement certains fichiers, seulement certains hunks, ou rien, et vous pouvez annuler n'importe quelle application plus tard. C'est une alternative locale et gratuite aux bacs à sable d'agents dans le cloud, et votre vrai dossier n'est jamais monté.

https://github.com/user-attachments/assets/ff599cbc-fbd9-4c8f-801d-fd2e52ccb0c6

<p align="center"><sub>33 secondes, avec le son : l'agent modifie un clone dans une VM, n'atteint que les hôtes que vous autorisez, et vous appliquez ce que vous choisissez.</sub></p>

> **Statut :** prototype précoce. Attendez-vous à des aspérités et à des changements incompatibles.

## Essayez en 30 secondes

```sh
brew install --cask kernel-hunter/tap/mudroom   # Mac, Apple silicon
mudroom setup                                   # once: VM runtime, agent image, sign-in
mudroom run ~/code/myapp -- claude              # the agent works on a clone, in a VM
mudroom review last                             # pick files or hunks, press x to apply
```

Votre projet n'est pas touché tant que vous n'appliquez pas, et `mudroom undo last` le rétablit. Linux, Windows et les autres options d'installation se trouvent plus bas, dans « Installation ».

## Installation

L'application Mac et la CLI fonctionnent sur les Mac Apple silicon avec macOS 26 ou plus récent. Sous Linux, Windows et sur les Mac Intel, Mudroom est une CLI qui utilise Docker ou Podman.

### macOS

Avec Homebrew, qui installe aussi la CLI `container` d'Apple :

```sh
brew install --cask kernel-hunter/tap/mudroom
```

Ou avec le script d'installation :

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh
```

Le script exige macOS 26 ou plus récent sur Apple silicon. Il télécharge la dernière version, vérifie son SHA-256 lorsque la version en publie un, place Mudroom.app dans /Applications (ou dans ~/Applications si /Applications n'est pas accessible en écriture) et crée un lien vers la commande `mudroom` dans /opt/homebrew/bin, /usr/local/bin ou ~/.local/bin. Il n'utilise pas sudo. Définissez `MUDROOM_VERSION=0.1.1` pour choisir une version. Pour supprimer Mudroom (vos sessions et réglages restent) :

```sh
curl -fsSL https://raw.githubusercontent.com/Kernel-Hunter/mudroom/main/install.sh | sh -s -- --uninstall
```

Mudroom est signé ad-hoc et non notarisé. Le script d'installation et le cask Homebrew retirent l'indicateur de quarantaine, si bien que macOS l'ouvre. Si vous téléchargez le zip depuis un navigateur, utilisez Réglages Système > Confidentialité et sécurité > Ouvrir quand même, ou exécutez `xattr -dr com.apple.quarantine /Applications/Mudroom.app`.

Sur un Mac Intel, la CLI fonctionne avec Docker ou Podman ; [compilez-la depuis les sources](README.md#build-from-source).

### Windows

CLI uniquement, Windows 10/11 sur x86_64 ou arm64. Avec [Scoop](https://scoop.sh) :

```powershell
scoop bucket add kernel-hunter https://github.com/Kernel-Hunter/scoop-bucket
scoop install mudroom
```

Installez ensuite un runtime de conteneurs : [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) avec le backend WSL 2 (conteneurs Linux, par défaut) ou [Podman](https://podman.io/docs/installation#windows) avec une Podman machine (`podman machine init`, puis `podman machine start`). Construisez l'image de l'agent une fois et vérifiez le réseau :

```powershell
mudroom image build --backend docker      # or --backend podman
mudroom network check --backend docker
```

Lancez `mudroom` depuis Windows Terminal ou n'importe quelle console prenant en charge VT. Pour l'installation sans Scoop (zip de la version) et les différences avec macOS et Linux, voir [Install on Windows](README.md#install-on-windows) et [Windows](README.md#windows-1) dans le README en anglais.

### Linux

CLI uniquement, x86_64 et arm64, compilée depuis les sources. Il vous faut Swift 6.2 ou plus récent ([swift.org/install](https://www.swift.org/install/)) et Docker Engine ou Podman.

```sh
git clone https://github.com/Kernel-Hunter/mudroom
cd mudroom
swift build -c release
cp .build/release/mudroom /usr/local/bin/   # or anywhere on your PATH
mudroom image build --backend docker        # or --backend podman, once
mudroom network check --backend docker      # see what the sandbox can reach
```

## Démarrage rapide

Dans l'application :

1. Ouvrez Mudroom et parcourez la fenêtre de configuration : installez et démarrez le runtime de VM, construisez l'image de l'agent (quelques minutes, une seule fois) et connectez un agent.
2. Cliquez sur New Session, choisissez un dossier et un agent, puis lancez.
3. Quand l'agent a terminé, relisez le diff dans Mudroom et appliquez ce que vous voulez.

Depuis un terminal. Sous Linux et Windows, les mêmes commandes utilisent Docker, ou Podman si Docker est absent ; `--backend` permet d'en choisir un.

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

## Fonctionnalités

Les agents de programmation travaillent mieux sans demandes d'autorisation, ce qui veut dire qu'ils peuvent supprimer des fichiers ou joindre n'importe quel hôte pendant que vous ne regardez pas. Mudroom place un bac à sable et une étape de relecture entre l'agent et votre projet.

- **Votre dossier reste intact.** L'agent modifie un clone copy-on-write (APFS, ou un reflink sur btrfs et XFS), fichiers non suivis et ignorés compris, mais sans les fichiers `.env` ni les clés. Votre projet n'est jamais monté.
- **Une VM par session.** Le `container` d'Apple démarre une VM Linux légère pour chaque session. Docker et Podman fonctionnent aussi, avec gVisor ou Kata si vous les avez.
- **Liste d'hôtes autorisés.** Verrouillé par défaut : pas de DNS et aucune route vers l'extérieur. La seule sortie est un proxy sur votre machine, qui laisse passer les hôtes d'API de l'agent et ceux que vous ajoutez.
- **Un journal de chaque connexion.** En mode verrouillé : hôte, port, octets, autorisée ou bloquée, et quel programme du bac à sable l'a ouverte (`git-remote-https`, `node`, `python3`).
- **Les clés restent dehors.** Les fichiers `.env`, `*.pem`, les clés SSH et `.netrc` sont exclus de la copie de l'agent par défaut. Modifiez la liste par projet ou avec un `.mudroomignore`.
- **Relecture comme une pull request.** Fichiers regroupés par type de changement, diffs unifiés ou côte à côte, une case à cocher par fichier et par hunk. Vos propres modifications depuis le début sont signalées et jamais écrasées.
- **Annulation et instantanés.** N'importe quelle application peut être annulée en une étape, même une interrompue en cours de route. Les instantanés pris toutes les 5 minutes montrent ce qui a changé après un point donné.
- **N'importe quel agent, avec votre connexion.** Cinq agents sont préconfigurés, ou n'importe quelle commande. Connectez-vous avec votre compte Claude, les connexions ChatGPT et Google que vous avez déjà, des clés d'API ou des modèles locaux.

## Comparaison avec d'autres approches

En quoi les façons habituelles d'exécuter un agent diffèrent, dans leur configuration par défaut :

| | Les modifications atteignent votre dossier | Réseau |
|---|---|---|
| Agent sur votre machine | Immédiatement | Tout ce que votre machine atteint |
| Dev container | Immédiatement | Ouvert par défaut |
| Bac à sable cloud | Quand vous les récupérez | Dépend du fournisseur |
| **Mudroom** | **Quand vous les appliquez** | **Liste d'hôtes autorisés, chaque connexion journalisée** |

Un dev container fournit une chaîne d'outils reproductible, et un bac à sable cloud exécute de nombreux agents en parallèle sans solliciter votre machine. Mudroom ne fait ni l'un ni l'autre : il s'exécute sur votre propre ordinateur, l'application de relecture demande un Mac sous macOS 26, et l'image de l'agent est une image généraliste, sauf si vous passez la vôtre avec `--image`.

### Autres bacs à sable pour agents

Vérifié dans la documentation de chaque projet le 2026-09-30. Les corrections sont les bienvenues.

- **Mudroom.** Micro-VM Linux sur un clone APFS ; votre dossier n'est jamais monté. Les écritures de l'agent atteignent votre dossier quand vous les appliquez, après une relecture du diff par fichier et par hunk, avec annulation possible.
- **[Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/).** Une microVM, avec votre dossier monté en lecture-écriture par défaut, ou un clone git privé avec `--clone`. Les écritures atteignent votre dossier immédiatement par défaut ; avec `--clone`, quand vous faites un fetch. La relecture passe par git, en mode clone.
- **[L'exemple `sandboxy` d'Apple](https://github.com/apple/containerization/tree/main/examples/sandboxy).** Une VM Linux avec votre dossier partagé. Les écritures sont immédiates, sans étape de relecture.
- **[ArcBox](https://github.com/arcboxlabs/arcbox/blob/master/docs/agent-sandbox.md).** Une microVM où rien n'est monté. Seul ce que vous copiez vers l'extérieur atteint votre dossier, sans étape de relecture.
- **[Claude Code sandboxing](https://code.claude.com/docs/en/sandboxing).** Votre vrai dossier, avec des limites au niveau du système d'exploitation (pas de VM). Les écritures sont immédiates, avec une demande à chaque modification sauf si vous ignorez les autorisations.

Si votre projet est un dépôt git et que vous êtes à l'aise pour relire avec git, le mode `--clone` de Docker Sandboxes s'en approche. Mudroom couvre aussi les fichiers non suivis et ignorés ainsi que les dossiers qui ne sont pas des dépôts, et offre un écran de relecture et une annulation par application.

## Comment ça marche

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

1. Mudroom clone le projet deux fois : `base/` est le point de départ et `work/` est ce que l'agent modifie. Sous APFS, les clones n'occupent pas d'espace disque supplémentaire tant que les fichiers ne changent pas.
2. L'agent s'exécute dans sa propre VM (ou son conteneur), avec seulement `work/` à l'intérieur. En mode verrouillé, sa seule sortie est le proxy, qui vérifie chaque hôte par rapport à la liste d'hôtes autorisés du projet et journalise la connexion.
3. Vous comparez `base/` et `work/` dans l'application ou le terminal et appliquez ce que vous choisissez. Mudroom vérifie que chaque fichier de votre projet correspond toujours à `base/`, si bien que vos propres modifications ne sont jamais écrasées. N'importe quelle application peut être annulée.

Plus de détails dans [Under the hood](README.md#under-the-hood), [Network](README.md#network) et [Review and apply](README.md#review-and-apply) du README en anglais.

## Prérequis

- **macOS 26+, Apple silicon :** application et CLI. Backend de bac à sable `apple` (le `container` d'Apple, une VM par session), ou `docker`/`podman`.
- **macOS 26+, Intel :** CLI uniquement (compilée depuis les sources), avec `docker` ou `podman`.
- **Linux x86_64 et arm64 :** CLI uniquement (compilée depuis les sources), avec `docker` ou `podman`.
- **Windows 10/11, x86_64 et arm64 :** CLI uniquement ([zip de la version](README.md#install-on-windows) ou compilée depuis les sources), avec `docker` (Docker Desktop) ou `podman` (Podman machine).

Le backend `apple` exige la CLI [`container`](https://github.com/apple/container) d'Apple, version 1.5 ou plus récente. Setup l'installe avec Homebrew si vous ne l'avez pas.

La CLI choisit un backend avec `--backend apple|docker|podman|auto` (ou `MUDROOM_BACKEND`). `auto`, la valeur par défaut, utilise le `container` d'Apple sur un Mac Apple silicon sous macOS 26+ où il est installé, sinon Docker, sinon Podman. Une session se souvient de son backend, donc `mudroom start` réutilise le même. La différence d'isolation avec le backend VM est expliquée dans [Docker and Podman](README.md#docker-and-podman) du README en anglais.

## Limitations

- **Avec le backend apple, les services propres au Mac sont bloqués par un pare-feu à l'intérieur de la VM, pas par le réseau.** En modes verrouillé et hors ligne, la VM ne peut joindre que le port du proxy sur le Mac (voir [The firewall in the VM](README.md#the-firewall-in-the-vm) dans le README en anglais), et `network check` le vérifie. Les règles résident dans le noyau de la VM et l'agent ne peut pas les modifier, mais tout ce qui, sur votre Mac, peut exécuter `container exec` (tout processus tournant sous votre compte) peut obtenir un shell root dans la VM et les retirer, comme il pourrait arrêter la VM. Le proxy lui-même reste joignable et, via `host.mudroom.internal`, il se connecte à Ollama et à LM Studio sur le Mac lorsque les modèles locaux sont activés. En mode ouvert, rien n'est filtré, donc la VM peut joindre les services qui écoutent sur toutes les interfaces du Mac. Avec Docker, le réseau interne n'a pas d'adresse sur l'hôte, il n'y a donc rien à filtrer, mais les conteneurs ont une frontière plus faible sous Linux. Un réseau Podman peut en avoir une ; `network check` indique si l'hôte est joignable.
- **Pendant qu'une session tourne, ses jetons et ses clés sont sur le disque en clair.** Le `container` d'Apple garde l'environnement de la session dans un `config.json` en 0644, et Docker l'affiche dans `docker inspect`. Voir [How secrets reach the sandbox](README.md#how-secrets-reach-the-sandbox) dans le README en anglais.
- La liste d'exclusion compare des noms, pas des contenus. Un lien physique vers `.env` sous un autre nom, ou une clé collée dans `config.yml`, est copié. Les fichiers extérieurs au projet vers lesquels pointe un lien symbolique ne sont de toute façon pas copiés, car les liens ne sont jamais suivis.
- La liste d'hôtes autorisés fonctionne sur les noms d'hôtes. Un hôte autorisé l'est complètement : Mudroom ne regarde pas à l'intérieur de TLS, donc il ne peut pas savoir quels appels d'API l'agent effectue ni ce qu'il envoie.
- Les outils qui ignorent les variables de proxy échouent en mode verrouillé. C'est voulu, mais certains installeurs (et tout ce qui ouvre des sockets bruts) demanderont de passer le projet en ouvert pour cette exécution.
- Une connexion effectuée dans une session est reportée dans le répertoire de configuration partagé de l'agent et utilisée par les sessions suivantes. Tout le reste de ce qu'une session modifie dans sa copie (réglages, hooks, serveurs MCP) est abandonné.
- Les instantanés ignorent les arborescences inchangées en comparant la taille, le mode et le mtime. Une modification qui conserve la même taille et le même mtime ne déclenche pas à elle seule d'instantané. Le diff de relecture compare toujours le contenu.
- Il n'y a pas d'application de relecture sous Linux ni sous Windows. `mudroom review` est un écran de terminal pour les fichiers, les diffs et les hunks individuels ; `mudroom hunks` et `apply --hunks` sont la façon scriptable d'appliquer des hunks.
- Sous Windows, les fichiers n'ont pas de bits de permissions à relire, la connexion à Claude via la CLI `claude` de l'hôte n'est pas encore disponible, et les clones sont des copies complètes sauf si le projet est sur ReFS. Voir [Windows](README.md#windows-1) dans le README en anglais.
- L'application est signée ad-hoc, non notarisée. Voir « Installation » plus haut pour ce que cela signifie au téléchargement.

## Contribuer

Les rapports de bugs, les corrections des tableaux de comparaison et les pull requests sont les bienvenus. Ouvrez une [issue](https://github.com/Kernel-Hunter/mudroom/issues) pour un bug ou une idée. Pour le code, `swift build` et `swift test` s'exécutent sans VM sous macOS, Linux et Windows (voir [Development](README.md#development) dans le README en anglais), et `mudroom network check` teste l'isolation sur un vrai bac à sable.

Si Mudroom vous est utile, une étoile aide d'autres personnes à le trouver.

Les traductions sont les bienvenues, ainsi que les corrections de locuteurs natifs par pull request. Le README en anglais est la source.

## Licence

MIT. Voir [LICENSE](LICENSE).

Créé par [Karim Masmoudi](https://github.com/Kernel-Hunter). Mes autres projets sont sur [karimmasmoudi.vercel.app](https://karimmasmoudi.vercel.app/projects/).
