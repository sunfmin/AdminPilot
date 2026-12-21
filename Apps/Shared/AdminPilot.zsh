#!/bin/zsh -f
# Explicit, interactive integration for the system sudo command. No shell hooks.
function apsudo {
    emulate -L zsh
    if (( $# == 0 )); then
        print -u2 'Usage: apsudo command [arguments ...]'
        return 64
    fi
    if [[ ! -t 0 || ! -t 1 || ! -t 2 ]]; then
        print -u2 'AdminPilot requires an interactive terminal.'
        return 77
    fi
    local account cli
    account=$(/usr/bin/id -un) || return 1
    if [[ $account != "$(/usr/bin/stat -f %Su /dev/console)" ]]; then
        print -u2 'Sign in to the local Mac before requesting access.'
        return 77
    fi
    if ! /usr/sbin/dseditgroup -o checkmember -m "$account" admin >/dev/null; then
        cli=/Applications/Privileges.app/Contents/MacOS/PrivilegesCLI
        /usr/bin/codesign --verify -R='anchor apple generic and identifier "corp.sap.privileges.cli" and certificate leaf[subject.OU] = "7R5ZEU67FQ"' "$cli" || return 1
        # SAP owns the reason prompt and any authentication. Never send command arguments as a reason.
        "$cli" --add || return 1
        /usr/sbin/dseditgroup -o checkmember -m "$account" admin >/dev/null || return 1
    fi
    /usr/bin/sudo -- "$@"
}

if [[ $ZSH_EVAL_CONTEXT == toplevel ]]; then
    apsudo "$@"
fi
