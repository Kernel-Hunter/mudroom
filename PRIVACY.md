# Mudroom privacy policy

Last updated: 13 December 2026. This applies to Mudroom for macOS, Linux and
Windows (the app and the `mudroom` command line tool), all versions.

## The short version

Mudroom runs on your computer. It has no server, no user accounts and no
telemetry. The maintainer does not receive your files, credentials, logs or
usage data, and Mudroom has no way to send them. The only requests Mudroom
makes on its own go to GitHub, to look for a new release.

Mudroom does start AI coding agents (Claude Code, Codex, Gemini CLI, opencode,
Aider, or a command you choose) on a copy of your project. Those agents talk to
their own providers, for example Anthropic, OpenAI or Google. That traffic
comes from the agent, under that provider's privacy policy, not from Mudroom.
Section 3 explains it.

Mudroom is open source (MIT), so you can check all of this in the code.

## 1. What Mudroom processes, and why

Everything below stays on your computer, in Mudroom's data folder
(`~/Library/Application Support/Mudroom/` on macOS, `~/.local/share/mudroom/`
on Linux, `%LOCALAPPDATA%\Mudroom\` on Windows) unless noted.

| Data | Why | Where it is kept |
|---|---|---|
| Your project files | To make the clones the agent works on and to show you the diff. The clone leaves out `.env` files and keys by default. Your real folder is never mounted into the sandbox. | Session folders: a `base/` copy, a `work/` copy, and periodic snapshots (at most 24 per session). |
| What the agent changes | To show the review, apply the parts you pick, and undo an apply. | The `work/` copy, plus `rollback/` bundles with copies of files an apply overwrote. |
| Agent sign-in: a Claude token, a copy of your Codex or Gemini login file, or the login made inside a sandbox | So the agent starts already signed in. | Claude token: macOS Keychain, Windows Credential Manager, or a 0600 file on Linux. Codex and Gemini login files and in-sandbox logins: Mudroom's own `agents/<agent>/home` folder. |
| API keys you enter (Anthropic, OpenAI, Gemini, OpenRouter, DeepSeek, Groq, Mistral, Together, Fireworks, xAI, or any variable name you add) | To hand them to the agent as environment variables. | Keychain, Credential Manager, or 0600 files on Linux. |
| Session records: project path, command, image, status, network mode and allowlist | To list, resume, review and discard sessions. | `session.json` in the session folder, and a per-project settings file. |
| Network log (`network.jsonl`) | To show you which hosts the agent reached or was blocked from. Each line has host, port, allowed or blocked, bytes, duration and, in locked mode, the process id and command line of the program that made the connection. Command lines can contain anything the program was given, including a token passed as an argument. | The session folder. Only written in locked mode. Open mode logs nothing. |
| Settings and counters: the update-check switch, the date of the last update check, and the launch and active-time counts behind the one-time "star on GitHub" prompt | To honour your choices and to ask for a star once. | `settings.json`, `update-check.json`, and the app's local preferences. The counters never leave your computer. |

Mudroom does not collect your name, email address, device identifiers, IP
address, location, usage analytics or crash reports.

## 2. What Mudroom sends over the network

Mudroom itself makes only these requests:

- **Update check from the command line.** One HTTPS GET to
  `https://api.github.com/repos/Kernel-Hunter/mudroom/releases/latest`, at most
  once a day, only in an interactive terminal. No cookies or credentials. GitHub
  sees your IP address and a `User-Agent: mudroom/<version>` header. Nothing
  about your projects or sessions is sent. `mudroom update` makes the same
  request, and downloads a release from GitHub, when you run it.
- **Update check in the Mac app.** Sparkle reads
  `https://kernel-hunter.github.io/mudroom/appcast.xml` (GitHub Pages) once a
  day if you allowed automatic checks. It sends the app name and version in the
  User-Agent and no system profile. Updates install only when you click Install
  and only if they match Mudroom's signing key.
- **Opening links.** When an agent prints a sign-in link, Mudroom opens it in
  your browser if it is on a known sign-in host (claude.ai, claude.com,
  platform.claude.com, console.anthropic.com, auth.openai.com, chatgpt.com,
  accounts.google.com). The "star on GitHub" button only opens the repository
  page in your browser.
- **Building the agent image.** `mudroom setup` or `mudroom image build` has
  your container runtime download a base image and the agent tools from Docker
  Hub, npm, GitHub Container Registry and PyPI. Those services see the request
  as any download.

You can turn off update checks: `mudroom update --auto-check off`, the
`MUDROOM_NO_UPDATE_CHECK=1` environment variable, or Settings in the app.

## 3. Agents and their providers

When you run an agent, it sends your prompts and the parts of your project it
reads to its model provider, using the sign-in or API key you gave it. Mudroom
does not read that traffic, copy it, or send it anywhere else. In locked mode
(the default) Mudroom's proxy only lets the sandbox reach the hosts on the
allowlist: the agent's own provider hosts, hosts for API keys you stored,
anything you add, and package registries if you switch them on. It decides by
host name and does not look inside TLS. In open mode the sandbox can reach any
host.

The providers are independent controllers or processors of that data, and
their policies apply: for example Anthropic (Claude Code), OpenAI (Codex),
Google (Gemini CLI), and whichever provider your API keys belong to. Claude
Code sessions are started with `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`,
which turns off that agent's optional telemetry. Mudroom does not change the
telemetry settings of the other agents. Read each provider's policy before you
use it on a project you care about.

Mudroom also depends on software you install yourself: Apple's `container`
runtime, Docker Desktop or Podman. They have their own policies.

## 4. Who receives the data

- **The Mudroom maintainer:** nothing.
- **GitHub:** the update-check requests in section 2 (your IP address and the
  Mudroom version). See GitHub's privacy statement.
- **Docker Hub, npm, GitHub, PyPI:** image and package downloads when you build
  the image.
- **Agent providers you choose:** whatever the agent sends, as in section 3.

Mudroom does not use advertising, analytics or other third-party processors,
and does not sell or share your data.

## 5. Retention

Mudroom keeps data until you delete it. There is no automatic expiry, except
that each session keeps at most 24 snapshots. Session folders, their network
log and their rollback bundles stay until you discard the session. Stored
tokens and keys stay until you remove them. The update-check cache holds the
last result only.

## 6. Deletion and removing your data

Mudroom has no account, so there is nothing to delete on a server. To remove
data from your computer:

- A session, with its clones, snapshots, network log and rollback bundles:
  `mudroom discard <session>` or Discard Session in the app. Your project is
  never touched.
- A stored Claude token: `mudroom agent token claude --clear`. An agent
  sign-in: Sign Out in Setup. A stored API key: `mudroom keys remove <NAME>`.
- Everything: delete Mudroom's data folder (listed in section 1), and the
  Keychain or Credential Manager entries named `io.github.kernel-hunter.mudroom`.
  Then uninstall the app or the command.

Data held by your agent providers, such as your Claude, OpenAI or Google
accounts, is managed with them, not with Mudroom.

## 7. Security

- Your real project folder is never mounted into the sandbox, and the agent
  works on a copy. `.env` files and keys are left out of the copy by default,
  matched by name, not by content.
- Tokens and keys are stored in the macOS Keychain or Windows Credential
  Manager where available, otherwise in files readable only by you. They reach
  the sandbox as environment variables passed by name, not on a command line.
- While a session runs, the container runtime keeps that environment in plain
  text (Apple's `container` in a `config.json` under your user folder, Docker
  and Podman in `inspect` output). Any process running as you can read it. It
  is removed when the session's container is removed.
- Update checks use HTTPS only, and app updates must be signed with Mudroom's
  key.
- The network log is informational. It is not a security boundary.

More detail is in the README under "Network" and "Agents, sign-in and API
keys". Report security problems through the
[issues page](https://github.com/Kernel-Hunter/mudroom/issues), without
posting secrets.

## 8. Your choices and consent

Nothing happens unless you start it. Mudroom copies a Codex or Gemini login
only when you click the button for it, runs an agent only when you start a
session, and only checks for updates if you leave that on (the app asks before
turning on automatic checks). You can withdraw at any time with the steps in
sections 2 and 6. Mudroom is a developer tool and is not directed at children.

## 9. Changes and contact

If this policy changes, the new version is committed to this file in the
repository, where the history shows what changed. The date at the top is the
date of the latest change.

Questions or requests: open an issue at
<https://github.com/Kernel-Hunter/mudroom/issues>. Please do not post tokens,
keys or private project contents in a public issue.
