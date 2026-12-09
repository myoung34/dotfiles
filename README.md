Dotfiles
========

Early PoC for chezmoi

Dependencies:

There is a catch 22, you'll need to manually install:
* [ubi](https://github.com/houseabsolute/ubi/releases)
* [age-plugin-yubikey](https://github.com/str4d/age-plugin-yubikey/releases/tag/v0.5.0)
* [oh-my-zsh](https://ohmyz.sh/)
* [brew](https://brew.sh)
* `brew install mise tmux age`
* [patched fonts](https://github.com/powerline/fonts)

## WSL

```
winget install --interactive --exact dorssel.usbipd-win
```

```
usbipbd list
usbipd bind --busid <busid>
usbipd attach --wsl --busid <busid>
```

```
$ lsb
$ fix_wsl
```

## Codex setup

ChezMoi installs the pinned Ponytail and Superpowers plugins and enables local
Codex memory when the Codex CLI is on PATH. After setup, open `/hooks` in Codex,
review Ponytail's lifecycle hooks, and start a new thread. The shared
`~/.agents/AGENTS.md` tells Codex when to load Superpowers.

If Codex was installed after the first apply, register the managed marketplace
and install the plugins with the native CLI.

```sh
codex plugin marketplace add "$HOME/.config/codex"
codex plugin add ponytail@dotfiles-agents
codex plugin add superpowers@dotfiles-agents
codex features enable memories
```

The marketplace also offers `crit@dotfiles-agents`. Install the `crit` binary
before enabling that plugin's plan-review hook.

Use Codex's Claude Code import to bring project memory into the local Codex
store. Select memory and keep chat history, credentials, hook approvals, and
machine-specific client state local.
