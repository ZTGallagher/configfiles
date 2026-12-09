#!/usr/bin/env bash
# sync.sh — two-way sync between this repo and the live machine (macOS + Linux).
#
#   ./sync.sh profile <name>  Pick this machine's profile (once per machine).
#   ./sync.sh backup   Copy live config files INTO the repo (then review, commit, push).
#   ./sync.sh restore  Set up a fresh machine: place all configs; on macOS also
#                      install Homebrew, brew bundle, devbox, nvm. Prints the
#                      profile's manual follow-ups at the end.
#
# Layout: common/home/ holds files every machine gets; profiles/<name>/home/
# holds machine-specific files. Paths under home/ mirror $HOME. A profile file
# with the same path as a common file replaces it on that machine.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS="$(uname -s)"

PROFILE_FILE="$HOME/.config/configfiles/profile"
ACTIVE_PROFILE=""
BREWFILE=""
# "<repo-relative path>:<home-relative path>" for the active profile —
# filled in by load_profile.
MAPPINGS=()

list_profiles() {
  for d in "$REPO_DIR"/profiles/*/; do basename "$d"; done
}

# Print a mapping for every file in common/home and profiles/<p>/home;
# when both have the same path, the profile's copy wins.
compute_mappings() {
  local p_home="$REPO_DIR/profiles/$ACTIVE_PROFILE/home" rel
  if [[ -d "$p_home" ]]; then
    (cd "$p_home" && find . -type f | sed 's|^\./||') | while IFS= read -r rel; do
      echo "profiles/$ACTIVE_PROFILE/home/$rel:$rel"
    done
  fi
  (cd "$REPO_DIR/common/home" && find . -type f | sed 's|^\./||') | while IFS= read -r rel; do
    [[ -f "$p_home/$rel" ]] || echo "common/home/$rel:$rel"
  done
}

load_profile() {
  if [[ -f "$PROFILE_FILE" ]]; then ACTIVE_PROFILE="$(tr -d '[:space:]' < "$PROFILE_FILE")"; fi
  if [[ -z "$ACTIVE_PROFILE" ]]; then
    echo "No profile set for this machine. Pick one with './sync.sh profile <name>':" >&2
    list_profiles | sed 's/^/  /' >&2
    exit 1
  fi
  if [[ ! -d "$REPO_DIR/profiles/$ACTIVE_PROFILE" ]]; then
    echo "Profile '$ACTIVE_PROFILE' (from $PROFILE_FILE) is not in profiles/. Available:" >&2
    list_profiles | sed 's/^/  /' >&2
    exit 1
  fi
  BREWFILE="$REPO_DIR/profiles/$ACTIVE_PROFILE/Brewfile"
  MAPPINGS=()
  while IFS= read -r line; do MAPPINGS+=("$line"); done < <(compute_mappings | sort -t: -k2)
}

set_profile() {
  name="${1:-}"
  if [[ -z "$name" ]]; then
    if [[ -f "$PROFILE_FILE" ]]; then echo "This machine's profile: $(cat "$PROFILE_FILE")"; else echo "No profile set."; fi
    echo "Available:"; list_profiles | sed 's/^/  /'
    return 0
  fi
  if [[ ! -d "$REPO_DIR/profiles/$name" ]]; then
    echo "No profile '$name'. Available:" >&2; list_profiles | sed 's/^/  /' >&2; exit 1
  fi
  mkdir -p "$(dirname "$PROFILE_FILE")"
  echo "$name" > "$PROFILE_FILE"
  echo "Profile set to '$name' ($PROFILE_FILE)."
}

# Top-level ~/.config entries we deliberately do NOT track (credentials,
# caches, machine state). scan/check warn about anything in ~/.config that
# is neither covered by MAPPINGS nor listed here — so every warning is an
# untriaged decision. To silence one, add its name here; to track it, add
# a mapping line to MAPPINGS instead.
UNTRACKED_OK=(
  gcloud    # auth tokens
  glab-cli  # gitlab token
  homebrew  # brew's own state
  gtk-3.0   # auto-generated
  gh        # gh auth token lives here
  devbox    # devbox global state
  thefuck   # auto-generated settings
  configfiles  # this script's own per-machine profile choice
  cagent    # only a generated user id
)

# Secret detection. backup REFUSES to copy a home file matching any of
# these into the (public!) repo, and check FAILS if a tracked repo file
# matches. Tune the list here if a pattern false-positives.
SECRET_PATTERNS=(
  'AKIA[0-9A-Z]{16}'                       # AWS access key id
  '-----BEGIN [A-Z ]*PRIVATE KEY-----'     # any PEM private key
  'gh[pousr]_[A-Za-z0-9]{30,}'             # GitHub tokens
  'github_pat_[A-Za-z0-9_]{30,}'           # GitHub fine-grained PAT
  'glpat-[A-Za-z0-9_-]{20,}'               # GitLab PAT
  'xox[baprs]-[A-Za-z0-9-]{10,}'           # Slack tokens
  'sk-ant-[A-Za-z0-9_-]{20,}'              # Anthropic API key
  'AIza[0-9A-Za-z_-]{30,}'                 # Google API key
  '(password|secret|token|api_key)[[:space:]]*[=:][[:space:]]*"[^"]{8,}'  # generic quoted assignment
)

has_secret() {  # $1 = file; prints matching pattern and returns 0 on hit
  for p in "${SECRET_PATTERNS[@]}"; do
    if grep -Eq "$p" "$1" 2>/dev/null; then
      echo "$p"
      return 0
    fi
  done
  return 1
}

# Print brew packages you installed (on request) that the Brewfile doesn't
# list. Compares names directly, so an untrusted tap or a broken formula
# can't make it silently report "ok". Counts into SCAN_WARNINGS / SCAN_FAILS.
brew_drift() {
  echo "==> Installed brew packages not in the Brewfile"
  if [[ ! -f "$BREWFILE" ]]; then
    echo "    [ok]    no Brewfile in this profile"
    return 0
  fi
  local listed formulae="" casks="" name drift=0
  # Names the Brewfile lists, without any tap prefix.
  listed="$(grep -oE '^[[:space:]]*(brew|cask)[[:space:]]+"[^"]+"' "$BREWFILE" \
    | sed -E 's/.*"(.*)"/\1/; s#.*/##' | sort -u)"
  if ! formulae="$(brew leaves --installed-on-request 2>&1)" \
     || ! casks="$(brew list --cask -1 2>&1)"; then
    echo "    [FAIL]  brew errored while listing installed packages:"
    printf '%s\n%s\n' "$formulae" "$casks" | sed 's/^/            /'
    SCAN_FAILS=$((SCAN_FAILS+1))
    return 0
  fi
  while IFS= read -r name; do
    [[ -z "$name" ]] && continue
    if ! grep -qxF "${name##*/}" <<< "$listed"; then
      echo "    [WARN]  $name installed but not in the Brewfile"
      drift=$((drift+1))
    fi
  done < <(printf '%s\n%s\n' "$formulae" "$casks")
  if [[ $drift -eq 0 ]]; then
    echo "    [ok]    everything you installed is in the Brewfile"
  else
    echo "    For each: add it to profiles/$ACTIVE_PROFILE/Brewfile, or 'brew uninstall' it."
    SCAN_WARNINGS=$((SCAN_WARNINGS+drift))
  fi
}

SCAN_WARNINGS=0
SCAN_FAILS=0
scan() {
  SCAN_WARNINGS=0
  SCAN_FAILS=0
  tracked=()
  for m in "${MAPPINGS[@]}"; do
    h="${m#*:}"
    if [[ "$h" == .config/* ]]; then
      rest="${h#.config/}"
      tracked+=("${rest%%/*}")
    fi
  done
  echo "==> Untracked entries in ~/.config"
  for entry in "$HOME"/.config/*; do
    if [[ ! -e "$entry" ]]; then continue; fi
    name="$(basename "$entry")"
    known=""
    for t in "${tracked[@]}" "${UNTRACKED_OK[@]}"; do
      if [[ "$name" == "$t" ]]; then known=1; break; fi
    done
    if [[ -n "$known" ]]; then continue; fi
    echo "    [WARN]  ~/.config/$name is not tracked"
    SCAN_WARNINGS=$((SCAN_WARNINGS+1))
  done
  if [[ $SCAN_WARNINGS -eq 0 ]]; then
    echo "    [ok]    everything in ~/.config is tracked or intentionally ignored"
  else
    echo "    For each: track it (copy it under common/home/ or profiles/$ACTIVE_PROFILE/home/, then './sync.sh backup')"
    echo "    or silence it (add its name to UNTRACKED_OK in sync.sh)."
  fi

  if [[ "$OS" == "Darwin" ]] && command -v brew >/dev/null 2>&1; then
    brew_drift
  fi
}

backup() {
  blocked=0
  echo "==> Backing up live configs into $REPO_DIR (profile: $ACTIVE_PROFILE)"
  for m in "${MAPPINGS[@]}"; do
    repo_file="$REPO_DIR/${m%%:*}"
    home_file="$HOME/${m#*:}"
    if [[ ! -f "$home_file" ]]; then
      echo "    skipped ~/${m#*:} (not found)"
    elif cmp -s "$home_file" "$repo_file"; then
      echo "    same    ~/${m#*:}"
    elif pat="$(has_secret "$home_file")"; then
      echo "    BLOCKED ~/${m#*:} — matches secret pattern '$pat'; NOT copied."
      echo "            Remove the secret (or tune SECRET_PATTERNS in sync.sh) and re-run."
      blocked=$((blocked+1))
    else
      mkdir -p "$(dirname "$repo_file")"
      cp "$home_file" "$repo_file"
      echo "    UPDATED ~/${m#*:} -> ${m%%:*}"
    fi
  done
  echo
  if [[ "$OS" == "Darwin" ]] && command -v brew >/dev/null 2>&1; then
    echo
    brew_drift
  fi
  echo
  echo "==> Repo status — review, then commit and push:"
  git -C "$REPO_DIR" status --short
  if [[ $blocked -gt 0 ]]; then
    echo
    echo "WARNING: $blocked file(s) BLOCKED by the secret scan — see above."
    exit 1
  fi
}

place_files() {
  backup_dir="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"
  for m in "${MAPPINGS[@]}"; do
    repo_file="$REPO_DIR/${m%%:*}"
    home_file="$HOME/${m#*:}"
    if [[ ! -f "$repo_file" ]]; then
      echo "    skipped ${m%%:*} (not in repo)"
      continue
    fi
    if [[ -f "$home_file" ]] && cmp -s "$repo_file" "$home_file"; then
      echo "    same    ~/${m#*:}"
      continue
    fi
    if [[ -f "$home_file" ]]; then
      mkdir -p "$backup_dir/$(dirname "${m#*:}")"
      cp "$home_file" "$backup_dir/${m#*:}"
    fi
    mkdir -p "$(dirname "$home_file")"
    cp "$repo_file" "$home_file"
    if [[ "${m#*:}" == .ssh/* ]]; then chmod 700 "$HOME/.ssh"; chmod 600 "$home_file"; fi
    echo "    PLACED  ~/${m#*:}"
  done
  if [[ -d "$backup_dir" ]]; then
    echo "    (overwritten originals saved in $backup_dir)"
  fi
}

print_checklist() {
  checklist="$REPO_DIR/profiles/$ACTIVE_PROFILE/checklist.txt"
  echo
  if [[ -f "$checklist" ]]; then
    cat "$checklist"
  else
    echo "Restore complete. (No profiles/$ACTIVE_PROFILE/checklist.txt with manual follow-ups.)"
  fi
}

# Homebrew refuses third-party taps until they're trusted. Listing a tap in
# this repo's Brewfile is the decision to trust it, so tap + trust exactly
# those (never anything else) before 'brew bundle' loads their formulae.
trust_brewfile_taps() {
  [[ -f "$BREWFILE" ]] || return 0
  local tap
  while IFS= read -r tap; do
    echo "==> Trusting tap $tap (listed in the Brewfile)"
    brew tap "$tap" >/dev/null || { echo "WARNING: could not tap $tap"; continue; }
    if brew trust --help >/dev/null 2>&1; then
      brew trust "$tap" || echo "WARNING: could not trust $tap"
    fi
  done < <(grep -oE '^[[:space:]]*tap[[:space:]]+"[^"]+"' "$BREWFILE" | sed -E 's/.*"(.*)"/\1/')
}

restore_darwin() {
  # Homebrew
  if ! command -v brew >/dev/null 2>&1; then
    echo "==> Installing Homebrew (interactive)"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
  [[ -x /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv)"

  place_files

  trust_brewfile_taps

  echo "==> brew bundle"
  if [[ -f "$BREWFILE" ]] && ! brew bundle --file="$BREWFILE"; then
    echo "WARNING: brew bundle had failures (see above) — fix and re-run:"
    echo "         brew bundle --file=\"$BREWFILE\""
  fi

  # devbox (installs nix on first use)
  if ! command -v devbox >/dev/null 2>&1; then
    echo "==> Installing devbox"
    curl -fsSL https://get.jetify.com/devbox | bash
  fi

  # nvm (curl installer, not brew)
  if [[ ! -s "$HOME/.nvm/nvm.sh" ]]; then
    echo "==> Installing nvm"
    # Our .zshrc exports NVM_DIR=~/.nvm and the installer refuses a NVM_DIR
    # that doesn't exist yet. PROFILE=/dev/null: our .zshrc already loads nvm.
    mkdir -p "$HOME/.nvm"
    if ! curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh \
        | NVM_DIR="$HOME/.nvm" PROFILE=/dev/null bash; then
      echo "WARNING: nvm install failed — see above."
    fi
  fi

  print_checklist
}

restore_linux() {
  place_files

  print_checklist
}

restore() {
  echo "==> Restoring configs from $REPO_DIR (profile: $ACTIVE_PROFILE)"
  if [[ "$OS" == "Darwin" ]]; then
    restore_darwin
  else
    restore_linux
  fi
}

check() {
  fails=0
  drift=0

  echo "==> Live files vs repo"
  for m in "${MAPPINGS[@]}"; do
    repo_file="$REPO_DIR/${m%%:*}"
    home_file="$HOME/${m#*:}"
    if [[ ! -f "$repo_file" ]]; then
      echo "    [none]  ${m%%:*} not in repo (nothing to restore)"
    elif [[ ! -f "$home_file" ]]; then
      echo "    [DRIFT] ~/${m#*:} missing on this machine"
      drift=$((drift+1))
    elif cmp -s "$repo_file" "$home_file"; then
      echo "    [ok]    ~/${m#*:}"
    else
      echo "    [DRIFT] ~/${m#*:} differs from repo — run './sync.sh backup' to capture"
      drift=$((drift+1))
    fi
  done

  echo "==> Uncommitted / unpushed repo changes"
  if [[ -n "$(git -C "$REPO_DIR" status --porcelain)" ]]; then
    echo "    [DRIFT] uncommitted changes in repo — commit and push"
    drift=$((drift+1))
  elif [[ -n "$(git -C "$REPO_DIR" log --oneline '@{u}..' 2>/dev/null)" ]]; then
    echo "    [DRIFT] local commits not pushed — push them"
    drift=$((drift+1))
  else
    echo "    [ok]    repo clean and pushed"
  fi

  if [[ "$OS" == "Darwin" ]]; then
    echo "==> Required commands"
    for c in brew git zsh starship nvim fzf zoxide eza bat thefuck devbox; do
      if command -v "$c" >/dev/null 2>&1; then
        echo "    [ok]    $c"
      else
        echo "    [FAIL]  $c not found"
        fails=$((fails+1))
      fi
    done
    if [[ -s "$HOME/.nvm/nvm.sh" ]]; then echo "    [ok]    nvm (~/.nvm)"; else echo "    [FAIL]  nvm missing"; fails=$((fails+1)); fi

    echo "==> brew bundle check (unmet may just mean outdated — 'brew bundle' fixes)"
    if [[ ! -f "$BREWFILE" ]]; then
      echo "    [ok]    no Brewfile in this profile"
    elif brew bundle check --file="$BREWFILE" >/dev/null 2>&1; then
      echo "    [ok]    brewfile satisfied"
    else
      echo "    [warn]  brewfile has unmet/outdated entries"
    fi
  fi

  echo "==> Secret scan of tracked repo files"
  secret_hits=0
  for m in "${MAPPINGS[@]}"; do
    repo_file="$REPO_DIR/${m%%:*}"
    if [[ ! -f "$repo_file" ]]; then continue; fi
    if pat="$(has_secret "$repo_file")"; then
      echo "    [FAIL]  ${m%%:*} matches secret pattern '$pat' — remove it before pushing!"
      fails=$((fails+1))
      secret_hits=$((secret_hits+1))
    fi
  done
  if [[ $secret_hits -eq 0 ]]; then
    echo "    [ok]    no tracked file matches a secret pattern"
  fi

  echo "==> Interactive zsh starts cleanly"
  # "can't change option: zle" is normal when zsh runs without a TTY — ignore it
  zsh_err="$(zsh -ic 'exit 0' 2>&1 >/dev/null | grep -v "can't change option: zle" || true)"
  if [[ -z "$zsh_err" ]]; then
    echo "    [ok]    no startup errors"
  else
    echo "    [FAIL]  zsh startup output:"
    echo "$zsh_err" | sed 's/^/            /'
    fails=$((fails+1))
  fi

  scan
  fails=$((fails+SCAN_FAILS))

  echo
  if [[ $fails -eq 0 && $drift -eq 0 ]]; then
    if [[ $SCAN_WARNINGS -eq 0 ]]; then
      echo "ALL GOOD — repo matches this machine and the environment is healthy."
    else
      echo "ALL GOOD — but $SCAN_WARNINGS item(s) not tracked yet (config or package), see [WARN] above."
    fi
  else
    echo "RESULT: $fails failure(s), $drift drift item(s), $SCAN_WARNINGS untracked warning(s) — see above."
    exit 1
  fi
}

undo() {
  sub="${1:-}"
  snaps=()
  for d in "$HOME"/.config-backup-*; do
    if [[ -d "$d" ]]; then snaps+=("$d"); fi
  done
  if [[ ${#snaps[@]} -eq 0 ]]; then
    echo "No snapshots found (~/.config-backup-*). Nothing to undo."
    return 0
  fi

  if [[ "$sub" == "list" ]]; then
    echo "Snapshots (oldest first — 'undo' alone uses the newest):"
    for s in "${snaps[@]}"; do
      echo "  ${s##*.config-backup-}"
      (cd "$s" && find . -type f | sed 's|^\./|      |')
    done
    return 0
  fi

  if [[ -n "$sub" ]]; then
    target="$HOME/.config-backup-$sub"
    if [[ ! -d "$target" ]]; then
      echo "No snapshot '$sub' — see './sync.sh undo list'." >&2
      exit 1
    fi
  else
    target="${snaps[${#snaps[@]}-1]}"
  fi

  echo "==> Undoing from snapshot ${target##*.config-backup-}"
  # Stash the files we're about to overwrite, so undo is itself undoable.
  stash_dir="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"
  if [[ -d "$stash_dir" ]]; then stash_dir="${stash_dir}-undo"; fi
  while IFS= read -r rel; do
    rel="${rel#./}"
    src="$target/$rel"
    dst="$HOME/$rel"
    if [[ -f "$dst" ]] && cmp -s "$src" "$dst"; then
      echo "    same     ~/$rel"
      continue
    fi
    if [[ -f "$dst" ]]; then
      mkdir -p "$stash_dir/$(dirname "$rel")"
      cp "$dst" "$stash_dir/$rel"
    fi
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    echo "    RESTORED ~/$rel"
  done < <(cd "$target" && find . -type f)
  if [[ -d "$stash_dir" ]]; then
    echo "    (replaced versions stashed in $stash_dir — run undo again to redo)"
  fi
}

cron_run() {
  # For crontab use: quiet on success, macOS notification + log on drift.
  # cron's PATH lacks Homebrew, so wire it up first.
  if [[ -x /opt/homebrew/bin/brew ]]; then eval "$(/opt/homebrew/bin/brew shellenv)"; fi
  export PATH="$PATH:/usr/local/bin:$HOME/.local/bin"  # devbox, uv tools
  log="$HOME/.local/state/configfiles-check.log"
  mkdir -p "$(dirname "$log")"
  # Warnings count too: a new package or config left out of the repo is
  # exactly what this is meant to catch.
  if out="$(check 2>&1)" && ! grep -q "\[WARN\]" <<< "$out"; then
    echo "$(date '+%F %T') OK" >> "$log"
  else
    {
      echo "$(date '+%F %T') DRIFT/FAIL/WARN"
      printf '%s\n' "$out"
    } >> "$log"
    if command -v osascript >/dev/null 2>&1; then
      osascript -e 'display notification "Drift or failure detected — run ./sync.sh check" with title "configfiles"' || true
    fi
  fi
}

help() {
  cat <<EOF
sync.sh — keep this configfiles repo and the live machine in sync.
Each machine has a profile (profiles/<name>/); this machine's choice is
stored in ~/.config/configfiles/profile. Files in common/home/ go to every
machine; files in profiles/<name>/home/ are machine-specific and replace a
common file at the same path.

USAGE
  ./sync.sh <command>

COMMANDS
  profile [name]
            Show or set this machine's profile. Run once on a new machine
            before anything else, e.g. './sync.sh profile mac-personal'.

  backup    Copy live config files INTO the repo, then show git status.
            Use whenever you've changed a config and want it saved:
            run it, review the diff, commit, push. Never touches
            anything outside the repo.

  restore   Set up this machine FROM the repo. Places every tracked
            config where it belongs (anything it overwrites is saved
            to ~/.config-backup-<timestamp>/). On macOS it also:
            installs Homebrew if missing, trusts the taps the Brewfile
            lists, runs 'brew bundle', and
            installs devbox and nvm if missing. Ends by printing the
            manual follow-ups (SSH keys, hostname, Karabiner
            permissions, cloud auth, ...). Safe to re-run.

  check     Answer "if I reformatted today, would restore give me this
            machine back?" Verifies: every tracked file matches the
            repo byte-for-byte, the repo is committed AND pushed, the
            required tools are installed, the brewfile is satisfied,
            and interactive zsh starts without errors. Exits 0 only
            when ALL GOOD.

  scan      List everything in ~/.config that is neither tracked by
            MAPPINGS nor intentionally ignored via UNTRACKED_OK, plus
            brew packages installed but missing from the brewfile —
            i.e. things you haven't decided about yet. Track them or
            silence them. Also runs as part of 'check'.

  undo      Roll ~/ back to the newest ~/.config-backup-<ts> snapshot
            (made automatically whenever restore/undo overwrites a
            file). 'undo list' shows snapshots; 'undo <ts>' targets
            one. Undo stashes what it replaces first, so running it
            again redoes — never destructive.

  cron      For crontab: runs 'check' quietly, logs to
            ~/.local/state/configfiles-check.log, and fires a macOS
            notification only when drift/failure is found. Suggested:
              0 10 * * 1  $HOME/code/configfiles/sync.sh cron

  help      This message.

SAFETY
  backup refuses to copy any file matching SECRET_PATTERNS (this repo
  is public); check also fails if a tracked repo file matches.

TRACKED FILES (this machine's profile)
EOF
  if [[ -f "$PROFILE_FILE" ]]; then load_profile; else echo "  (no profile set)"; fi
  for m in "${MAPPINGS[@]+"${MAPPINGS[@]}"}"; do
    printf '  %-58s <-> ~/%s\n' "${m%%:*}" "${m#*:}"
  done
  cat <<'EOF'

TYPICAL FLOWS
  Changed a dotfile:        ./sync.sh backup   then review, commit, push
  Fresh machine:            git clone <repo>, ./sync.sh profile <name>,
                            ./sync.sh restore, follow the checklist
  Peace of mind:            ./sync.sh check

NOT COVERED: SSH keys/credentials, macOS system settings, app sign-ins,
cloned repos under ~/code, nvim plugin versions (lazy-lock is gitignored).
EOF
}

case "${1:-}" in
  profile)      set_profile "${2:-}" ;;
  backup)       load_profile; backup ;;
  restore)      load_profile; restore ;;
  check)        load_profile; check ;;
  scan)         load_profile; scan ;;
  undo)         undo "${2:-}" ;;
  cron)         load_profile; cron_run ;;
  help|-h|--help) help ;;
  *) echo "usage: $0 {profile|backup|restore|check|scan|undo|cron|help}   (see './sync.sh help')" >&2; exit 1 ;;
esac
