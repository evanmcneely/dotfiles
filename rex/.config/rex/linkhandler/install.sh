#!/bin/zsh
# Builds ~/Applications/RexLink.app and registers it for rexlink:// links.
# Run it on each Mac whose Rex app you click links in.
set -eu
here=${0:A:h}
app=$HOME/Applications/RexLink.app

mkdir -p "$HOME/Applications"
rm -rf "$app"
osacompile -o "$app" "$here/RexLink.applescript"
install -m 755 "$here/open-link" "$app/Contents/Resources/open-link"

plist=$app/Contents/Info.plist
pb() { /usr/libexec/PlistBuddy -c "$1" "$plist"; }
pb "Set :CFBundleIdentifier com.dotfiles.rexlink" 2>/dev/null || pb "Add :CFBundleIdentifier string com.dotfiles.rexlink"
pb "Add :LSUIElement bool true"
pb "Add :CFBundleURLTypes array"
pb "Add :CFBundleURLTypes:0 dict"
pb "Add :CFBundleURLTypes:0:CFBundleURLName string com.dotfiles.rexlink"
pb "Add :CFBundleURLTypes:0:CFBundleURLSchemes array"
pb "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string rexlink"

# Editing Info.plist breaks osacompile's ad-hoc signature.
codesign --force --deep --sign - "$app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app"
print "Installed $app for rexlink:// links"
