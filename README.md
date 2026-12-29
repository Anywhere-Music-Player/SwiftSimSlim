<h1 align="center">
  <img src="docs/images/swiftsimslim-icon.webp" width="88" height="88" alt=""><br>
  SwiftSimSlim
</h1>

<p align="center">
  <strong>Reduce RAM and disk usage for iOS simulators on your Mac.</strong><br>
  Compare running simulators side by side, choose which services to keep and clear cached files.
</p>

<p align="center">
  <strong><a href="#quick-start">Quick start</a></strong> ·
  <a href="docs/guide.md">User guide</a> ·
  <a href="https://github.com/Anywhere-Music-Player/SwiftSimSlim/releases">Releases</a> ·
  <a href="https://github.com/Anywhere-Music-Player/SwiftSimSlim/issues">Report an issue</a>
</p>

<p align="center">
  <a href="docs/images/swiftsimslim-table-previews.webp"><img src="docs/images/swiftsimslim-table-previews.webp" width="880" alt="SwiftSimSlim showing the Memory Use sidebar, preview controls and five demo simulators"></a>
</p>

<p align="center">
  Switch between Table and <a href="docs/guide.md#simulator-previews">Grid</a>. Turn off <strong>Show Previews</strong> to stop screen capture.<br>
  <em>Demo devices with sample screens and readings.</em>
</p>

<a id="settings"></a>

## ⚙️ Settings

Press **⌘,** to open Settings. Review your choices before applying a profile or cleaning a simulator.

### 🧠 Memory

Turn off optional services to reduce [resident RAM](docs/memory.md). Leave a service on if your app needs it. Changes take effect when you apply the profile.

[![Optional services by category](docs/images/swiftsimslim-settings-memory.webp)](docs/images/swiftsimslim-settings-memory.webp)

### 🧪 Compatibility

Keep [UI testing and accessibility services](docs/guide.md#additional-service-controls) enabled for XCUITest and VoiceOver. Turn on **Background Downloads** if your app transfers files while suspended.

[![UI testing and accessibility switches](docs/images/swiftsimslim-settings-compatibility.webp)](docs/images/swiftsimslim-settings-compatibility.webp)

### 💾 Disk Cleanup

All regular cleanup categories start selected. Choose **Routine Only** for caches, logs and temporary files. Check the [estimated savings and what will be deleted](docs/storage.md) before confirming.

Use [Review Large Apps…](docs/storage.md#large-apps) to uninstall apps over 100 MB across selected simulators. This separate action permanently removes their private data after confirmation.

[![Cleanup categories and their effects](docs/images/swiftsimslim-settings-disk.webp)](docs/images/swiftsimslim-settings-disk.webp)

<a id="quick-start"></a>

## 🚀 Quick start

1. [Download the 26.4 source](https://github.com/Anywhere-Music-Player/SwiftSimSlim/archive/refs/tags/26.4.zip), unzip it and open `SwiftSimSlim.xcodeproj` in Xcode 27.3. Install an iOS Simulator runtime (18.5 or later for persistent slimming).
2. Select **SwiftSimSlim → My Mac** and press **⌘R**. Choose a test simulator.
3. In **Settings → Memory** and **Compatibility**, turn on the services you need. Click **Slim**, review the proposed changes and confirm.

You can also [create a simulator](docs/guide.md#create-a-simulator) with Maximum Slim or [apply your profile without booting](docs/guide.md#slim-without-booting) one or more existing simulators.

[Restore Saved State](docs/guide.md#preview-save-export-and-restore) restores services and boot state. It cannot recover deleted files.

## 📚 Documentation

[Profiles and recovery](docs/guide.md) · [Measuring RAM](docs/memory.md) · [Storage and app data](docs/storage.md) · [Architecture, tests and contributions](docs/development.md)

Based on [simslim by Interlap / MobAI](https://github.com/MobAI-App/simslim). [MIT license](LICENSE) · Copyright (c) 2026 Interlap.
