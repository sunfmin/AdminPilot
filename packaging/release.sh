#!/bin/bash
# homebrew-tap's release.yml signs the app and fills in the final ZIP's URL and digest.
set -euo pipefail
if [[ $# != 3 || $1 != build || ! $2 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "usage: packaging/release.sh build vX.Y.Z outdir" >&2
    exit 64
fi
version=${2#v}
mkdir -p "$3"
out=$(cd "$3" && pwd)
cd "$(dirname "$0")/.."
make test build
app=.build/release/Build/Products/Release/AdminPilot.app
plist=$app/Contents/Info.plist
actual=$(plutil -extract CFBundleShortVersionString raw "$plist")
if [[ $actual != "$version" ]]; then
    echo "Tag $2 does not match AdminPilot $actual" >&2
    exit 1
fi
[[ $(plutil -extract CFBundleIdentifier raw "$plist") == io.github.sunfmin.adminpilot ]]
test -x "$app/Contents/Resources/AdminPilot.zsh"
test ! -e "$out/AdminPilot.app"
ditto "$app" "$out/AdminPilot.app"
cat > "$out/adminpilot.rb" <<CASK
cask "adminpilot" do
  version "$version"
  sha256 "@SHA256@"

  url "@URL@"
  name "AdminPilot"
  desc "Toggle temporary administrator access from the menu bar with SAP Privileges"
  homepage "https://github.com/sunfmin/AdminPilot"

  depends_on macos: ">= :sequoia"

  app "AdminPilot.app"
  binary "#{appdir}/AdminPilot.app/Contents/Resources/AdminPilot.zsh", target: "apsudo"

  uninstall quit: "io.github.sunfmin.adminpilot"

  zap trash: "~/Library/Preferences/io.github.sunfmin.adminpilot.plist"

  caveats <<~EOS
    Requires SAP Privileges in /Applications. Launch AdminPilot to enable the
    menu bar icon and hotkey. Right-click the shield to enable Open at Login.
  EOS
end
CASK
