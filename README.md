# FolderTinder

A tiny native macOS app for decluttering a folder, one file at a time. Pick a folder, look at each item, and press **Keep** or **Delete**. That's the whole app.

![FolderTinder showing a photo with Delete and Keep buttons](docs/screenshot.jpg)

It's built for the folders that fill up on their own, like Downloads and the Desktop: open one, swipe through it with the arrow keys, and you're done in a few minutes.

## Features

- **Opens straight to a folder picker.** There is no empty window: the app starts by asking which folder to sort, like a native Apple utility.
- **One item at a time.** Every file and subfolder directly inside the folder becomes a card, in name order. Hidden files are skipped, and subfolders aren't opened: each one is a single card with a large folder icon.
- **Real previews.** Previews come from Apple's Quick Look, the same previewer Finder uses: images, PDFs, video and audio (no autoplay), text and code, CSV, SVG, Office and iWork files. Anything Quick Look can't preview shows its icon and name.
- **Delete moves to the Trash.** Nothing is deleted permanently. A small trash can in the corner opens its lid, the file flips in, and the lid closes. With Reduce Motion on, the file fades out instead.
- **Undo.** Cmd Z takes back your choices one at a time, back to the start of the folder. Undoing a Delete puts the file back where it was, out of the Trash. Redo works too.
- **An info line, not a dashboard.** Under the preview: name, size, when it was added to the folder and when it was last opened, for example `IMG_2041.jpg · 4.2 MB · Added 3mo ago · Opened 1w ago`.
- **Open it to check.** A button on the preview's top-right corner (or Cmd Down) opens the file in its default app, or a folder in Finder, without leaving FolderTinder.
- **Picks up where you stopped.** Open the same folder again and it resumes after the last item you decided on. File > Start Over goes back to the top.
- **Glass design.** The window uses Liquid Glass on macOS 26 and later, and the system's translucent material on macOS 14 and 15. It follows the system's light or dark appearance.

## Keyboard

| Key | Action |
| --- | --- |
| Left arrow | Delete (move to the Trash) |
| Right arrow | Keep |
| Cmd Down arrow | Open in the default app, or a folder in Finder |
| Cmd Z / Shift Cmd Z | Undo / Redo |
| Cmd O | Open another folder |
| Shift Cmd R | Start Over: sort the folder from the first item again |
| Cmd W | Close the window (quits the app) |

## Requirements

- macOS 14 Sonoma or later. Liquid Glass needs macOS 26 or later; earlier versions get the translucent material.
- To build: Xcode (built with Xcode 27) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

## Build and run

Clone the repo, then build and open a debug build:

```bash
git clone https://github.com/tulburg/FolderTinder.git
```

```bash
cd FolderTinder && ./scripts/run.sh
```

`scripts/run.sh` regenerates the Xcode project from `project.yml`, builds into `./build` and opens the app. You can also open `FolderTinder.xcodeproj` in Xcode and press Run.

### Release build

```bash
xcodebuild -project FolderTinder.xcodeproj -scheme FolderTinder -configuration Release -derivedDataPath build build
```

```bash
ditto build/Build/Products/Release/FolderTinder.app /Applications/FolderTinder.app
```

The app is ad-hoc signed, which is enough to run it on the Mac that built it. To share a build with other Macs, sign it with a Developer ID and notarize it.

## How it works

### Choices and the Trash

Keep leaves the item alone. Delete calls `FileManager.trashItem`, so every deletion can be recovered from the Trash in Finder, and FolderTinder remembers where each item went so Undo can move it back. If an item can't be moved (it's locked, or you lack permission), the error shows in red under the preview and the app moves on.

### History

Where you stopped in each folder is kept in one plain text file, one line per folder: the folder's path, a tab, and the name of the last item decided.

```
~/Library/Containers/com.tulburg.FolderTinder/Data/Library/Application Support/FolderTinder/history.txt
```

It's written after every Keep or Delete, and Undo moves it back. Resuming is by name: opening the folder again starts at the first item whose name sorts after the saved one. A file added later whose name sorts before that point is skipped until you choose File > Start Over, which clears the folder's line.

### Sandbox and permissions

FolderTinder is sandboxed and asks for nothing up front. It can only read and change the folder you pick in the open panel. Its entitlements:

| Entitlement | Why |
| --- | --- |
| `com.apple.security.app-sandbox` | Runs in the App Sandbox. |
| `com.apple.security.files.user-selected.read-write` | Read and trash items in the folder you choose. |
| `com.apple.security.network.client` | Quick Look draws CSV, SVG, spreadsheet and similar previews with WebKit, which needs this inside the sandbox, even for local files. Without it those previews spin forever. FolderTinder itself makes no network requests. |

## Project layout

```
FolderTinder/
  main.swift               starts NSApplication
  AppDelegate.swift        folder picker at launch, the glass window, Start Over
  MainMenu.swift           app, File, Edit and Window menus
  SortingView.swift        the keep / delete window: preview card, info line, buttons,
                           trash can, Delete animation, done state, Open button
  SortingModel.swift       the stack of items, Keep, Delete, undo, counts
  PreviewView.swift        Quick Look preview, icon and name for folders and unknown types
  ItemInfo.swift           size, date added and last opened for the info line
  History.swift            the one-line-per-folder history file
  FolderTinder.entitlements
project.yml                XcodeGen project definition (the .xcodeproj is generated from it)
scripts/run.sh             build and open a debug build
docs/                      README screenshot
.spill/                    the project's spec board (see below)
```

### Debug-only launch options

Debug builds accept two arguments, so the app can be tested without clicking through the system's open panel. Release builds don't include them.

```bash
open build/Build/Products/Debug/FolderTinder.app --args -FTOpenFolder ~/Downloads
```

`-FTOpenFolder <path>` skips the open panel and opens that folder. Note that the sandbox only grants access to folders picked in the panel, so in practice this works for folders inside the app's own container.

## Specs

FolderTinder was specified and built on a [Spill](https://github.com/tulburg/Spill) board. The `.spill/` folder holds it: the project brief, every spec (`S-n`), question (`Q-n`) and decision (`D-n`) as a Markdown file, the designs, and an append-only event log. It's readable without Spill; start with `.spill/BRIEF.md` and `.spill/cards/`.

## Credits

Inspired by [KeepOrDelete](https://github.com/COSC481W-2025Winter/KeepOrDelete).
