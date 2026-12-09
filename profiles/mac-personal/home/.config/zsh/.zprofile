# ~/.config/zsh/.zprofile — login shells on macOS (every new terminal window).
# Runs after .zshenv and before .zshrc.

# Homebrew: PATH, MANPATH, etc.
eval "$(/opt/homebrew/bin/brew shellenv)"

# OrbStack: docker/orb CLI tools and integration.
source ~/.orbstack/shell/init.zsh 2>/dev/null || :

# Docker Desktop CLI tools, if Docker Desktop is installed instead.
[[ -d "$HOME/.docker/bin" ]] && path+=("$HOME/.docker/bin")
