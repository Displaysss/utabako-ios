<p align="center">
  <img src="docs/banner.png" alt="Utabako 歌箱, a song box for Vocaloid and Japanese music" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-26%2B-08151c?style=for-the-badge&logo=apple&logoColor=white" alt="iOS 26 or newer">
  <img src="https://img.shields.io/badge/Swift-6-ff78aa?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/SwiftUI-Liquid%20Glass-34d9c8?style=for-the-badge" alt="SwiftUI with Liquid Glass">
  <a href="https://github.com/Displaysss/utabako-ios/releases/latest"><img src="https://img.shields.io/github/v/release/Displaysss/utabako-ios?style=for-the-badge&color=8f7bff&label=download" alt="Latest release"></a>
</p>

<p align="center">
  <a href="#-a-look-inside">Preview</a> ·
  <a href="#-features">Features</a> ·
  <a href="#-install">Install</a> ·
  <a href="#-connect-your-pc">Connect your PC</a> ·
  <a href="#-widgets">Widgets</a> ·
  <a href="#-build-it-yourself">Build</a>
</p>

---

## 📱 A look inside

<table>
<tr>
<td align="center" width="25%"><img src="docs/screens/music-box.png" alt="Music box screen preview" width="100%"><br><b>Music box</b></td>
<td align="center" width="25%"><img src="docs/screens/library.png" alt="Library screen preview" width="100%"><br><b>Library</b></td>
<td align="center" width="25%"><img src="docs/screens/recap.png" alt="Recap screen preview" width="100%"><br><b>Recap</b></td>
<td align="center" width="25%"><img src="docs/screens/widgets.png" alt="Widgets screen preview" width="100%"><br><b>Widgets</b></td>
</tr>
</table>

<p align="center"><sub>Previews drawn from the app's design, with made-up songs.</sub></p>

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

### 🎵 Music box
A cover inside a progress ring you can drag to seek. Add a muted **MV loop** to any song.

</td>
<td width="50%" valign="top">

### 🎤 Sing along
Timed lyrics in **Japanese, romaji or both**, plus a floating lyrics window over other apps.

</td>
</tr>
<tr>
<td valign="top">

### 📚 Library
Your **Top 10**, every song from A to Z, favourites, recently added and your own playlists.

</td>
<td valign="top">

### 🔮 Discover
Mixes built from what you play: *On repeat*, *Forgotten gems*, *Morning*, *Night* and more.

</td>
</tr>
<tr>
<td valign="top">

### 📊 Recap
Your top songs and artists for the last 7 days, 30 days, this year or all time.

</td>
<td valign="top">

### 🎨 Make it yours
Accent colour wheel, your own background picture, custom covers and five app icons.

</td>
</tr>
<tr>
<td valign="top">

### ⏱️ Lyric timing
Tap along to time a song yourself, or let your PC **auto sync** it.

</td>
<td valign="top">

### 🏷️ Your files
Import MP3, M4A, AAC or WAV. Edit tags and covers, and set a sleep timer.

</td>
</tr>
</table>

## 📲 Install

Utabako is not on the App Store, so you sideload it with [SideStore](https://sidestore.io).

**With the SideStore source (gets updates)**

1. Set up SideStore on your iPhone.
2. Add this source:
   ```
   https://github.com/Displaysss/utabako-ios/releases/latest/download/apps.json
   ```
3. Install **Utabako** from it.

**Or by hand:** download `Utabako.ipa` from the [latest release](https://github.com/Displaysss/utabako-ios/releases/latest) and open it in SideStore.

## 💻 Connect your PC

The [Utabako PC app](https://github.com/Displaysss/Utabako) can send songs to your iPhone, download new ones and time lyrics for you.

1. Put both devices on the same home Wi-Fi.
2. On your PC, open **Settings** and turn on the iPhone option.
3. Show a pairing code.
4. On your iPhone, open **Settings → Get songs from my PC**, then type the address and the 6-digit code.

> [!NOTE]
> The connection is plain HTTP meant for your home network. Don't pair on public Wi-Fi.

## 🧩 Widgets

| Where | Widgets |
| --- | --- |
| Home Screen | Player · Lyrics · Big cover · Up next · Mixes |
| Lock Screen | Song · Play · Lyric line |

## 🛠 Build it yourself

Every push builds an unsigned IPA with [GitHub Actions](.github/workflows/ipa.yml), so no Mac is needed. Pushes to `main` also publish a release.

On a Mac with Xcode 26:

```sh
brew install xcodegen
xcodegen generate
open Utabako.xcodeproj
```

```
App/        the iPhone app
Activity/   the widgets
Shared/     code used by both
```

---

<p align="center">Made for people who sing along 🎶</p>
