# configfiles

Config backup/restore for my machines. One script, one folder per machine
("profile"), and a shared base every machine gets.

## Layout

```
common/home/                 files every machine gets (paths mirror $HOME)
  .zshenv                    sets XDG dirs + ZDOTDIR=~/.config/zsh
  .config/zsh/.zshrc         zsh: aliases, tools, prompt switch (SHELLS.md)
  .config/git/config         shared git settings; identity in ~/.config/git/local
  .config/nvim/init.lua
profiles/<name>/
  home/                      machine-specific files; same path as a common
                             file = replaces it on that machine
  Brewfile                   packages for this machine (macOS)
  checklist.txt              manual follow-ups printed after restore
```

Profiles today:

- **mac-personal** — MacBook Pro (M3 Max). WezTerm, Karabiner (Kinesis
  Adv360 Pro + Logitech M720), Docker Desktop, homelab tooling.
- **linux-personal** — the Linux box. zsh with antidote + powerlevel10k,
  fish, WezTerm. Not yet re-tested since the move to profiles.

Each machine records its profile in `~/.config/configfiles/profile`.

## Fresh machine — full restore

1. Clone (on a Mac the first `git` run prompts the Xcode Command Line Tools
   install — accept it, then rerun):

   ```sh
   git clone https://github.com/ztgallagher/configfiles.git ~/code/configfiles
   ```

2. Pick the profile, then restore (on macOS this also installs Homebrew,
   trusts the Brewfile's taps, runs `brew bundle`, devbox, nvm):

   ```sh
   cd ~/code/configfiles
   ./sync.sh profile mac-personal
   ./sync.sh restore
   ```

3. Do the follow-ups it prints (from `profiles/<name>/checklist.txt`).

4. Run `direnv allow` in the repo. `.envrc` pins git and gh here to the
   personal GitHub account (key `~/.ssh/id_ed25519`, identity from
   `~/.config/git/local`, gh user ZTGallagher), so other repos' accounts
   and keys can't leak in.

## Day to day

- `./sync.sh backup` — copy this machine's live configs into the repo; then
  review, commit, push. A file that comes from `common/` updates `common/`
  (every machine). To make a change for this machine only, first copy that
  file into `profiles/<name>/home/` at the same path.
  Refuses to copy anything matching a secret pattern (this repo is public).
- `./sync.sh check` — verify live files match the repo, everything is pushed,
  required tools exist, no tracked file contains a secret, and zsh starts
  clean. If it says ALL GOOD, a restore reproduces this machine.
- `./sync.sh scan` — list untracked ~/.config entries and brew packages you
  installed that the profile's Brewfile doesn't list (`backup` shows these too).
- `./sync.sh undo` — roll back the last restore (snapshots are kept in
  `~/.config-backup-<timestamp>/`; `undo list` shows them).
- To track a new file: put a copy under `common/home/` or
  `profiles/<name>/home/` at its path relative to `$HOME`.
- Weekly drift watch (on for mac-personal) — `crontab -e`:

  ```
  0 10 * * 1  $HOME/code/configfiles/sync.sh cron
  ```

## What is NOT covered

- SSH keys and any credentials (regenerate + re-add per the checklist)
- Git identity — `~/.config/git/local` per machine (checklist has the snippet)
- macOS system settings (the checklist notes the ones I've changed by hand),
  app sign-ins, browser profiles
- Cloned repos under `~/code` — reclone what you need
- Neovim plugin versions (`lazy-lock.json` is gitignored)
- A starship config: none is tracked yet, so starship uses its defaults.

## TODO / Someday

- **Adding a profile** — today it's "copy a profile folder and edit". A
  `./sync.sh new-profile <name>` helper could scaffold it.
- **Linux Brewfile** — linux-personal has no package list yet.
- **CI on this repo** — GitHub Action running `shellcheck sync.sh` and
  `bash -n sync.sh`, so the restore tooling can't rot unnoticed.
- **macOS defaults probe** — script the hand-changed settings (mouse
  scaling, key repeat, Finder, Dock) as replayable `defaults write`s.
- **chezmoi** — the graduation path if this script grows too many features:
  templates replace per-profile copies, built-in `age` encryption could track
  private configs, `chezmoi diff/apply` replace backup/restore.
