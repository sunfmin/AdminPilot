#!/bin/zsh -f
# No privileged operation, no dependency on SAP or the user's admin status.
set -eu
cd "${0:A:h}/../.."
integration=Apps/Shared/AdminPilot.zsh
[[ -x $integration ]]
/bin/zsh -n "$integration"
before=$(whence -p sudo)
source "$integration"
[[ $(whence -p sudo) == "$before" && $+functions[apsudo] == 1 ]]
if apsudo 2>/dev/null; then exit 1; else [[ $? == 64 ]]; fi
if apsudo /usr/bin/false </dev/null 2>/dev/null; then exit 1; else [[ $? == 77 ]]; fi
if "$integration" /usr/bin/false </dev/null 2>/dev/null; then exit 1; else [[ $? == 77 ]]; fi
