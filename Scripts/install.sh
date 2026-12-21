#!/bin/bash
set -euo pipefail
app="$HOME/Applications/AdminPilot.app"
command_path="$HOME/.local/bin/apsudo"
integration="Contents/Resources/AdminPilot.zsh"
if [[ -e "$app" || -L "$app" || -e "$command_path" || -L "$command_path" ]]; then
    echo "AdminPilot or apsudo is already installed. Quit and move the previous installation before installing." >&2
    exit 1
fi
/usr/bin/codesign --verify --strict "$1"
test -x "$1/$integration"
mkdir -p "$HOME/Applications" "$HOME/.local/bin"
/usr/bin/ditto "$1" "$app"
/usr/bin/codesign --verify --strict "$app"
ln -s "$app/$integration" "$command_path"
report=$(mktemp)
trap 'rm -f "$report"' EXIT
/usr/bin/open -g --stdout "$report" "$app" --args --enable-login-item
for ((i=0; i<80; i++)); do
    if grep -q '^AdminPilot shortcut=' "$report"; then cat "$report"; exit 0; fi
    sleep 0.1
done
echo "Installed. Check the menu bar for shortcut and login item status." >&2
