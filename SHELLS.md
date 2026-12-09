# Switching shells, prompts and plugin managers

A terminal setup is three separate layers. You can change any one of them
without touching the others.

| Layer | What it does | Options here |
|---|---|---|
| **Shell** | Reads your commands; owns aliases, history, key bindings | zsh (default), fish |
| **Prompt** | Draws the line before the cursor (git branch, dir, etc.) | starship (default), powerlevel10k, oh-my-posh |
| **Plugin source** | Where zsh extras (autosuggestions, syntax highlighting) come from | Homebrew (Mac default), antidote (Linux) |

The terminal app itself (WezTerm) is a fourth layer above all of these. Its
colors, transparency, font and keybinds live in `wezterm.lua` and don't
change when you switch shells.

## Try a different prompt (zsh)

The Mac `.zshrc` reads `ZSH_PROMPT`. Put your choice in
`~/.config/zsh/local.zsh` (untracked, per machine):

```sh
echo 'ZSH_PROMPT=p10k' > ~/.config/zsh/local.zsh   # or: starship, none
```

Open a new terminal. To go back, delete `local.zsh`.

- **starship** — one TOML file (`~/.config/starship/starship.toml`), works the
  same in zsh, fish and bash. Easiest to share across shells. With no file
  it uses its defaults. Presets: `starship preset tokyo-night -o
  ~/.config/starship/starship.toml`.
- **powerlevel10k** — zsh only, very fast, has a wizard: `p10k configure`
  (writes `~/.config/zsh/.p10k.zsh`; back it up into
  `common/home/.config/zsh/` to keep it). Installed by the Brewfile.
  Upstream is in maintenance mode — still works, but no new features.
- **oh-my-posh** — like starship (cross-shell, themes), configured in JSON or
  YAML. Installed by the Brewfile; to try it, add an `ohmyposh)` case to the
  prompt section of `.zshrc` running `eval "$(oh-my-posh init zsh)"`.

## Try a different plugin source (zsh)

- **Homebrew (current on Mac)** — `brew install zsh-autosuggestions
  zsh-syntax-highlighting`, then `source` them from `.zshrc`. No plugin
  manager; updates come with `brew upgrade`.
- **antidote (current on Linux)** — lists plugins in `.zsh_plugins.txt`
  (see `profiles/linux-personal/home/.config/zsh/`) and fetches them from
  GitHub. Better when you want plugins Homebrew doesn't package, e.g.
  `zsh-history-substring-search`. Installed by the Brewfile on Mac.

Don't load the same plugin from both, or it runs twice.

## Try fish

fish has autosuggestions, syntax highlighting and good completion built in,
so it needs no plugin layer at all. The tradeoff: it's not POSIX, so
`export FOO=bar` and pasted bash snippets need translating
(`set -x FOO bar`).

1. `brew install fish` (and add it to the Brewfile if you keep it).
2. Copy `profiles/linux-personal/home/.config/fish/` into
   `profiles/mac-personal/home/.config/fish/` and change the Homebrew line to
   `eval (/opt/homebrew/bin/brew shellenv)`. Then `./sync.sh restore`.
3. Try it without committing to it: run `fish` inside a zsh tab.
4. Make it the default only for WezTerm by adding to `wezterm.lua`:
   `config.default_prog = { "/opt/homebrew/bin/fish", "-l" }`.
   Leave the login shell as zsh, so scripts and other apps keep working.

starship already works in fish (`starship init fish`), so the prompt looks
the same in both shells.
