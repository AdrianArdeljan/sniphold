# SnipHold

**Capture it. Keep it in sight.**

SnipHold is a free, open-source screenshot tool for macOS. Capture a disappearing error, cover private details and draw an arrow. Press **F** to keep the screenshot above your other windows while you write a bug report.

![SnipHold covers a fictional email, points to error E17 and pins the image beside a bug report.](docs/sniphold-demo.gif)

[Watch the four-minute walkthrough on YouTube](https://www.youtube.com/watch?v=Zi_wRtRI9-E) to see how to capture a disappearing error and paste the marked screenshot into a bug report.

SnipHold runs from the menu bar. No account, background recording, ads, tracking, subscriptions or paid features.

## Build and open

Use macOS 14.2 or later with Swift 5.10 or newer. To try SnipHold, you can use Apple’s free Command Line Tools. Full Xcode works too.

1. [Download the Beta 2 source ZIP](https://github.com/AdrianArdeljan/sniphold/archive/refs/tags/v1.0.0-beta.2.zip) and unzip it. If you already have the source, use that folder.
2. Open **Terminal**. If you don’t have Apple’s developer tools, run `xcode-select --install` and wait for the installer to finish. If you use Xcode, open it once to finish setup.
3. In Terminal, type `cd` followed by a space. Drag the unzipped folder containing `Package.swift` from Finder into Terminal, then press Return.
4. Copy this command into Terminal and press Return.

```sh
bash Scripts/build.sh && open dist/SnipHold.app
```

The first build can take a few minutes. The script signs the app for local use and the command opens it when the build succeeds. To keep SnipHold in Applications, quit it and drag `SnipHold.app` from the `dist` folder into Applications.

**Running tests?** Use full Xcode for `swift test`. The standalone Command Line Tools can build the app but may lack XCTest.

## Pin your first screenshot

1. Open SnipHold and choose **Try Sample**. If the welcome window is closed, click the viewfinder in the menu bar and choose **Welcome to SnipHold** to reopen it.
2. Press **A** and drag to draw an arrow. Press **F** to pin the marked area above your other windows.
3. Drag the pin to move it, scroll to zoom or double-click to close it.

The sample, **Open Image…** and **Edit Clipboard Image** work without screen capture permission.

## Capture your screen

Choose **Capture Area** from the menu bar or press **⇧⌘2**. If the shortcut is taken, SnipHold tries another preset and displays the active shortcut on the welcome screen. Change it or turn it off in **Capture Shortcut**.

On your first capture, allow SnipHold in **System Settings → Privacy & Security → Screen & System Audio Recording**. Quit and reopen SnipHold if macOS asks. SnipHold captures a still image only when you request one.

**Still asked for permission when SnipHold is already turned on?** By default, each changed build looks like a new app to macOS, so the old permission stops working. Quit SnipHold, run this command in Terminal, then reopen SnipHold and allow access again.

```sh
tccutil reset ScreenCapture local.sniphold.capture
```

If you rebuild often and have a code signing certificate, use it to keep the permission across rebuilds. Run `security find-identity -v -p codesigning` to find its name, then build with `SNIPHOLD_SIGN_IDENTITY="certificate name" bash Scripts/build.sh`. Allow access once more after switching to the certificate. This option works with the latest source from `main`, not the Beta 2 ZIP.

## Select and annotate

Drag on one display. The readout shows the final pixel dimensions. Start a new selection outside the existing one, or use the pointer tool to drag its handles. Moving the crop keeps annotations in place on the underlying image. Drag a mark with the pointer to move it. Click a mark and press Delete to remove it. Delete leaves other marks alone when nothing is selected. Press Return to finish typing a label.

| Control | Action |
| --- | --- |
| ⌘A | Select the entire display or image |
| V | Move the crop or a mark |
| P, L, A | Pen, line, arrow |
| R, O | Rectangle, ellipse |
| H, T, N | Highlighter, text, numbered step |
| B | Cover an area in opaque black |
| C or right-click | Change color and thickness for new marks |
| Shift while drawing | Constrain lines and arrows to 45° steps, draw squares or circles |
| Arrow keys, with Shift for larger steps | Nudge the crop or selected mark |
| ⌘Z, ⇧⌘Z | Undo and redo markup |
| Tab | Hide or reveal the toolbar |
| ⌘C or Return | Copy the crop with its marks |
| ⌘S, ⇧⌘S | Save PNG or JPEG |
| ⌘P | Print |
| F | Pin the result above other windows |
| Esc | Dismiss text input or cancel capture |

Right-click a pin to save or copy it. **Close All Pins** is in the menu bar.

The Share button opens the macOS share picker. No screenshot is uploaded automatically. Only the final crop and visible marks are exported. SnipHold has no built-in upload service, public links or web image search.

## Test previews

The tests use synthetic images, an offscreen editor window and a private pasteboard. To save welcome, editor and output previews after the first build, run `SNIPHOLD_PREVIEWS="$PWD/.build" swift test --filter EditorTests`. Real screen capture requires a logged-in session and permission.

## Help improve SnipHold

[Report a bug or contribute a change](CONTRIBUTING.md). Use fictional data for examples. Please report potential privacy issues [privately](SECURITY.md).

## Support

SnipHold is free and always will be. Every feature is included. If it saves you time, share it with a teammate or leave an optional tip.

**[🍺 Buy me a beer](https://ko-fi.com/adrianardeljan)**

You can also find this link in the menu bar under **About SnipHold**.

## License

[MIT](LICENSE) © 2026 Adrian Ardeljan
