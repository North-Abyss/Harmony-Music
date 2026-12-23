<div align="center">

# 🚀 **This repository is the continued version of Harmony Music.**
This app is a fork of the original [Harmony Music app by anandnet](https://github.com/anandnet/Harmony-Music), with additional features and improvements actively added and maintained by **North-Abyss**.

Educational Purpose Only!

</div>

<img src="https://github.com/North-Abyss/Harmony-Music/raw/main/src/images/cover.png" width="1200" >

# Harmony Music
A cross platform app for music streaming made with Flutter(Android, Windows, linux).

# Features
* Ability to play song from Ytube/Ytube Music.
* Song cache while playing
* Radio feature support
* Background music
* Playlist creation & bookmark support
* Artist & Album bookmark support
* Import song,Playlist,Album,Artist via sharing from Ytube/Ytube Music.
* Streaming quality control
* Song downloading support
* Language support
* Skip silence
* Dynamic Theme
* Flexibility to switch between Bottom & Side Nav bar
* Equalizer support
* Android Auto support
* Synced & Plain Lyrics support
* Sleep Timer
* No Advertisment
* No Login required
* Piped playlist integration
* Cross-Platform QR Code Sharing & Scanning
* Keyboard Navigation & Shortcuts (Arrow keys for Search, Tab for focus)
* Double-tap to seek & dedicated +/- 10s buttons
* Live Lyrics translation


# Architecture
```mermaid
flowchart TD
    UI["UI Layer (Flutter - Mobile & Desktop)"] --> GetX["GetX State Management"]

    GetX --> Audio["Audio & Playback Layer"]
    GetX --> Network["Streaming & Metadata Layer"]
    GetX --> Lyrics["Lyrics & Translation Layer"]
    GetX --> Storage["Local Storage & Diagnostics"]
    GetX --> Hardware["Hardware Integration"]

    Audio --> JustAudio["just_audio (Android & iOS)"]
    Audio --> MediaKit["media_kit (Linux & Windows)"]
    Audio --> AudioService["audio_service (Background Controls)"]
    Audio --> LocalProxy["LocalProxy (Cookie & Range Forwarding)"]

    Network --> YTM["YouTube Music API"]
    Network --> Stream["InnerTube Pipeline (IOS_PRODUCER -> VISIONOS -> TVHTML5 -> IOS)"]
    Network --> Downloader["Downloader (Direct + Chunked HTTP 206)"]
    Network --> Piped["Piped API"]

    Lyrics --> LRCLib["LRCLib (Synced + Plain)"]
    Lyrics --> KuGou["KuGou (JP / KR / CN / Anime Synced)"]
    Lyrics --> LyricsOvh["lyrics.ovh (Plain Fallback)"]
    Lyrics --> Translate["Background Translation (LibreTranslate / MyMemory)"]

    Storage --> Hive["Hive DB (Cache, Bookmarks, Lyrics Offsets)"]
    Storage --> LogExport["AppLogService (Cross-Platform Log Export)"]

    Hardware --> Scanner["QR Code Scanner"]
    Scanner --> ZXing["flutter_zxing (Barcode Decoding)"]
    Scanner --> Camera["camera (Live Feed)"]
    Scanner --> FilePicker["file_picker (Desktop Fallback)"]

    subgraph Automation["CI/CD (GitHub Actions)"]
      CI["Release & Quality Workflows"] --> APK["Android APKs (Gradle 9.5 / AGP 9.3.1)"]
      CI --> LNX["Linux (DEB / RPM / AppImage)"]
      CI --> WIN["Windows (EXE Installer)"]
    end
```


# Repository Layout

The root stays intentionally simple: the Flutter app lives under `src/` with
its Dart source (`src/lib/`) and tests (`src/test/`),
Flutter platform folders and a few entry-point files. Long-form notes live in
[docs/](docs/README.md), tool configuration in [config/](config/), and local
scratch/plans in the git-ignored `workspace/`.

| Path | Purpose |
| --- | --- |
| `src/` | Flutter application (Dart source, platform targets, resources) |
| `AGENTS.md` | Generic engineering rules for contributors and AI agents |
| `run.sh` | Local runner: `./run.sh --test`, `--analyze`, `--build <target>` |
| `git-sync.sh` | Commit and release helper |
| `docs/TODO.md` | Active roadmap |
| `docs/` | CHANGELOG, known issues, release notes, architecture memory |
| `workspace/` | Git-ignored plans, change records and research |
| `config/` | Tool configuration |
| `scripts/` | Small helper scripts |

# Download
* Pleass choose one source for android apk. you won't be able to update from cross build apk source.

<a href="https://github.com/North-Abyss/Harmony-Music/releases/latest"><img src ="https://github.com/North-Abyss/Harmony-Music/raw/main/src/images/don_github.png" width = "250"></a>

## Quick Install / Update / Uninstall (curl)

The Linux helper script lives in [scripts/install.sh](scripts/install.sh) and
always fetches the latest release from GitHub (or pass `--version v1.13.5`).

### Linux — Debian / Ubuntu (`.deb`)
```bash
# Install
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- install deb

# Update
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- update deb

# Uninstall
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- uninstall deb
```

### Linux — Fedora / RHEL / openSUSE (`.rpm`)
```bash
# Install
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- install rpm

# Update
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- update rpm

# Uninstall
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- uninstall rpm
```

### Linux — Arch (`.tar.gz` → `/opt/harmonymusic`)
```bash
# Install
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- install arch

# Update
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- update arch

# Uninstall
curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- uninstall arch
```

> Tip: On Linux you can also omit the target (`deb`/`rpm`/`arch`) to auto-detect your distro.

# Troubleshoot
* if you are facing Notification control issue or music playback stopped by system optimization, please enable ignore battery optimization option from settings

# License
```
Harmony Music is a free software licensed under GPL v3.0 with following condition.

- Copied/Modified version of this software can not be used for 'non-free' and profit purposes.
- You can not publish copied/modified version of this app on closed source app repository
  like PlayStore/AppStore.

```


# Disclaimer
```
This project has been created while learning & learning is the main intention.
This project is not sponsored or affiliated with, funded, authorized, endorsed by any content provider.
Any Song, content, trademark used in this app are intellectual property of their respective owners.
Harmony music is not responsible for any infringement of copyright or other intellectual property rights that may result
from the use of the songs and other content available through this app.

This Software is released "as-is", without any warranty, responsibility or liability.
In no event shall the Author of this Software be liable for any special, consequential,
incidental or indirect damages whatsoever (including, without limitation, any 
other pecuniary loss) arising out of the use of inability to use this product, even if
Author of this Sotware is aware of the possibility of such damages and known defect.
```

# Learning References & Credits
<a href = 'https://docs.flutter.dev/'>Flutter documentation</a> - a best guide to learn cross platform Ui/app developemnt<br/>
<a href = 'https://suragch.medium.com/'>Suragch</a>'s Article related to Just audio & state management,architectural style<br/>
<a href = 'https://github.com/sigma67'>sigma67</a>'s unofficial ytmusic api project<br/>
App UI inspired by <a href = 'https://github.com/vfsfitvnm'>vfsfitvnm</a>'s ViMusic<br/>
Synced lyrics provided by <a href = 'https://lrclib.net' >LRCLIB</a> <br/>
<a href = 'https://piped.video' >Piped</a> for playlists.<br/>
<a href = 'https://github.com/deniscerri/ytdlnis' >ytdlnis</a> for reference implementations.<br/>
<a href = 'https://github.com/yt-dlp/yt-dlp' >yt-dlp</a> for reference streaming architecture.

#### Major Packages used
* just_audio: ^0.9.46  -  audio player for android
* media_kit: ^1.1.11 - audio player for linux and windows
* audio_service: ^0.18.17 - manage background music & platform audio services
* get: ^4.7.1 -  package for high-performance state management, intelligent dependency injection, and route management
* youtube_explode_dart: Third party package to provide song url
* hive: ^2.2.3 - offline db used
* hive_flutter: ^1.1.0
* flutter_zxing: ^2.3.0 - cross-platform QR barcode scanning


