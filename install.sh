#!/bin/zsh
# Puts build/Kertik.app in ~/Applications and has macOS open it at login. Run build.sh first.
# To undo: launchctl bootout gui/$(id -u)/app.kertik.Kertik, then delete the app and the plist below.
set -e
cd "$(dirname "$0")"
label=app.kertik.Kertik
agent=~/Library/LaunchAgents/$label.plist
app=~/Applications/Kertik.app
[ -x build/Kertik.app/Contents/MacOS/Kertik ] || { echo "run ./build.sh first" >&2; exit 1; }
launchctl bootout gui/$(id -u)/$label 2>/dev/null && sleep 1 || true
rm -rf "$app"
ditto build/Kertik.app "$app"
# Opens at login, again after a crash, but not after Quit.
cat > "$agent" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>$app/Contents/MacOS/Kertik</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
</dict>
</plist>
PLIST
plutil -lint -s "$agent"
launchctl bootstrap gui/$(id -u) "$agent"
echo "$app is open and will open at login"
