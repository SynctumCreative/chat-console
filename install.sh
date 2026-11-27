#!/bin/zsh
# Chat Console installer: builds the app from source, puts it in ~/Applications,
# and starts it now and at every login.
set -e
cd "$(dirname "$0")"

if ! command -v swiftc >/dev/null; then
  echo "Chat Console needs Apple's command line tools to build."
  echo "Run:  xcode-select --install   then run this installer again."
  exit 1
fi

./build.sh

APP_BIN="$HOME/Applications/Chat Console.app/Contents/MacOS/ChatConsole"
PLIST="$HOME/Library/LaunchAgents/local.chatconsole.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>local.chatconsole</string>
  <key>ProgramArguments</key><array><string>$APP_BIN</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
EOF

launchctl bootout "gui/$(id -u)/local.chatconsole" 2>/dev/null || true
pkill -x ChatConsole 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"

echo ""
echo "Chat Console is running. Look for ◆ in your menu bar."
echo "Press Option + Space anywhere to open it."
