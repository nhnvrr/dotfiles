#!/usr/bin/env bash
# Smoke test: parses every config in the repo and checks the symlinks install.sh
# makes. Read-only. Exit status is the number of failures.
set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fail=0

ok()   { printf '  ok    %s\n' "$1"; }
bad()  { printf '  FAIL  %s\n' "$1"; fail=$((fail + 1)); }
skip() { printf '  skip  %s\n' "$1"; }

check() { # check <label> <command...>: passes when the command exits 0
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}

linked() { # linked <repo path> <destination>: destination must point into the repo
  local dst="$2"
  if [[ -L "$dst" && ! -e "$dst" ]]; then bad "$dst is a broken link"
  elif [[ -L "$dst" && "$(readlink "$dst")" == "$DIR/$1" ]]; then ok "$dst"
  elif [[ -e "$dst" ]]; then bad "$dst is not a link into the repo"
  else bad "$dst missing"; fi
}

echo "Syntax"
check "install.sh"            bash -n "$DIR/install.sh"
check "bootstrap.sh"          bash -n "$DIR/bootstrap.sh"
check "zsh/zshrc"             zsh -n "$DIR/zsh/zshrc"
check "zsh/zshenv"            zsh -n "$DIR/zsh/zshenv"
for f in "$DIR"/zsh/functions/*; do check "zsh/functions/$(basename "$f")" zsh -n "$f"; done
check "starship/starship.toml" env STARSHIP_CONFIG="$DIR/starship/starship.toml" starship print-config
# The cask puts no `ghostty` on PATH; the binary inside the bundle has the CLI.
check "ghostty/config"        /Applications/Ghostty.app/Contents/MacOS/ghostty +validate-config --config-file="$DIR/ghostty/config"
PGCLI_PY=$(brew --prefix pgcli 2>/dev/null)/libexec/bin/python
if [[ -x "$PGCLI_PY" ]]; then
  # Builds both stylers pgcli builds at start; a bad colour value crashes there.
  check "pgcli/config"        "$PGCLI_PY" -I -c '
import os, sys, logging, pgcli
logging.disable(logging.ERROR)
from pgcli.config import load_config
from pgcli.pgstyle import style_factory, style_factory_output
c = load_config(sys.argv[1], os.path.join(os.path.dirname(pgcli.__file__), "pgclirc"))
style_factory(c["main"]["syntax_style"], c["colors"])
style_factory_output(c["main"]["syntax_style"], c["colors"])' "$DIR/pgcli/config"
  check "pgcli/config-light"  "$PGCLI_PY" -I -c '
import os, sys, logging, pgcli
logging.disable(logging.ERROR)
from pgcli.config import load_config
from pgcli.pgstyle import style_factory, style_factory_output
c = load_config(sys.argv[1], os.path.join(os.path.dirname(pgcli.__file__), "pgclirc"))
style_factory(c["main"]["syntax_style"], c["colors"])
style_factory_output(c["main"]["syntax_style"], c["colors"])' "$DIR/pgcli/config-light"
else
  skip "pgcli not installed"
fi
check "Brewfile"              brew bundle check --file="$DIR/Brewfile" --no-upgrade
# jsonc: VS Code tolerates trailing commas, json.loads does not.
check "vscode/*.json"         python3 -I -c '
import json, re, sys
for f in sys.argv[1:]:
    json.loads(re.sub(r",(\s*[}\]])", r"\1", open(f).read()))' "$DIR"/vscode/settings.json "$DIR"/vscode/keybindings.json
if command -v nvim >/dev/null 2>&1; then
  check "nvim/init.lua"       nvim --headless -u "$DIR/nvim/init.lua" +qa
else
  skip "nvim not installed"
fi
check "fzf accepts FZF_DEFAULT_OPTS" zsh -c "source <(grep '^export FZF_DEFAULT_OPTS' '$DIR/zsh/zshrc'); printf 'a\n' | fzf --filter=a"

echo "Symlinks"
linked zsh/zshenv               "$HOME/.zshenv"
linked zsh/zshrc                "$HOME/.zshrc"
linked zsh/functions            "$HOME/.config/zsh/functions"
linked starship/starship.toml   "$HOME/.config/starship.toml"
linked ghostty                  "$HOME/.config/ghostty"
linked vscode/settings.json     "$HOME/Library/Application Support/Code/User/settings.json"
linked vscode/keybindings.json  "$HOME/Library/Application Support/Code/User/keybindings.json"
linked nvim                     "$HOME/.config/nvim"
linked mise/config.toml         "$HOME/.config/mise/config.toml"
linked pgcli/config             "$HOME/.config/pgcli/config"
linked pgcli/config-light       "$HOME/.config/pgcli/config-light"
linked lazygit/config.yml       "$HOME/.config/lazygit/config.yml"
linked claude/base/statusline.sh "$HOME/.claude/statusline.sh"
linked claude/base/CLAUDE.md    "$HOME/.claude/CLAUDE.md"
linked claude/base/commands/pr.md "$HOME/.claude/commands/pr.md"
for skill in codex codex-review feature-spec new-plan ticket-implement ticket-start; do
  linked "claude/base/skills/$skill" "$HOME/.claude/skills/$skill"
done
linked claude/base/skills/codex-review/scripts/codex-review   "$HOME/.local/bin/codex-review"
linked claude/base/skills/rex/scripts/rex-wt                  "$HOME/.local/bin/rex-wt"
linked claude/base/skills/rex/scripts/rex-split               "$HOME/.local/bin/rex-split"
linked claude/base/skills/ticket-implement/scripts/ticket-run "$HOME/.local/bin/ticket-run"
linked hammerspoon/init.lua     "$HOME/.hammerspoon/init.lua"
linked btop/btop.conf           "$HOME/.config/btop/btop.conf"
linked gh/config.yml            "$HOME/.config/gh/config.yml"
linked rex/shortcuts.json       "$HOME/Library/Application Support/com.superlogical.rex/Shortcuts/shortcuts.json"

echo "Security"
check "FileVault on"          sh -c 'fdesetup status | grep -q "FileVault is On"'
check "firewall on"           sh -c '/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate | grep -q enabled'
check "firewall stealth mode" sh -c '/usr/libexec/ApplicationFirewall/socketfilterfw --getstealthmode | grep -q "is on"'
check "Gatekeeper on"         sh -c 'spctl --status | grep -q "assessments enabled"'
check "SIP on"                sh -c 'csrutil status | grep -q "enabled\."'
if [[ -f "$HOME/.ssh/id_ed25519" ]]; then
  # Reading the key with an empty passphrase must fail.
  check "SSH key has a passphrase" sh -c '! ssh-keygen -y -P "" -f "$HOME/.ssh/id_ed25519"'
else
  skip "no ~/.ssh/id_ed25519"
fi

echo
if (( fail == 0 )); then echo "all good"; else echo "$fail failure(s)"; fi
exit "$fail"
