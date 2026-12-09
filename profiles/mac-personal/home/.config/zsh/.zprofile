# ~/.config/zsh/.zprofile — login shells on macOS (every new terminal window).
# Runs after .zshenv and before .zshrc.

# Homebrew: PATH, MANPATH, etc.
eval "$(/opt/homebrew/bin/brew shellenv)"

# Docker Desktop CLI tools.
[[ -d "$HOME/.docker/bin" ]] && path+=("$HOME/.docker/bin")
