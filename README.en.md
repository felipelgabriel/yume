<p align="center">
  <img src="Yume/Assets.xcassets/AppIcon.appiconset/yume-256.png" width="140" alt="Yume icon">
</p>

<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-escuro.png">
    <img src="docs/logo-claro.png" width="260" alt="Yume">
  </picture>
</h1>

<p align="center">A native YouTube Music client for macOS, built with SwiftUI.</p>

<p align="center"><a href="README.md">Português</a> · <b>English</b></p>

<p align="center">
  <a href="https://github.com/felipelgabriel/yume/releases/latest/download/Yume.dmg"><b>Download Yume.dmg</b></a>
</p>

![Yume’s home screen](docs/home-en.png)

## What it does

- **Your account and library:** playlists, artists, albums, liked songs, history and uploads.
- **Same audio as the website:** music plays in the official YouTube Music player, and the app shows the format it receives.
- **Now Playing:** artwork or video, lyrics, queue and song details.
- **Side panel:** queue, lyrics and related songs always at hand. Drag the edge to change its width.
- **Search** with filters, shuffle, repeat, likes and playlist creation.
- **Playlists:** save playlists from YouTube Music, remove them from your library or delete your own, always with a confirmation first.
- **Mini player** that floats above other windows.
- **Desktop widget** in two sizes, with the current song and controls.
- **In-app updates**, with what’s new in each version.
- **Appearance:** light, dark or system theme, and your choice of accent color.
- **English and Portuguese:** the app follows your Mac’s language.

![Search in Yume](docs/search-en.png)

## Installation

Requires **macOS 26 or later**. Works on Macs with Apple silicon and Intel.

1. Download [`Yume.dmg`](https://github.com/felipelgabriel/yume/releases/latest/download/Yume.dmg) and open it.
2. Drag **Yume** to the **Applications** folder.
3. Open Yume and click **Sign in with Google**.

### Widget

After opening Yume once, right-click the desktop, choose **Edit Widgets** and look for **Yume**. The controls work while the app is open.

### Updates

Starting with version 0.3, Yume checks for new versions once a day. In **Settings → Updates** you can see what’s new and update with one click, or turn on automatic installation. Every version is signed, and the app rejects files that were tampered with. If you have 0.2 or earlier, you need to download the DMG one last time.

### If macOS blocks the app

Yume isn’t notarized by Apple, so macOS may say it couldn’t verify the app. To allow it:

1. Try to open Yume once and close the warning.
2. Go to **System Settings → Privacy & Security**.
3. Scroll to the message about Yume and click **Open Anyway**.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘P | Play or pause |
| ⌘→ / ⌘← | Next / previous |
| ⌘↑ / ⌘↓ | Volume up / down |
| ⌘F | Search |
| ⌘[ / ⌘] | Back / forward |
| ⇧⌘M | Mini player |
| ⌘, | Settings |

## Privacy

You sign in on Google’s own page, opened inside the app. Yume never sees your password and has no server of its own: it talks to YouTube Music, to the Google addresses the site uses, and to GitHub to check for updates. Your session is stored on your Mac.

## Limitations

- It doesn’t download music for offline listening.
- It doesn’t remove ads. Accounts without Premium get them, just like on the website.
- It relies on how YouTube Music works internally; changes to the site may require an app update.

## Building

Requires Xcode 26 or later.

```bash
git clone https://github.com/felipelgabriel/yume.git
cd yume
open Yume.xcodeproj
```

Choose the **Yume** scheme and press ⌘R. From the terminal:

```bash
xcodebuild -project Yume.xcodeproj -scheme Yume -configuration Release build
```

The tests (⌘U) include checks against the live website, signed out and at zero volume, so they need an internet connection.

Code comments and the source text of the interface are in Portuguese; the translations live in `Shared/Localizable.xcstrings`.

## Notice

Updates use [Sparkle](https://sparkle-project.org), which is open source (MIT license).

Independent project, not affiliated with Google or YouTube. YouTube Music is a trademark of Google LLC. The songs, artists and artwork in the images are fictional.
