<div align="center">
  <img src="docs/images/swiftsimslim-icon.png?v=61ad3b3f" alt="SwiftSimSlim icon with a white phone outline and RAM module on blue" width="144" height="144">
  <h1>SwiftSimSlim</h1>
  <p>Reduce the RAM used by iOS simulators, reclaim disk space, and see running devices side by side.</p>
  <p>
    <a href="https://github.com/Anywhere-Music-Player/SwiftSimSlim/releases/latest"><img src="https://img.shields.io/github/v/release/Anywhere-Music-Player/SwiftSimSlim" alt="Latest release"></a>
    <img src="https://img.shields.io/badge/platform-macOS-007AFF" alt="Platform: macOS">
    <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&amp;logoColor=white" alt="Swift 6">
    <img src="https://img.shields.io/badge/UI-SwiftUI-007AFF" alt="UI: SwiftUI">
    <a href="LICENSE"><img src="https://img.shields.io/github/license/Anywhere-Music-Player/SwiftSimSlim" alt="MIT license"></a>
  </p>
  <p>
    <a href="#quick-start"><strong>Build &amp; run</strong></a> ·
    <a href="https://github.com/Anywhere-Music-Player/SwiftSimSlim/releases/latest">Download source</a> ·
    <a href="#documentation">Documentation</a> ·
    <a href="https://github.com/Anywhere-Music-Player/SwiftSimSlim/releases">Releases</a> ·
    <a href="https://github.com/Anywhere-Music-Player/SwiftSimSlim/issues">Issues</a>
  </p>
</div>

A booted iOS simulator runs background services for features such as Siri, Spotlight, widgets, and photo analysis. **SwiftSimSlim helps save RAM on your Mac by disabling optional services your tests can run without.** Stopping those processes frees memory for Xcode, your app, and other simulators. Choose the features you want to keep, preview the changes, and restore the saved service state when you need it.

<p align="center">
  <a href="docs/images/swiftsimslim-screen-grid.png"><img src="docs/images/swiftsimslim-screen-grid.png" alt="SwiftSimSlim Grid with iPhone and iPad screen previews alongside a shutdown simulator" width="1000"></a>
</p>

## How much RAM can it save?

For a sense of scale, the original **simslim** project measured one simulator at **4.0 GB stock and 0.9 GB slimmed** on a 16 GB M1 Pro, with the same settling time. That 3.1 GB difference is an upstream measurement. Your result in SwiftSimSlim depends on the runtime, the services already running, the profile, and the app under test. [Upstream benchmark](https://github.com/MobAI-App/simslim/blob/7c52e891021e0bef13401f8c8ef0a10ced6e7eec/README.md#numbers)

To measure savings on your Mac, run your app in a booted simulator and note **Resident RAM**. Apply a profile in **Memory Use**, reopen the same app, allow the same settling time, then choose **Refresh RAM** from the row menu. Compare the two **Resident RAM** readings.

### Reading the RAM column

Click **Resident RAM** to open the breakdown for a running simulator. These three readings came from the same iPhone Duo sample on iOS 27.3 with 51 processes.

| Reading | Example | What it measures |
| --- | ---: | --- |
| **Resident RAM** | 174.7 MB | Estimated memory currently resident for the simulator’s process tree. Pages shared within that tree count once. Other simulators can share some of the same pages. |
| **Compressed or swapped** | 1.76 GB | Original size of pages that macOS compressed or moved to swap. macOS reports them together. The physical space occupied by this simulator’s compressed pages is unknown. |
| **Process footprint** | 1.94 GB | Sum of the memory that macOS charges to the individual processes, including compressed pages. This was the main RAM reading in earlier releases. |

The readings overlap. Use **Resident RAM** for a before-and-after comparison, or **Process footprint** when comparing with earlier releases. [Resident RAM release notes](docs/releases/26.2.2.md)

## 🆕 What's new in 26.3

[Explore Settings](#settings) to choose which services to keep. In **Services Monitor → Managed**, compare your saved profile with a running simulator. **Stop** cancels a batch and its queued work while keeping completed changes. The **Resident RAM** popover can now request a rebuild for a missing runtime cache.

[Read the 26.3 release notes](docs/releases/26.3.md)

## 🖥️ Simulator previews

- **Grid** shows the screens of several running simulators side by side. Visible screens refresh every four seconds by default, with up to four captures at once. Shutdown devices have a placeholder.
- **Table** keeps the service state, disk size, and RAM columns in view. Use the small and large screen icons to resize previews. **Show Previews** controls capture in both layouts. Turn it off to stop capturing screens.
- **Settings → Memory → Profile Files** imports and exports service selections as JSON compatible with the upstream CLI. Import a profile, review the selected services, then apply it with **Slim**.
- When an orange triangle appears next to **Resident RAM**, click it to see why macOS may keep private copies of library pages. If optional services are still enabled, **Review Optional Services…** previews changes for that simulator. A fully slim device shows that all managed optional services are already disabled. [RAM warning release notes](docs/releases/26.2.1.md)

<p align="center">
  <a href="docs/images/swiftsimslim-table-previews.png"><img src="docs/images/swiftsimslim-table-previews.png" alt="Table with Show Previews enabled, screen thumbnails beside device names, and per-device actions" width="1000"></a>
</p>

These [26.2 examples](docs/releases/26.2.md) show a sample device list with screen captures from iOS 27.3 simulators. In 26.3 the same preview controls stay visible when switching layouts.

<a id="settings"></a>

## ⚙️ Settings

Open **SwiftSimSlim → Settings** with **⌘,** or use the shortcuts at the bottom of the main sidebar. Changes are saved locally. Apply the profile when you are ready to change a simulator.

| Switch | When you apply the profile |
| --- | --- |
| **On** | The service is allowed to run when needed. |
| **Off** | SwiftSimSlim disables the service. |

**Compatibility** groups services by the risk of disabling them for UI tests. The four high-risk switches start on. Leave them on for XCUITest and VoiceOver. If your app transfers files while suspended, turn on **Background Downloads**.

[![Compatibility settings with separate On and Off explanations and four high-risk switches enabled](docs/images/swiftsimslim-settings-compatibility.png)](docs/images/swiftsimslim-settings-compatibility.png)

| Memory | Disk Cleanup |
| --- | --- |
| [![Memory settings with optional services and risk levels](docs/images/swiftsimslim-settings-memory.png)](docs/images/swiftsimslim-settings-memory.png) | [![Disk Cleanup settings with category switches and impact descriptions](docs/images/swiftsimslim-settings-disk.png)](docs/images/swiftsimslim-settings-disk.png) |

Select an image to open it at full size.

- **General** controls boot state and restores defaults. Resetting defaults keeps per-device idle preferences and saved recovery points.
- **Memory** starts at **Maximum Slim**. Turn on categories or individual services to keep them available. Search by label or description. Estimated RAM values can overlap.
- **Disk Cleanup** starts with every supported category selected. **Routine Only** selects caches, logs and temporary files. Changes also appear in the Disk Size sidebar. Check the consequences of removing downloads and personalization history before confirming.
- **Automation** sets the default for new idle checks and the minimum idle time. Existing per-device choices take precedence.
- **Appearance** controls table and grid layouts, preview size and refresh interval. **About** shows the build version and release links.

## Other tools

| Tool | What you can do |
| --- | --- |
| Service profiles | Keep the categories or individual services your app needs. Preview each change, save the original state, and restore it later. A booted simulator can apply a profile without restarting. |
| Full Slim & Clean | Apply a service profile and clear selected disk categories together. Review each step in the confirmation. Installed apps and their durable data are preserved. |
| Disk analysis | See where a simulator’s disk space goes and how much the selected cleanup categories can reclaim. |
| Apps & Data | See installed apps ordered by size, uninstall one, or selectively delete its documents and private data. |
| Wallpapers | Clean generated wallpaper textures, or explicitly reset and disable wallpapers for a black background. |
| Device management | Boot, shut down, rename, clone, erase, or delete a simulator. Track progress per device, with up to two heavy operations at once. |

<details>
<summary><strong>See the disk cleanup, app storage, and wallpaper tools</strong></summary>

These earlier screenshots use sample devices and files. The current cleanup settings are shown [above](#settings).

**Disk Cleanup** shows the selected size, categories, and per-device progress.

![Disk cleanup with seven sample simulators](docs/images/swiftsimslim-disk-cleanup.png)

**Apps & Data** shows installed apps and their private storage.

![Apps and private data inventory](docs/images/swiftsimslim-apps-data.png)

**Full Slim & Clean** lets you select the profile and cleanup steps.

![Full Slim and Clean confirmation](docs/images/swiftsimslim-full-cleanup.png)

**Wallpaper controls** offer cache cleanup and a separate wallpaper reset.

![Wallpaper cleanup controls](docs/images/swiftsimslim-wallpaper-controls.png)

![Disable Wallpapers confirmation](docs/images/swiftsimslim-disable-wallpapers.png)

</details>

Earlier release notes cover [wallpaper controls](docs/releases/26.1.2.md), [device management services](docs/releases/26.1.1.md), and [Full Slim & Clean](docs/releases/26.1.md).

## Quick start

### Install from source

You need a Mac with Xcode and its simulator tools, plus an installed iOS Simulator runtime. **Persistent slimming requires iOS 18.5 or later.** The release was built with Xcode 27.3 and uses its JSON project format. See the [verification matrix](#safety-and-test-matrix) for the recorded environment and its limits.

Download the [26.3 source archive](https://github.com/Anywhere-Music-Player/SwiftSimSlim/archive/refs/tags/26.3.zip) or check out the release with Git.

```sh
git clone --branch 26.3 https://github.com/Anywhere-Music-Player/SwiftSimSlim.git
cd SwiftSimSlim
open SwiftSimSlim.xcodeproj
```

In Xcode, select **SwiftSimSlim → My Mac**, then press **Cmd-R** to build and launch.

### Apply your first profile

1. Select a simulator in the app. Use a disposable device or clone it first if you want to keep a separate copy.
2. Choose the service categories to keep enabled for your app’s workflow.
3. Choose **Service State → Preview Service Changes**, inspect the planned labels, then apply the profile. **Slim** also presents this preview before applying.
4. Follow progress and command details in Activity. Use **Restore Saved State** to return to the saved managed-service profile, or **Unslim** to enable all managed services.

Disabling services can affect features that depend on them. A saved service state is not an app-data backup and cannot undo Erase or disk cleanup. [Read the recovery behavior and limits](#preview-save-export-and-restore) before changing a device you rely on.

## Documentation

- [Architecture and comparison with simslim](#why-swift)
- [How slimming works](#how-slimming-avoids-unnecessary-work)
- [Preview, save, export, and restore](#preview-save-export-and-restore)
- [Apply a profile without restarting](#apply-a-profile-without-restarting)
- [Disk analysis and cleanup](#disk-analysis-and-cleanup)
- [Full Slim & Clean](#full-slim--clean)
- [Apps & Data](#inspect-apps-and-selectively-delete-private-data)
- [Safety evidence and reproducible checks](#safety-and-test-matrix)
- [Measured service-update time](#measured-service-update-time)
- [Boot-state behavior](#why-a-simulator-can-finish-in-shutdown)
- [Development and contributions](#development-and-contributions)

## Why Swift

The interface and simulator logic live in one Xcode project. SwiftUI and Observation drive the interface; Swift concurrency handles command execution, cancellation, and progress. This keeps the app’s interface, simulator operations, and tests together in a single development workflow.

Operations on different simulators can run independently, with separate progress and logs. The app prevents overlapping changes to the same device and limits heavy operations to two devices at a time to avoid overloading CoreSimulator.

Swift does not make Apple’s simulator commands intrinsically faster. The speed improvement comes from changing how those commands are used.

## Compared with simslim

| Area | Original simslim | SwiftSimSlim |
| --- | --- | --- |
| Implementation | SwiftUI interface calling a Go CLI | SwiftUI interface and Swift backend in one Xcode project |
| Slim a booted simulator | Apply service commands, then restart | Stop first, merge overrides, boot and verify |
| Slim a stopped simulator | Offline override merge, boot and verify | Capture and save live original state, then stop, merge, boot and verify |
| Fallback service updates | Shell batches; unconfirmed changes retried serially | Up to eight concurrent direct `launchctl` commands |
| Apply an unchanged profile | Boot/readiness handling before checking the profile | Check a booted device first; skip boot and restart |
| Other devices during an operation | Mutation controls share a global busy state | Separate device reservations and progress; two heavy operations at a time |

The comparison refers to [simslim at `4ae1659`](https://github.com/MobAI-App/simslim/tree/4ae1659a0c0265787c2a7047fab466b326ba6d7e). Upstream subsequently merged the booted-device offline optimization and parallel service transitions in [PR #51](https://github.com/MobAI-App/simslim/pull/51). The table and timings below describe the historical snapshot, not current upstream performance.

## How slimming avoids unnecessary work

1. **Capture and check before changing anything.** The app captures the original live state and saves a recovery point before a changed profile. If a booted simulator already has the requested profile, finish without another boot or restart. A stopped simulator is booted first for a trustworthy original-state capture.
2. **Apply the profile while shut down.** If changes are needed, stop the simulator, merge the managed service overrides in one write, then boot and verify the actual service state. This also works when Slim was started on a running simulator, replacing hundreds of individual service commands with one restart.
3. **Use bounded parallel commands when needed.** The offline override store is an undocumented CoreSimulator detail, so its results are always checked. If the store cannot be written or the runtime does not honor all changes, apply the remaining changes through up to eight concurrent `simctl spawn … launchctl` commands. Retry only failed transitions, then restart and verify persistence.

The fallback does not require a shell inside the simulator. The tested iOS 27 runtime contains `launchctl` but no `/bin/sh`, so shell-based batching cannot be relied on there.

Only allowlisted services are changed. Unmanaged overrides are preserved, and required compatibility services may only be re-enabled.

## Preview, save, export, and restore

Choose **Service State → Preview Service Changes** (also in each simulator’s row menu). Slim and Unslim also show this preview before applying. It lists the exact labels to disable and enable for each selected UUID, including required-service repairs. Closing or refreshing the preview never boots a simulator or changes its services.

A booted device supplies live launchd state. A stopped device supplies an **offline estimate**, clearly labeled as provisional: the private override plist is not proof of runtime behavior. Applying freezes the reviewed profile settings. If a live preview has become stale, the operation stops and asks for a new preview. For an offline preview, actual changes are calculated from live state at apply time.

Before a profile change, the app captures launchd state and atomically saves a JSON recovery point under `~/Library/Application Support/SwiftSimSlim/ServiceBackups/<UUID>.json`. A stopped device is temporarily booted for this capture. If saving fails, service changes do not start. A no-op preserves the existing recovery point. Each subsequent profile change replaces that device’s recovery point, so export it first if you need to keep an older one.

Select one simulator and use **Service State**, or its row menu:

- **Restore Saved State** restores the saved managed-service profile and saved Booted/Shutdown state, with live verification. The snapshot remains available after restoration and app relaunch.
- **Export Saved State…** writes the snapshot as JSON: capture date, exact UUID, device set, runtime, original boot state, and disabled labels. Export is for inspection/archiving; arbitrary JSON import is not supported.
- **Unslim** enables all managed services. It is different from restoring a saved partial profile.

Restoration only touches the current allowlist, enables required compatibility services and the four high-risk services, and preserves current unmanaged overrides. Unmanaged labels in the export are informational. The snapshot is not an app-data backup and cannot undo Erase or disk cleanup. Successful Erase/Delete removes that device’s recovery point. Restoration rejects a mismatched UUID, device set, or runtime.

On failure, the original boot state is recovered when possible and the saved service state remains available for explicit restoration. Partially applied service changes are **not automatically rolled back**. Activity reports recovery failures too; inspect the log before retrying.

## Additional service controls

**Services Monitor** opens from **Service State**, a booted device’s RAM popover or its actions menu. The **Managed** filter compares the current **Simulator** setting with the proposed **Profile**, including services that have no running process. A PID means the service is running. Search by service or PID and filter running jobs, jobs running despite a disabled override, or services stopped by SwiftSimSlim. The monitor waits five seconds between samples while open. Per-process resident memory (RSS) includes shared pages. Last seen records when the monitor observed a running process. Automatic stop times cover this SwiftSimSlim session.

Keeping **Widgets & Wallpaper** also keeps `linkd` available for interactive widget buttons. Clones made in SwiftSimSlim inherit the source’s **Stop Idle Services** preference independently.

**Accessibility and UI testing.** Maximum Slim enables UI Testing, VoiceOver, Accessibility UI and Remote Accessibility by default. You can turn each one off in Compatibility. Review the warning before applying the profile, as tests or assistive tools may stop working. Idle checks never stop these four services. High-risk choices stay local and are excluded from upstream profile files. Importing a profile or restoring a saved state keeps these services enabled. SwiftSimSlim keeps `voiced` and `axassetsd` enabled, repairing old overrides when you apply a profile. Disk cleanup preserves accessibility voices and text-to-speech models. Keep any other services your test needs, such as push, widgets or StoreKit.

If Services Monitor warns about disabled voice services, open **Memory Use → Service State → Preview Service Changes**. Review all changes, including the entries to enable `voiced` and `axassetsd`, before applying the profile. For new voice downloads, turn on **Settings → Compatibility → New voice downloads** to keep `mobileassetd`.

**Device Management** covers three declarative management and managed-asset services. **Other Background Services** includes App Clips, following [upstream #66](https://github.com/MobAI-App/simslim/pull/66). Full Slim disables these four services. Keep them if you test those features. Core `profiled` and `mdmd` services remain outside the allowlist.

Category memory estimates come from upstream. Actual savings depend on the runtime and running processes.

## Apply a profile without restarting

In **Preview Service Changes** or **Preview Unslim**, enable **Apply without restarting the simulator**. It is available only when every selected simulator is booted. The existing restart mode remains the default.

The app saves the current service state before changing anything, then loads or unloads matching runtime jobs in batches and uses individual commands for unfinished transitions. It verifies both disabled overrides and loaded jobs afterward. Required compatibility services stay enabled and unmanaged overrides are preserved. A loaded job may be idle; this check does not claim that every related process is running or that every feature works.

If an enabled job cannot load in the current boot session, its label appears in an expandable warning beside the simulator. **Restart Simulator** is a separate, explicit action; the live operation never restarts automatically. A failed or cancelled operation can leave partial service changes; **Restore Saved State** uses the existing restart-based recovery path.

This applies the complete profile shown in the preview, including shared-service dependencies implied by the retained categories. Use Profile Files under Settings → Memory to save the selection for the upstream CLI. Restart-free application still takes time for service commands; no speedup is claimed until measured on a real runtime. Build and synthetic tests are separate from live and visual acceptance.

## Disk analysis and cleanup

Switch to **Disk Size** and select one or more simulators. The **Disk Cleanup** bar above the list shows the selected cleanup estimate, **Re-analyze Selected**, and **Clean Disk…**. After a successful cleanup it shows the removed size for the selected devices during the current app session.

The total covers the entire simulator data directory. Cleanup categories and **Retained Storage** account for that total without counting the same path in multiple buckets. Retained storage includes installed apps and support data, Documents, user media, wallpaper originals/settings, other system assets, and remaining durable system data. Shared iOS runtimes are separate. Sizes use allocated blocks; APFS sharing and files changing during analysis mean this is not a guarantee of reclaimed space.

Choose **Routine Only** in **Settings → Disk Cleanup** for caches, logs and temporary files. The default selection also includes these categories.

| Category | Effect |
| --- | --- |
| Downloaded Language Data | Removes supported language downloads, which iOS can download again. |
| Wallpaper & Poster Cache | Clears generated snapshots in recognized Apple poster layouts, including accumulated `RuntimeSnapshot-…-home.atx` textures. Keeps source content and wallpaper configuration. It does not set a black wallpaper. |
| Downloaded Siri Assets | Removes selected per-device Siri catalogs. Accessibility voices, speech synthesis and unknown catalogs stay protected. |
| Other Downloaded System Models | Removes known model catalogs; dependent features may need to download them again. |
| System Intelligence History & Indexes | Clears IntelligencePlatform, Biome, and DuetExpertCenter data and resets learned personalization. |

The current development build also offers **Clean Wallpaper Cache…** directly in the wallpaper category. Its confirmation applies only to that category, regardless of other cleanup toggles. Files outside the recognized snapshot layouts stay under **Wallpaper Originals & Other Data**.

**Disable Wallpapers…** is a separate, confirmed reset. It disables only PosterBoard, shuts down the simulator, removes the wallpaper store (including originals and Home/Lock Screen configuration), then boots to verify that PosterBoard remains disabled. Apps, app documents, preferences, app groups, photos, and shared runtimes are outside this reset. Previously stopped simulators are stopped again; reopening previously booted simulators is optional. This experimental mode was checked on iOS 27.2: disabling PosterBoard alone still allowed MercuryPoster snapshots to accumulate, while removing the wallpaper store as well kept the background black across restarts. Restoring services may recreate default wallpapers; deleted custom wallpapers are not restored. It is never included automatically in Full Slim & Clean or routine cache cleanup.

Deleting assets does not disable services. iOS can regenerate caches, indexes, and downloads after boot even with optional services disabled. Remaining system data is not offered for blanket deletion; **Erase Simulator…** is a separate full reset that also deletes apps and user data.

Cleanup always shows a confirmation with a red, bold action button; no typed confirmation word is required. File deletion waits for shutdown, stays within validated simulator data, and protects app bundles, Documents, user media, unknown layouts, and shared runtimes. The reopen option controls whether previously booted devices are started again. Deletion is permanent; a saved service profile cannot restore files.

Analysis runs off the main actor and reports progress in the disk-size column. Categories keep their order and rows keep their height as selection and measurements change. Toolbar actions remain grouped left, center, and right in both modes.

## Full Slim & Clean

Click **Full Slim & Clean** in the toolbar to open its confirmation directly, or use the same action in the **Simulator** menu. The resizable confirmation uses your saved service exceptions and cleanup choices. Adjusting the checkboxes here affects just this run. With the service profile selected, the app saves the original service state and applies and verifies the profile before cleaning the selected categories. A backup or profile failure stops before cleanup. Previously booted devices can be reopened afterward.

**Stop Idle Services** is available in the confirmation when the profile disables all optional services. You can also select simulators and change it directly under **Memory Use** without cleaning the disk. Checks require the full disabled profile. SwiftSimSlim remembers this setting per device and checks only while the app is running. Applying another service profile turns monitoring off.

Inspired by [simslim’s idle timeout](https://github.com/MobAI-App/simslim/pull/85), SwiftSimSlim keeps the full disabled profile in place. It samples launchd every 15 seconds and requests a stop only for a disabled, allowlisted service with the same PID and zero active references for the selected idle interval (30 seconds by default). It skips checks while a third-party UIKit app is detected. Sampling can miss activity between checks. No services are re-enabled on demand, and no additional simulator libraries are installed.

Apps, Documents, photos, and app settings are preserved. This is not an Erase, does not promise zero RAM use, and cannot prevent all future downloads. The required compatibility services remain enabled. If you need selective cleanup, use **Clean Disk…** instead.

## Inspect apps and selectively delete private data

Select one simulator and open **Apps & Data** from the Disk toolbar, **Manage Apps & Data…** inside the **Apps & Data** card under Retained Storage, or the row menu. The searchable list shows developer-installed apps, largest first, with allocated bundle, Documents, other private data, and known total sizes. Inspection works while the simulator is shutdown and does not boot it. System runtime apps are excluded. Shared App Groups and User Media are reported separately; extension data containers are not attributed to their parent app. Unknown sizes remain marked unknown. APFS sharing and changing app files mean these totals are not guaranteed reclaimed space.

Select one app, choose an action, and confirm with the red deletion button:

- **Uninstall App** uses CoreSimulator to remove that app and its private data. Shared group data may remain.
- **Delete Documents** clears only that app's Documents contents.
- **Clear App Data** clears its other private files, including preferences, databases, caches, and temporary files. Documents and shared containers remain.

These operations permanently delete the selected data and have no automatic backup. A simulator clone is the recovery option before deletion; saved service-state snapshots cannot restore files. The backend resolves the exact UUID and device set, revalidates the app's container registration through CoreSimulator, and shuts down before direct file deletion. It restores the original boot state even after an operation fails or is cancelled; a partial deletion is not rolled back. Previously shutdown simulators can briefly boot for validation or uninstall.

**Open Photos in Simulator** starts the selected simulator and opens Photos for selecting and deleting media there. The app does not directly remove Photos database files or shared App Group contents. The existing routine disk cleanup still excludes app bundles, Documents, and user media.

Validation covers temporary-fixture size accounting, selective deletion, container identity/path rejection, shutdown-before-clear, uninstall routing, and boot-state recovery. The UI test opens the inventory and deletion confirmation using temporary sample apps, then cancels; it does not delete real simulator apps.

## Safety and test matrix

Evidence types are separate. Passing synthetic tests does not establish runtime or UI compatibility, and a verified disabled override does not prove every related process has exited.

| Evidence | Environment | Services / checks | Result |
| --- | --- | --- | --- |
| Build and synthetic tests, 2026-09-22 | Apple M1 Pro, 16 GiB; macOS 27.0 (26A428); Xcode 27.0 (27A266a); My Mac | Read-only preview; snapshot persistence/export; stale preview; failed save; cancellation; partial-profile restore; compatibility/unmanaged boundaries; concurrent failure and selective retry | 53 tests passed, 0 failed; live/visual tests are opt-in |
| UI interaction, 2026-10-30 | My Mac; seven synthetic devices and temporary app files | Disk selection and analysis at three window sizes; toolbar distribution in both modes; app inventory and confirmation; combined cleanup confirmation | Captured in the screenshots above; no real simulator mutation |
| Service-command benchmark, 2026-09-21 | M1 Pro; Xcode 27.0; isolated iPhone 18 Pro, iOS 27.0 | Same 170 labels; restored state verified after reboot | Historical single-run result below; excludes lifecycle time |
| Visual snapshots, 2026-09-22 | macOS 27.0; synthetic models | Main view at 1500×900 / 1080×700; service preview at 690×640 | Rendered and inspected; does not establish interactive or runtime behavior |
| Live safety attempt, 2026-09-22 | M1 Pro, 16 GiB; macOS 27.0; Xcode 27.0; fresh isolated iPhone 18 Pro / iOS 27.0 | Boot/readiness completed in 101.44 s; fixture installation timed out at 120 s, before profile application | Failed during setup; no before/after memory or apply/restore timing obtained; test device deleted and set verified empty |
| Live follow-up, 2026-09-22 | Same M1 Pro / Xcode 27.0 / iOS 27.0 | Profile and reboot persistence passed, but the fixture crashed before and after Slim because it lacked scene lifecycle support | Failed; memory samples are invalid for performance claims. Fixture now uses scenes and the harness requires app readiness before Slim |
| Live follow-up after fixture changes, 2026-09-22 | Same host/runtime; heavy concurrent host activity | Installation completed; app launch timed out at 120 s before profile changes | Failed during setup; device deleted and set verified empty; full live acceptance remains pending |
| Other Apple Silicon variants; other Xcode/runtime combinations | Not measured for this change | Repeat the same procedure on each combination | No compatibility or speed claim |

To reproduce the optional snapshots, set `SWIFTSIMSLIM_SNAPSHOT_DIR` to an output directory in the Test scheme and run `renderInterfaceSnapshot` / `renderServiceSafetySnapshot` separately from live tests.

The [recorded live attempt](Validation/2026-09-22-safety-matrix.json) preserves the failure and host details. Its `disabledLabels` field is the **requested catalog**, not a claim that those services changed: this attempt stopped before Slim. Current RAM before/after, total apply/restore time, post-profile app launch, and real-runtime saved-state restoration remain unverified. The earlier combined live/visual attempt ended when its test runner exited before completion; its isolated device was also removed.

Follow-up evidence: [fixture-crash run](Validation/2026-09-22-fixture-crash-matrix.json) and [launch-timeout run](Validation/2026-09-22-launch-timeout-matrix.json). The fixture crash also occurred before Slim (`UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption`), so that run does not establish a service regression or valid memory savings. The fixture now adopts scene lifecycle, and the test waits for a new per-launch readiness marker and checks a unique pre-Slim document. The changed fixture builds, but its live acceptance is still pending after the later setup timeout. Further live runs were stopped; ordinary synthetic verification is separate.

The full profile means the full catalog in [ServiceCatalog.swift](SwiftSimSlim/Simulator/ServiceCatalog.swift), not every removable iOS service. The live report records the exact sorted labels rather than relying on a service count that may change between releases. Category memory estimates in Settings are not measurements of your current device.

### Reproduce ordinary checks

Open `SwiftSimSlim.xcodeproj`, select **SwiftSimSlim → My Mac**, and run Cmd-B / Cmd-U. The ordinary scheme does not enable live acceptance or screenshots and does not mutate real simulators. Its unit-test host has no main simulator window. Explicit UI test modes display a banner identifying synthetic devices, an intentionally empty list, or an isolated device set. Formatting:

```sh
swift format lint --strict --recursive SwiftSimSlim SwiftSimSlimTests SwiftSimSlimUITests AcceptanceFixture
```

`concurrentProfilesIsolateMidBatchFailureRetryAndSavedRestore` forces the command fallback on two synthetic simulators at once. One label on the first device fails on all three attempts while the second device completes. It checks separate reservations, original snapshots, retry counts (successful transitions run once), UUID-tagged logs, and restoration of only the failed device. This is deterministic fault injection, not a claim of real CoreSimulator failure recovery on every runtime.

### Reproduce the live safety matrix

Use disposable test simulators only. The opt-in test creates its own new device set and never accepts an existing simulator UUID.

1. Build **AcceptanceFixture → Any iOS Simulator Device** in Xcode. Locate `Debug-iphonesimulator/AcceptanceFixture.app` in the project’s default DerivedData products.
2. Switch back to **SwiftSimSlim → My Mac**. In Edit Scheme → Test → Arguments, temporarily add:
   - `SWIFTSIMSLIM_SAFETY_ROOT=/private/tmp/SwiftSimSlim-safety-<new-unique-name>` — the directory must not exist.
   - `SWIFTSIMSLIM_FIXTURE_APP=<absolute path to AcceptanceFixture.app>`.
   - Optionally `SWIFTSIMSLIM_LIVE_RUNTIME` and `SWIFTSIMSLIM_LIVE_DEVICE_TYPE` using exact installed identifiers. Defaults are `com.apple.CoreSimulator.SimRuntime.iOS-27-0` and `com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro`.
3. Run only `isolatedServiceSafetyMatrix` from the Test navigator, separately from builds and visual tests. Fixture installation has a 300-second deadline to allow first-boot installation work to finish. It installs the scene-based fixture, waits for a fresh readiness marker from each app launch, writes a unique durable document before Slim, waits 10 seconds before each memory sample, applies the full catalog through the same backup path used by the app, verifies after another reboot, launches the app again, checks its document, restores saved state, and repeats capture/apply/restore from Shutdown.
4. Read `safety-matrix.json`, `original-state.json`, and `operations.log` in the supplied root. The operation log is written while the test runs, so it also survives an interrupted runner. Keep the `.xcresult` alongside the reports; test assertions determine pass/fail. The report includes Xcode/macOS/chip/RAM, labels, process counts, memory before/after, complete apply/restore times, and cleanup results.
5. Remove the temporary scheme environment variables afterward. Each rerun needs a new root. The test deletes its own device even after a thrown error. If the runner is interrupted, `created-uuid.txt` identifies the only cleanup target; use that exact UUID with `simctl --set <root>/Devices`, never `all` or the default device set.

The report’s `beforeMemoryBytes` and `afterMemoryBytes` fields record **Process footprint** for the simulator’s process tree. Both samples use the same fixture app and settling interval. Repeat runs and report sample spread before making performance claims. Verify share-sheet interaction, location, StoreKit, notifications, and other workflows your chosen profile needs separately from the app launch and document retention checks.

### Read the timings and logs

Command Details / Copy Log includes device name, UUID, and operation ID. `PLANNED`, `SAVED`, `APPLIED`, `FAILED`, retry stages, `VERIFIED`, and `RESTORED` distinguish requested transitions, command outcomes, final state, and recovery. Boot-state recovery is explicitly separate from service restoration. The interface retains the latest 10,000 log entries; the live test writes its full trace.

`TIMING operation-total` measures from reservation through queue wait, execution, and its status refresh request (including refresh work when performed by that operation). `TIMING profile-total` includes original-state capture, backup, profile changes, shutdown, boot/readiness, verification, and recovery when attempted. It excludes queue wait, preview, and the later UI refresh. Separate records show `shutdown`, `boot-and-readiness`, `offline-override-write`, and `service-state-read`. `service-commands-only` includes retries but excludes the restart and final verification. Phase timings are nested observations; do not add them to the total. A timing emitted on failure measures the attempted operation, not successful completion.

## Measured service-update time

Measured on September 21, 2026: Apple M1 Pro, 16 GB RAM, macOS 27.0, Xcode 27.0, and two newly created, isolated iPhone 18 Pro simulators with iOS 27.0. Both implementations used the same 170 service labels.

**Simulator startup, shutdown, restart, preparation, and final verification are excluded.** This compares the service-command phase, not total time after clicking Restore.

| Operation on an already booted, slim simulator | Original simslim | SwiftSimSlim |
| --- | ---: | ---: |
| Re-enable the same 170 services | approximately 144 s | 24.3 s |

The original measurement runs from its “Re-enabling 170 background services” message to “Rebooting the simulator”, using log timestamps with one-second resolution. Its shell batches confirmed no changes, so all 170 services went through the sequential retry pass. The Swift measurement times `applyServiceChanges` directly, using eight concurrent commands. Both completed, and the restored service state was verified after reboot outside the timer.

This deliberately exercises SwiftSimSlim’s command fallback. Normal profile changes first try the offline merge described above and can avoid those 170 commands entirely. The difference comes from command scheduling and avoiding failed shell batches, not from Swift executing faster than Go.

These are individual local observations, not averages or guaranteed speedups. Mac workload and CoreSimulator response times still affect the commands themselves. Only newly created test simulators were used, and they were deleted afterward.

## Why a simulator can finish in Shutdown

**Preserve current boot state** is enabled by default. Slim temporarily boots a stopped simulator to verify the profile, then returns it to its original state:

| State when the operation starts | Preserve current boot state | State after successful Slim or restore |
| --- | --- | --- |
| Booted | On or off | Booted |
| Shutdown | On | Shutdown |
| Shutdown | Off | Booted |

Turn this option off before applying a profile if you want a stopped simulator to remain booted afterward. Returning to Shutdown does not undo slimming: the verified service overrides persist for the next boot. A simulator that started booted should remain booted after a successful operation; a failure or cancellation can interrupt that sequence and is reported in Activity.

## Development and contributions

Open `SwiftSimSlim.xcodeproj` and select **SwiftSimSlim → My Mac**. Use **Cmd-B** to build, **Cmd-R** to run, and **Cmd-U** for ordinary unit tests. Keep generated products in Xcode’s default DerivedData. The app and backend live in one Swift 6 / SwiftUI project; there is no bundled CLI, daemon, or helper service.

Read [AGENTS.md](AGENTS.md) for project conventions and safety boundaries. The [ordinary checks](#reproduce-ordinary-checks) include the formatting command; [live acceptance](#reproduce-the-live-safety-matrix) is a separate, opt-in procedure using disposable simulators.

Bug reports and pull requests are welcome. [Open an issue](https://github.com/Anywhere-Music-Player/SwiftSimSlim/issues) with the macOS, Xcode, and simulator runtime versions, reproduction steps, and relevant command logs. Remove personal paths or other sensitive details before sharing logs.

For a pull request, explain the behavior change and validation performed. Keep changes focused, preserve upstream attribution and simulator safety boundaries, and report unit tests, live-runtime checks, and visual verification separately. See [UpstreamFollowUp.md](UpstreamFollowUp.md) for the recorded upstream comparison and follow-up.

## Origin and license

Based on [simslim by Interlap / MobAI](https://github.com/MobAI-App/simslim), source snapshot `4ae1659a0c0265787c2a7047fab466b326ba6d7e`. The initial interface, service catalog, and simulator-management behavior were adapted into this independent Swift app.

Distributed under the [MIT license](LICENSE). The original **Copyright (c) 2026 Interlap** notice is retained; LICENSE is also included in the app bundle.
