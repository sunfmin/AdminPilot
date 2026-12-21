# AdminPilot

**Click the shield or press ⌃⌥⌘A** to request administrator access through [SAP Privileges](https://github.com/SAP/macOS-enterprise-privileges). Click or press again to return to standard access. A brief banner shows the result. Right-click the shield to open the menu.

**单击菜单栏盾牌，或按一次 ⌃⌥⌘A** 即可申请管理员权限。再点或再按一次，恢复普通用户。提示在两秒后自动消失。右键打开菜单，可更换申请理由、设置登录时启动。验证和时限由 Privileges 管理。

<img src="docs/standard.png" width="338" alt="Standard account with the one-click reason picker"> <img src="docs/timed.png" width="338" alt="Timed administrator session in Simplified Chinese">

## Install with Homebrew

Requires macOS 15 or later and SAP's signed Privileges app in /Applications. Tested with Privileges 2.6.0. If you previously built from source, remove the local copy and link as described below before switching.

```sh
brew install --cask sunfmin/tap/adminpilot
open -a AdminPilot
```

The Cask installs the universal app and apsudo. Right-click the shield to enable Open at Login. To remove both, turn off Open at Login and run `brew uninstall --cask adminpilot`.

## Install from source

Building also requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
git clone https://github.com/sunfmin/AdminPilot.git
cd AdminPilot
make install
```

This builds a locally signed, unnotarized app in your Applications folder, links apsudo in ~/.local/bin and requests launch at login. macOS can require approval under System Settings → General → Login Items. Use `make build` for a build only. To uninstall or replace it, turn off Open at login, quit AdminPilot, and remove ~/Applications/AdminPilot.app and the ~/.local/bin/apsudo link.

## What a click does

- A standard account requests access with the selected reason. The default is “Running Application”. Choose a reason that describes your task. If your organization provides other presets only, right-click and choose one first. The reason can appear in your organization's audit log.
- With timed access the same gesture returns you to standard access. The app leaves accounts without a reported expiry unchanged. A precise countdown appears when the Privileges agent's expiry agrees with its command-line tool.
- **Install a package** and **Software Update** request access when needed with “Install Software” and “Update System”. After verification they open Installer or System Settings. You still control installation.
- In an interactive terminal, run `apsudo command [arguments]`. Privileges handles any reason and authentication prompts. The command goes to system sudo after a membership check. Shell startup files and sudo stay unchanged.

AdminPilot checks the SAP signature and console account before invoking PrivilegesCLI. It never enters passwords, dismisses security prompts, or requests access at startup. If your policy requires authentication the CLI cannot complete, use Privileges directly.

## Development

`make test` runs the Swift package and shell tests. `./gate.sh` also checks the project and renders the AppKit panel in English and Simplified Chinese in both appearances. It needs jq plus agent-xcode, docfit, slimfit and truefit from the sunfmin/tap Homebrew tap. The tests simulate privilege changes and query a local SAP installation read-only when available.

For a version tag matching project.yml, [the tap workflow](https://github.com/sunfmin/homebrew-tap/blob/main/.github/workflows/release.yml) runs `packaging/release.sh`, signs and notarizes the app, and prepares the Cask update. Signing credentials stay in the tap.

[MIT license](LICENSE) · Independent project, unaffiliated with SAP.
