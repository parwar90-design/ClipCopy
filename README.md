# ClipCopy

A tiny macOS menu-bar clipboard app, written in Swift (SwiftUI + AppKit). No Xcode project needed.

## Features

- **⌃V (Control-V) anywhere** opens a clipboard list right at your mouse pointer, like Win+V on Windows.
  - ↑ / ↓ to choose, **Return** or click to paste, **1–9** for quick picks, **Esc** to close.
  - Picking an item copies it and pastes it into the app you were in.
- **Saved snippets** (pinned at the top of the list), kept between launches.
- **Recent clipboard history**: the last 25 things you copied in any app.
- **Menu-bar window** (click the clipboard icon) to type text and copy it, and to add or delete snippets.
- **Start at login** switch.

## Build

Requires macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`).

```bash
./build.sh
```

This produces `ClipCopy.app` next to the script. Drag it into `/Applications` and open it.

## Permissions

To paste automatically, ClipCopy needs **Accessibility** access
(System Settings › Privacy & Security › Accessibility). Without it, the chosen item is just copied
and you press ⌘V yourself. The ⌃V shortcut itself needs no permission.

Because the build is ad-hoc signed, macOS may ask for Accessibility access again after each rebuild.
