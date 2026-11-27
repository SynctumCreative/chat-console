# ◆ Chat Console

**A quick switcher for your Claude chats.** Press **⌥ Space** anywhere on your Mac, pick a chat with the arrow keys, hit **Enter**, and Claude opens straight to it.

Inspired by the FX Console plugin for After Effects: one shortcut, a list, and you're there.

![Chat Console](docs/screenshot.png)

**Website:** https://synctumcreative.github.io/chat-console/

## What it does

- **⌥ Space from any app** opens a list of your Claude Code chats, most recently used first. The highlight starts on the chat you were in before, so ⌥ Space then Enter jumps back.
- **Type to filter**, **↑ / ↓** to move, **Enter** to open, **Esc** to close.
- **Live status dots:**
  - 🟠 pulsing orange: Claude is still working in that chat.
  - 🔵 blue: it finished and you haven't looked yet.
- **Menu bar counts:** the ◆ in your menu bar shows how many chats are working and how many are done, so you know when a take is ready.
- **Colour by emoji:** start a chat's name with an emoji (rename it in Claude's sidebar) and its row is tinted that emoji's colour. 🍕 one project, 🦖 another, 🐙 a third… you find chats by colour before you read a word.

## Install

You need a Mac with the **Claude desktop app** and Apple's command line tools (`xcode-select --install` if you don't have them).

```bash
git clone https://github.com/SynctumCreative/chat-console.git ~/ChatConsole && ~/ChatConsole/install.sh
```

That builds the app into `~/Applications/Chat Console.app`, starts it, and sets it to start when you log in. Look for **◆** in your menu bar.

**Update:** `cd ~/ChatConsole && git pull && ./install.sh`
**Remove:** `~/ChatConsole/uninstall.sh` (your Claude chats are not touched)

## Good to know

- It works with chats in the **Code tab of the Claude desktop app** on macOS.
- It reads the files the Claude app keeps on your Mac and opens chats with the app's own `claude://` links. Nothing leaves your computer, and it needs no special permissions.
- It relies on how the Claude app stores chats, which Anthropic doesn't officially support. A Claude update could break it until it's patched.
- If another app already uses ⌥ Space, change the key in `registerHotKey()` in `main.swift` and run `./install.sh` again.

## License

MIT
