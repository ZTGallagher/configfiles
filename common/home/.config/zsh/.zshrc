# ~/.config/zsh/.zshrc — interactive zsh. ~/.zshenv points ZDOTDIR here.
#
# Machine-only tweaks go in ~/.config/zsh/local.zsh (untracked, loaded first).
# Prompt is picked by ZSH_PROMPT: starship (default) | p10k | none.
# Set it in local.zsh to try another one; see SHELLS.md in the configfiles repo.

[[ -f "$ZDOTDIR/local.zsh" ]] && source "$ZDOTDIR/local.zsh"
: "${ZSH_PROMPT:=starship}"

# p10k's instant prompt has to run before anything that prints.
if [[ "$ZSH_PROMPT" == p10k && -r "$XDG_CACHE_HOME/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "$XDG_CACHE_HOME/p10k-instant-prompt-${(%):-%n}.zsh"
fi

## History
HISTSIZE=5000
SAVEHIST=5000
HISTFILE="$ZDOTDIR/.zsh_history"
setopt appendhistory sharehistory incappendhistory
setopt hist_ignore_all_dups hist_save_no_dups hist_ignore_dups hist_find_no_dups

## Generic aliases
alias k=kubectl
alias t=terraform
alias terrafrom=terraform
alias gits="git status"
alias gs="git status"
alias nv="nvim"
alias wtab="wezterm cli set-tab-title"
alias fixvpn="sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder"

## Editor
export GPG_TTY=$(tty)
export EDITOR=nvim
export VISUAL=nvim

## Node (nvm)
export NVM_DIR="$HOME/.nvm"
[[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"
[[ -s "$NVM_DIR/bash_completion" ]] && source "$NVM_DIR/bash_completion"

## PATH — only directories that exist on this machine
typeset -U path
for d in /opt/homebrew/opt/openjdk@21/bin /opt/homebrew/opt/gradle@8/bin \
         "$HOME/.codeium/windsurf/bin"; do
  [[ -d "$d" ]] && path=("$d" $path)
done
for d in "$HOME/.local/bin" "$HOME/go/bin"; do
  [[ -d "$d" ]] && path+=("$d")
done

## Completion
[[ -d "$HOME/.docker/completions" ]] && fpath=("$HOME/.docker/completions" $fpath)
autoload -Uz compinit
compinit -i

## Tools (each only if installed)
(( $+commands[fzf] ))     && eval "$(fzf --zsh)"
(( $+commands[zoxide] ))  && eval "$(zoxide init zsh)" && alias cd="z"
(( $+commands[thefuck] )) && eval "$(thefuck --alias)"
(( $+commands[direnv] )) && eval "$(direnv hook zsh)"
export BAT_THEME=Dracula
if (( $+commands[eza] )); then
  alias ls="eza --color=always --icons=auto --git"
  alias lt="eza -l --color=always -snew --icons=auto --git"
fi

## Prompt
case "$ZSH_PROMPT" in
  starship)
    export STARSHIP_CONFIG="${STARSHIP_CONFIG:-$XDG_CONFIG_HOME/starship/starship.toml}"
    (( $+commands[starship] )) && eval "$(starship init zsh)"
    ;;
  p10k)
    for f in /opt/homebrew/share/powerlevel10k/powerlevel10k.zsh-theme \
             /home/linuxbrew/.linuxbrew/share/powerlevel10k/powerlevel10k.zsh-theme; do
      [[ -r "$f" ]] && source "$f" && break
    done
    [[ -f "$ZDOTDIR/.p10k.zsh" ]] && source "$ZDOTDIR/.p10k.zsh"  # edit with `p10k configure`
    ;;
esac

## Key bindings
bindkey "^H" vi-backward-kill-word
bindkey "^[f" forward-word
bindkey "^[b" backward-word
bindkey "^[[1;3C" forward-word   # Option+Right
bindkey "^[[1;3D" backward-word  # Option+Left
bindkey "^[[H" beginning-of-line
bindkey "^[[F" end-of-line
bindkey "^F" end-of-line

## Plugins (Homebrew-installed; syntax highlighting must load last)
if (( $+commands[brew] )); then
  _brew_share="$(brew --prefix)/share"
  [[ -r "$_brew_share/zsh-autosuggestions/zsh-autosuggestions.zsh" ]] &&
    source "$_brew_share/zsh-autosuggestions/zsh-autosuggestions.zsh"
  [[ -r "$_brew_share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]] &&
    source "$_brew_share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
  unset _brew_share
fi
