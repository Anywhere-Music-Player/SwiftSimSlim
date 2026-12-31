# 🖥️ Working with simulators

[SwiftSimSlim](../README.md) · [Quick start](../README.md#quick-start)

<a id="install-from-source"></a>

## 📦 Install from source

You need a Mac with Xcode and its simulator tools, plus an installed iOS Simulator runtime. **Persistent slimming requires iOS 18.5 or later.** The release was built with Xcode 27.3 and uses its JSON project format. See the [verification matrix](development.md#safety-and-test-matrix) for the recorded environment and its limits.

Download the [26.4 source archive](https://github.com/Anywhere-Music-Player/SwiftSimSlim/archive/refs/tags/26.4.zip) or check out the release with Git.

```sh
git clone --branch 26.4 https://github.com/Anywhere-Music-Player/SwiftSimSlim.git
cd SwiftSimSlim
open SwiftSimSlim.xcodeproj
```

In Xcode, select **SwiftSimSlim → My Mac**, then press **Cmd-R** to build and launch.

<a id="apply-your-first-profile"></a>

## 🚀 Apply your first profile

1. Select a simulator in the app. Use a disposable device or clone it first if you want to keep a separate copy.
2. Choose the service categories to keep enabled for your app’s workflow.
3. Choose **Service State → Preview Service Changes**, inspect the planned labels, then apply the profile. **Slim** also presents this preview before applying.
4. Follow progress and command details in Activity. Use **Restore Saved State** to return to the saved managed-service profile, or **Unslim** to enable all managed services.

Disabling services can affect features that depend on them. A saved service state is not an app-data backup and cannot undo Erase or disk cleanup. [Read the recovery behavior and limits](#preview-save-export-and-restore) before changing a device you rely on.

<a id="create-a-simulator"></a>

## 📱 Create a simulator

Choose **Create** next to **Clone**. Select a device and an installed iOS runtime. **Latest compatible** selects the newest installed version that supports that model. Leave the name blank to use the model name.

**Apply Maximum Slim** starts checked on iOS 18.5 and later. It disables optional services, including background downloads, while keeping UI testing and accessibility enabled. Uncheck it to create a stock simulator. Both choices leave the new device shut down. If preparation fails after creation, the device stays available for inspection.

<a id="slim-without-booting"></a>

## 💤 Slim without booting

Select one or more shut down simulators running iOS 18.5 or later. In **Memory Use**, open **Service State → Slim Without Booting**, review the changes and confirm. The row menu offers the same action. This uses your selected profile, including any changes you made in Compatibility.

This mode saves the previous offline overrides before changing them. The backup is marked `offline` because the simulator has not confirmed those settings. A device that starts during review needs a new preview. Turn off upstream simslim Auto before using this mode.

**Pending verification** stays visible until SwiftSimSlim reads the running simulator. Boot it in the app, or click **Refresh** after Xcode starts it. **Profile mismatch** means the actual disabled services differ from the requested ones. Preview the changes again to see which services differ.

<a id="simulator-previews"></a>

## 🖥️ Simulator previews

- **Grid** shows the screens of several running simulators side by side. Visible screens refresh every four seconds by default, with up to four captures at once. Shutdown devices have a placeholder.
- **Table** keeps the service state, disk size, and RAM columns in view. Use the small and large screen icons to resize previews. **Show Previews** controls capture in both layouts. Turn it off to stop capturing screens.

The five devices, weather screens and readings shown here are illustrative. Select one or more simulators to **Boot** or **Shut Down** together. For a mix of running and stopped devices, **Power** lists both actions with the number of devices each affects. **Stop** cancels pending work and leaves completed changes in place.

[![Grid with five demo devices](images/swiftsimslim-screen-grid.webp)](images/swiftsimslim-screen-grid.webp)

<a id="settings"></a>

## ⚙️ Settings

Open **SwiftSimSlim → Settings** with **⌘,** or use the shortcuts at the bottom of the main sidebar. Changes are saved locally. Apply the profile when you are ready to change a simulator.

| Switch | When you apply the profile |
| --- | --- |
| **On** | The service is allowed to run when needed. |
| **Off** | SwiftSimSlim disables the service. |

**Compatibility** groups services by the risk of disabling them for UI tests. The four high-risk switches start on. Leave them on for XCUITest and VoiceOver. If your app transfers files while suspended, turn on **Background Downloads**.

- **General → Parallel Operations** sets how many heavy operations can run at once (1 to 8, default 2). Raising the limit starts waiting work immediately. Lowering it lets running work finish. **Rename** and **Shut Down** can run outside the limit. Each simulator still handles one operation at a time.
- **General** controls boot state and restores defaults. Resetting defaults keeps per-device idle preferences and saved recovery points.
- **Memory** starts at **Maximum Slim**. Turn on categories or individual services to keep them available. Search by label or description. Estimated RAM values can overlap.
- **Disk Cleanup** starts with every supported category selected. **Routine Only** selects caches, logs and temporary files. Changes also appear in the Disk Size sidebar. Check the consequences of removing downloads and personalization history before confirming.
- **Automation** sets the default for new idle checks and the minimum idle time. Existing per-device choices take precedence.
- **Appearance** controls table and grid layouts, preview size and refresh interval. **About** shows the build version and release links.
- **Settings → Memory → Profile Files** imports and exports service selections as JSON compatible with the upstream CLI. Import a profile, review the selected services, then apply it with **Slim**.

<a id="preview-save-export-and-restore"></a>

## 🔄 Preview, save, export, and restore

Choose **Service State → Preview Service Changes** (also in each simulator’s row menu). Slim and Unslim also show this preview before applying. It lists the exact labels to disable and enable for each selected UUID, including required-service repairs. Closing or refreshing the preview never boots a simulator or changes its services.

A booted device supplies live launchd state. A stopped device supplies an **offline estimate**. Applying freezes the reviewed profile settings. If a live preview has become stale, the operation stops and asks for a new preview. Standard Slim calculates changes from live state at apply time. Slim Without Booting checks the saved overrides again and defers live verification.

Before a profile change, the app atomically saves a JSON recovery point under `~/Library/Application Support/SwiftSimSlim/ServiceBackups/<UUID>.json`. Standard Slim temporarily boots a stopped device to capture live state. Slim Without Booting captures offline settings instead. If saving fails, service changes do not start. A no-op preserves the existing recovery point. Each subsequent profile change replaces that device’s recovery point, so export it first if you need to keep an older one.

Select one simulator and use **Service State**, or its row menu:

- **Restore Saved State** restores the saved managed-service profile and saved Booted/Shutdown state, with live verification. The snapshot remains available after restoration and app relaunch.
- **Export Saved State…** writes the snapshot as JSON: capture date, exact UUID, device set, runtime, original boot state, and disabled labels. Export is for inspection/archiving; arbitrary JSON import is not supported.
- **Unslim** enables all managed services. It is different from restoring a saved partial profile.

Restoration only touches the current allowlist, enables required compatibility services and the four high-risk services, and preserves current unmanaged overrides. Unmanaged labels in the export are informational. The snapshot is not an app-data backup and cannot undo Erase or disk cleanup. Successful Erase/Delete removes that device’s recovery point. Restoration rejects a mismatched UUID, device set, or runtime.

On failure, the original boot state is recovered when possible and the saved service state remains available for explicit restoration. Partially applied service changes are **not automatically rolled back**. Activity reports recovery failures too; inspect the log before retrying.

<a id="additional-service-controls"></a>

## 🎛️ Additional service controls

**Services Monitor** opens from **Service State**, a booted device’s RAM popover or its actions menu. The **Managed** filter compares the current **Simulator** setting with the proposed **Profile**, including services that have no running process. A PID means the service is running. Search by service or PID and filter running jobs, jobs running despite a disabled override, or services stopped by SwiftSimSlim. The monitor waits five seconds between samples while open. Per-process resident memory (RSS) includes shared pages. Last seen records when the monitor observed a running process. Automatic stop times cover this SwiftSimSlim session.

Keeping **Widgets & Wallpaper** also keeps `linkd` available for interactive widget buttons. Clones made in SwiftSimSlim inherit the source’s **Stop Idle Services** preference independently.

**Accessibility and UI testing.** Maximum Slim enables UI Testing, VoiceOver, Accessibility UI and Remote Accessibility by default. You can turn each one off in Compatibility. Review the warning before applying the profile, as tests or assistive tools may stop working. Idle checks never stop these four services. High-risk choices stay local and are excluded from upstream profile files. Importing a profile or restoring a saved state keeps these services enabled. SwiftSimSlim keeps `voiced` and `axassetsd` enabled, repairing old overrides when you apply a profile. Disk cleanup preserves accessibility voices and text-to-speech models. Keep any other services your test needs, such as push, widgets or StoreKit.

If Services Monitor warns about disabled voice services, open **Memory Use → Service State → Preview Service Changes**. Review all changes, including the entries to enable `voiced` and `axassetsd`, before applying the profile. For new voice downloads, turn on **Settings → Compatibility → New voice downloads** to keep `mobileassetd`.

**Device Management** covers three declarative management and managed-asset services. **Other Background Services** includes App Clips, following [upstream #66](https://github.com/MobAI-App/simslim/pull/66). Maximum Slim disables these four services. Keep them if you test those features. Core `profiled` and `mdmd` services remain outside the allowlist.

Category memory estimates come from upstream. Actual savings depend on the runtime and running processes.

<a id="apply-a-profile-without-restarting"></a>

## ▶️ Apply a profile without restarting

In **Preview Service Changes** or **Preview Unslim**, enable **Apply without restarting the simulator**. It is available only when every selected simulator is booted. The existing restart mode remains the default.

The app saves the current service state before changing anything, then loads or unloads matching runtime jobs in batches and uses individual commands for unfinished transitions. It verifies both disabled overrides and loaded jobs afterward. Required compatibility services stay enabled and unmanaged overrides are preserved. A loaded job may be idle; this check does not claim that every related process is running or that every feature works.

If an enabled job cannot load in the current boot session, its label appears in an expandable warning beside the simulator. **Restart Simulator** is a separate, explicit action; the live operation never restarts automatically. A failed or cancelled operation can leave partial service changes; **Restore Saved State** uses the existing restart-based recovery path.

This applies the complete profile shown in the preview, including shared-service dependencies implied by the retained categories. Use Profile Files under Settings → Memory to save the selection for the upstream CLI. Restart-free application still takes time for service commands; no speedup is claimed until measured on a real runtime. Build and synthetic tests are separate from live and visual acceptance.

<a id="why-a-simulator-can-finish-in-shutdown"></a>

## 💤 Why a simulator can finish in Shutdown

**Preserve current boot state** is enabled by default. Slim temporarily boots a stopped simulator to verify the profile, then returns it to its original state:

| State when the operation starts | Preserve current boot state | State after successful Slim or restore |
| --- | --- | --- |
| Booted | On or off | Booted |
| Shutdown | On | Shutdown |
| Shutdown | Off | Booted |

Turn this option off before applying a profile if you want a stopped simulator to remain booted afterward. Returning to Shutdown does not undo slimming: the verified service overrides persist for the next boot. A simulator that started booted should remain booted after a successful operation; a failure or cancellation can interrupt that sequence and is reported in Activity.

See also [RAM readings](memory.md) and [disk cleanup](storage.md).
