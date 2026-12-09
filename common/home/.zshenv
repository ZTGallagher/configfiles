# ~/.zshenv — read by every zsh (login, interactive, scripts). Keep it tiny:
# standard XDG dirs, then point zsh at ~/.config/zsh so everything else
# (.zprofile, .zshrc, history) lives there instead of in $HOME.
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_STATE_HOME="$HOME/.local/state"
export XDG_CACHE_HOME="$HOME/.cache"
export ZDOTDIR="$XDG_CONFIG_HOME/zsh"
