# Moving from container-use to Mudroom

[dagger/container-use](https://github.com/dagger/container-use) is archived.
Mudroom covers part of what it did, with a different design, so check the gaps
below before you switch. This page was written against Mudroom 0.7.3.

container-use is an MCP server that your agent calls, and each environment is a
container plus a git branch. Mudroom works from the outside: it starts the
agent itself, inside a sandbox, on a copy of your project folder. When the
agent is done you read the diff and choose what gets copied back.

## What Mudroom does not do

- No MCP server mode. An agent can't ask Mudroom for an environment. You
  start the agent through Mudroom, so this works for command-line agents
  (Claude Code, Codex, Gemini CLI, opencode, Aider or your own command), not
  for an editor agent that connected to container-use over MCP.
- No git branch per agent, and no `merge` command. A session is a copy of
  your folder. Applying it copies files and creates no commit. To keep the
  agent's commits, see [Keeping the agent's commits](#keeping-the-agents-commits).
- No command history. Mudroom records snapshots of the files and, in locked
  mode, network connections. It doesn't record the commands the agent ran.
- No terminal into a session and no `watch`.
- No services, port forwarding or preview URLs.
- No import of container-use environments or configuration.

The Mac app and the VM sandbox need an Apple silicon Mac with macOS 26 or
later. On Intel Macs, Linux and Windows, Mudroom is a command-line tool that
uses Docker or Podman, which is weaker isolation on Linux than a VM. See
[Install](https://github.com/Kernel-Hunter/mudroom#install).

## Save your existing environments first

container-use keeps each environment as a branch on a git remote named
`container-use`, so plain git can read it without the `container-use` binary.
The remote is a folder under `~/.config/container-use`
(`%APPDATA%\container-use` on Windows), so do this before you delete that
folder. Run it in your project:

```sh
git fetch container-use
git fetch container-use '+refs/notes/container-use:refs/notes/container-use'
git branch -r --list 'container-use/*'
git log --notes=container-use HEAD..container-use/<env>   # commits and command log
git diff HEAD...container-use/<env>

git merge --no-ff container-use/<env>   # keeps history, like `container-use merge`
git merge --squash container-use/<env>  # stages the changes, like `container-use apply`
```

Only files are in those branches. Anything installed inside a container is not.

## Set up

Remove the MCP server, then delete the container-use rules if you added them to
`CLAUDE.md` or a similar file. Those rules tell the agent to do everything
through container-use tools.

```sh
claude mcp remove container-use
```

On an Apple silicon Mac:

```sh
brew install --cask kernel-hunter/tap/mudroom
mudroom setup
cd /path/to/repository
mudroom run . -- claude --dangerously-skip-permissions
```

The agent runs without permission prompts because the sandbox is the limit, and
you review the result. The copy is your folder as it is now, uncommitted and
untracked files included. `.env` files and keys are left out by default
(`mudroom exclude list`). The folder doesn't have to be a git repository.

## Command by command

`<id>` is a session id, a unique prefix of one, or `last`.

| container-use | Mudroom | What differs |
| --- | --- | --- |
| `container-use stdio`, `config agent` | none | `mudroom setup` or `mudroom agent login claude` signs the agent in |
| `list` | `mudroom list` | No titles and no `-q`. `--json` for scripts |
| `log <env>` | none | Closest: `mudroom snapshots <id>` and `mudroom network log <id>` |
| `log <env> --patch` | `mudroom diff <id> --from base --to 1` | Changes between snapshots, taken every 5 minutes by default and when the agent exits. `--from` and `--to` take `base`, `work` or a number from `mudroom snapshots` |
| `diff <env>` | `mudroom diff <id>` (`--stat`) | Compares with the copy made when the session started, uncommitted work included |
| `checkout <env>` | see [below](#keeping-the-agents-commits) | No branch is made for you |
| `terminal <env>` | none | `mudroom run . -- bash` opens a shell in a new session, on a fresh copy |
| `apply <env>` | `mudroom apply <id> --all` | Files arrive unstaged, not staged |
| `merge <env>` | none | |
| `apply -d`, `merge -d` | `mudroom discard <id>` afterwards | Discarding also removes the ability to undo |
| `delete <env>` | `mudroom discard <id>` | |
| `delete --all`, `prune` | none | Discard sessions one at a time |
| `watch` | none | While the agent runs, `mudroom diff <id> --stat` in another terminal. Run `diff` again after it exits, or `apply` refuses files that changed since you looked |
| `inspect` | none | |
| `config show` | `mudroom network show`, `mudroom exclude list` | |
| `config import` | none | |
| `version` | `mudroom --version` | |
| `completion zsh` | `mudroom --generate-completion-script zsh` | |

You can also apply less than everything:

```sh
mudroom review <id>                             # pick files and hunks in the terminal
mudroom apply <id> src/ README.md               # only these paths
mudroom hunks <id> src/main.go                  # number the hunks
mudroom apply <id> src/main.go --hunks 1,3
mudroom undo <id>                               # take the last apply back
```

If you changed a file while the agent was working, apply merges edits to
different lines and leaves real conflicts untouched.

## Environment configuration

| container-use | Mudroom |
| --- | --- |
| `config base-image set` | Build your own image (below) and pass `--image` |
| `config setup-command add` | A `RUN` line in that image |
| `config install-command add` | No equivalent. Bake dependencies into the image or let the agent install them |
| `config env set` | An `ENV` line in the image |
| `config secret set` | `mudroom keys set NAME`, for API keys |

For a custom image, copy
[the built-in Containerfile](https://github.com/Kernel-Hunter/mudroom/blob/main/images/agent-base/Containerfile), add your
lines above `USER node`, and keep the rest (the sandbox needs `node` and, for
the firewall, `nftables`):

```sh
mudroom image build --file ./Containerfile --tag myproject-agent
mudroom run . --image myproject-agent -- claude --dangerously-skip-permissions
```

`mudroom keys set` stores the value itself (in the Keychain on macOS), not an
`op://` or `vault://` reference, and Mudroom doesn't mask it in output. Of the
stored keys, Claude Code, Codex and Gemini CLI receive only their own, while
opencode, Aider and custom commands receive all of them.
`ANTHROPIC_API_KEY`, `CLAUDE_CODE_OAUTH_TOKEN`, `OPENAI_API_KEY` and
`GEMINI_API_KEY` set in your shell are passed to every agent.

## Network

A new project starts in locked mode: the sandbox reaches the agent's API hosts
and nothing else, so package installs fail until you allow them. Run these in
the project folder:

```sh
mudroom network registries on          # npm, PyPI and GitHub
mudroom network allow proxy.golang.org # any other host
mudroom network mode open              # no filtering and no log
```

## Keeping the agent's commits

The session's copy includes `.git`, so if the agent committed, you can fetch
those commits into a branch. The agent needs a git name and email to commit;
setting them in the repository's own config before you start the session is
enough, because that config is copied too. Commit or stash your own changes
before the session, or the agent may commit them as well and the merge will
refuse to run over them.

```sh
mudroom list    # take the full session id
WORK="$HOME/Library/Application Support/Mudroom/sessions/<id>/work"
git fetch "$WORK" main:agent-work      # main = the branch the agent committed on
git diff --stat HEAD...agent-work
git merge --no-ff agent-work
```

On Linux the folder is `~/.local/share/mudroom/sessions/<id>/work`. Fetch from
it, but don't run git commands inside it: the agent can write its git config.
Check the diff for deletions of files that are on the exclude list and tracked
by git, since the agent's copy doesn't have them.

`mudroom apply --include-git` also exists and copies the files under `.git`.
Prefer fetching: if you run git commands after that apply, `mudroom undo` can
leave the repository broken.

## Several agents, and picking up again

Run each agent in its own terminal. Every `mudroom run` makes its own copy.
Apply them one after another: the later apply merges what doesn't overlap and
reports the rest.

To continue a session, run `mudroom start <id>`. It starts the same command on
the same copy. The files are still there, `node_modules` included. Anything
installed outside the project folder is gone.
