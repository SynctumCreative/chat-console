#!/bin/zsh
# Removes Chat Console and stops it starting at login. Your Claude chats are not touched.
launchctl bootout "gui/$(id -u)/local.chatconsole" 2>/dev/null || true
pkill -x ChatConsole 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/local.chatconsole.plist"
rm -rf "$HOME/Applications/Chat Console.app"
echo "Chat Console removed."
