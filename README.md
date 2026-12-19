# <img src="docs/images/swiftsimslim-icon.webp" width="42" alt=""> SwiftSimSlim

Free up RAM and disk space on your Mac while testing across multiple iOS simulators.

[Quick start](#quick-start) · [User guide](docs/guide.md) · [Releases](https://github.com/Anywhere-Music-Player/SwiftSimSlim/releases) · [Report an issue](https://github.com/Anywhere-Music-Player/SwiftSimSlim/issues)

[![SwiftSimSlim showing the Memory Use sidebar, preview controls and five demo simulators](docs/images/swiftsimslim-table-previews.webp)](docs/images/swiftsimslim-table-previews.webp)

Switch between Table and [Grid](docs/guide.md#simulator-previews) to see running devices side by side. Turn off **Show Previews** to stop screen capture. The devices, screens and readings shown here are examples.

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

All categories start selected. Choose **Routine Only** for caches, logs and temporary files. Check the [estimated savings and what will be deleted](docs/storage.md) before confirming.

[![Cleanup categories and their effects](docs/images/swiftsimslim-settings-disk.webp)](docs/images/swiftsimslim-settings-disk.webp)

<a id="quick-start"></a>

## 🚀 Quick start

1. [Download the 26.3 source](https://github.com/Anywhere-Music-Player/SwiftSimSlim/archive/refs/tags/26.3.zip), unzip it and open `SwiftSimSlim.xcodeproj` in Xcode 27.3. Install an iOS Simulator runtime (18.5 or later for persistent slimming).
2. Select **SwiftSimSlim → My Mac** and press **⌘R**. Choose a test simulator.
3. In **Settings → Memory** and **Compatibility**, turn on the services you need. Click **Slim**, review the proposed changes and confirm.

[Restore Saved State](docs/guide.md#preview-save-export-and-restore) restores services and boot state. It cannot recover deleted files.

## 📚 Documentation

[Profiles and recovery](docs/guide.md) · [Measuring RAM](docs/memory.md) · [Storage and app data](docs/storage.md) · [Architecture, tests and contributions](docs/development.md)

Based on [simslim by Interlap / MobAI](https://github.com/MobAI-App/simslim). [MIT license](LICENSE) · Copyright (c) 2026 Interlap.
