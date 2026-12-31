# 🛠️ Architecture, validation and contributions

[SwiftSimSlim](../README.md) · [Quick start](../README.md#quick-start)

<a id="why-swift"></a>

## 🍏 Why Swift

The interface and simulator logic live in one Xcode project. SwiftUI and Observation drive the interface; Swift concurrency handles command execution, cancellation, and progress. This keeps the app’s interface, simulator operations, and tests together in a single development workflow.

Operations on different simulators can run independently, with separate progress and logs. The app prevents overlapping changes to the same device and limits heavy operations to two devices at a time to avoid overloading CoreSimulator.

Swift does not make Apple’s simulator commands intrinsically faster. The speed improvement comes from changing how those commands are used.

<a id="compared-with-simslim"></a>

## 📊 Compared with simslim

| Area | Original simslim | SwiftSimSlim |
| --- | --- | --- |
| Implementation | SwiftUI interface calling a Go CLI | SwiftUI interface and Swift backend in one Xcode project |
| Slim a booted simulator | Apply service commands, then restart | Stop first, merge overrides, boot and verify |
| Slim a stopped simulator | Offline override merge, boot and verify | Capture and save live original state, then stop, merge, boot and verify |
| Fallback service updates | Shell batches; unconfirmed changes retried serially | Up to eight concurrent direct `launchctl` commands |
| Apply an unchanged profile | Boot/readiness handling before checking the profile | Check a booted device first; skip boot and restart |
| Other devices during an operation | Mutation controls share a global busy state | Independent device reservations and progress. Up to 8 heavy operations at a time, with 2 by default |

The comparison refers to [simslim at `4ae1659`](https://github.com/MobAI-App/simslim/tree/4ae1659a0c0265787c2a7047fab466b326ba6d7e). Upstream subsequently merged the booted-device offline optimization and parallel service transitions in [PR #51](https://github.com/MobAI-App/simslim/pull/51). The table and timings below describe the historical snapshot, not current upstream performance.

<a id="how-slimming-avoids-unnecessary-work"></a>

## ⚙️ How slimming avoids unnecessary work

1. **Capture and check before changing anything.** The app captures the original live state and saves a recovery point before a changed profile. If a booted simulator already has the requested profile, finish without another boot or restart. A stopped simulator is booted first for a trustworthy original-state capture.
2. **Apply the profile while shut down.** If changes are needed, stop the simulator, merge the managed service overrides in one write, then boot and verify the actual service state. This also works when Slim was started on a running simulator, replacing hundreds of individual service commands with one restart.
3. **Use bounded parallel commands when needed.** The offline override store is an undocumented CoreSimulator detail, so its results are always checked. If the store cannot be written or the runtime does not honor all changes, apply the remaining changes through up to eight concurrent `simctl spawn … launchctl` commands. Retry only failed transitions, then restart and verify persistence.

The fallback does not require a shell inside the simulator. The tested iOS 27 runtime contains `launchctl` but no `/bin/sh`, so shell-based batching cannot be relied on there.

Only allowlisted services are changed. Unmanaged overrides are preserved, and required compatibility services may only be re-enabled.

<a id="safety-and-test-matrix"></a>

## 🧪 Safety and test matrix

Evidence types are separate. Passing synthetic tests does not establish runtime or UI compatibility, and a verified disabled override does not prove every related process has exited.

| Evidence | Environment | Services / checks | Result |
| --- | --- | --- | --- |
| Build and synthetic tests, 2026-09-22 | Apple M1 Pro, 16 GiB; macOS 27.0 (26A428); Xcode 27.0 (27A266a); My Mac | Read-only preview; snapshot persistence/export; stale preview; failed save; cancellation; partial-profile restore; compatibility/unmanaged boundaries; concurrent failure and selective retry | 53 tests passed, 0 failed; live/visual tests are opt-in |
| UI interaction, 2026-10-30 | My Mac; seven synthetic devices and temporary app files | Disk selection and analysis at three window sizes; toolbar distribution in both modes; app inventory and confirmation; combined cleanup confirmation | Historical UI check; no real simulator mutation |
| Service-command benchmark, 2026-09-21 | M1 Pro; Xcode 27.0; isolated iPhone 18 Pro, iOS 27.0 | Same 170 labels; restored state verified after reboot | Historical single-run result below; excludes lifecycle time |
| Visual snapshots, 2026-09-22 | macOS 27.0; synthetic models | Main view at 1500×900 / 1080×700; service preview at 690×640 | Rendered and inspected; does not establish interactive or runtime behavior |
| Live safety attempt, 2026-09-22 | M1 Pro, 16 GiB; macOS 27.0; Xcode 27.0; fresh isolated iPhone 18 Pro / iOS 27.0 | Boot/readiness completed in 101.44 s; fixture installation timed out at 120 s, before profile application | Failed during setup; no before/after memory or apply/restore timing obtained; test device deleted and set verified empty |
| Live follow-up, 2026-09-22 | Same M1 Pro / Xcode 27.0 / iOS 27.0 | Profile and reboot persistence passed, but the fixture crashed before and after Slim because it lacked scene lifecycle support | Failed; memory samples are invalid for performance claims. Fixture now uses scenes and the harness requires app readiness before Slim |
| Live follow-up after fixture changes, 2026-09-22 | Same host/runtime; heavy concurrent host activity | Installation completed; app launch timed out at 120 s before profile changes | Failed during setup; device deleted and set verified empty; full live acceptance remains pending |
| Other Apple Silicon variants; other Xcode/runtime combinations | Not measured for this change | Repeat the same procedure on each combination | No compatibility or speed claim |

To reproduce the optional snapshots, set `SWIFTSIMSLIM_SNAPSHOT_DIR` to an output directory in the Test scheme and run `renderInterfaceSnapshot` / `renderServiceSafetySnapshot` separately from live tests.

The [recorded live attempt](../Validation/2026-09-22-safety-matrix.json) preserves the failure and host details. Its `disabledLabels` field is the **requested catalog**, not a claim that those services changed: this attempt stopped before Slim. Current RAM before/after, total apply/restore time, post-profile app launch, and real-runtime saved-state restoration remain unverified. The earlier combined live/visual attempt ended when its test runner exited before completion; its isolated device was also removed.

Follow-up evidence: [fixture-crash run](../Validation/2026-09-22-fixture-crash-matrix.json) and [launch-timeout run](../Validation/2026-09-22-launch-timeout-matrix.json). The fixture crash also occurred before Slim (`UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption`), so that run does not establish a service regression or valid memory savings. The fixture now adopts scene lifecycle, and the test waits for a new per-launch readiness marker and checks a unique pre-Slim document. The changed fixture builds, but its live acceptance is still pending after the later setup timeout. Further live runs were stopped; ordinary synthetic verification is separate.

The full profile means the full catalog in [ServiceCatalog.swift](../SwiftSimSlim/Simulator/ServiceCatalog.swift), not every removable iOS service. The live report records the exact sorted labels rather than relying on a service count that may change between releases. Category memory estimates in Settings are not measurements of your current device.

<a id="reproduce-ordinary-checks"></a>

### ✅ Reproduce ordinary checks

Open `SwiftSimSlim.xcodeproj`, select **SwiftSimSlim → My Mac**, and run Cmd-B / Cmd-U. The ordinary scheme does not enable live acceptance or screenshots and does not mutate real simulators. Its unit-test host has no main simulator window. Explicit UI test modes display a banner identifying synthetic devices, an intentionally empty list, or an isolated device set. Formatting:

```sh
swift format lint --strict --recursive SwiftSimSlim SwiftSimSlimTests SwiftSimSlimUITests AcceptanceFixture
```

`concurrentProfilesIsolateMidBatchFailureRetryAndSavedRestore` forces the command fallback on two synthetic simulators at once. One label on the first device fails on all three attempts while the second device completes. It checks separate reservations, original snapshots, retry counts (successful transitions run once), UUID-tagged logs, and restoration of only the failed device. This is deterministic fault injection, not a claim of real CoreSimulator failure recovery on every runtime.

<a id="reproduce-the-live-safety-matrix"></a>

### 🔬 Reproduce the live safety matrix

Use disposable test simulators only. The opt-in test creates its own new device set and never accepts an existing simulator UUID.

1. Build **AcceptanceFixture → Any iOS Simulator Device** in Xcode. Locate `Debug-iphonesimulator/AcceptanceFixture.app` in the project’s default DerivedData products.
2. Switch back to **SwiftSimSlim → My Mac**. In Edit Scheme → Test → Arguments, temporarily add:
   - `SWIFTSIMSLIM_SAFETY_ROOT=/private/tmp/SwiftSimSlim-safety-<new-unique-name>`. The directory must not exist.
   - `SWIFTSIMSLIM_FIXTURE_APP=<absolute path to AcceptanceFixture.app>`.
   - Optionally `SWIFTSIMSLIM_LIVE_RUNTIME` and `SWIFTSIMSLIM_LIVE_DEVICE_TYPE` using exact installed identifiers. Defaults are `com.apple.CoreSimulator.SimRuntime.iOS-27-0` and `com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro`.
3. Run only `isolatedServiceSafetyMatrix` from the Test navigator, separately from builds and visual tests. Fixture installation has a 300-second deadline to allow first-boot installation work to finish. It installs the scene-based fixture, waits for a fresh readiness marker from each app launch, writes a unique durable document before Slim, waits 10 seconds before each memory sample, applies the full catalog through the same backup path used by the app, verifies after another reboot, launches the app again, checks its document, restores saved state, and repeats capture/apply/restore from Shutdown.
4. Read `safety-matrix.json`, `original-state.json`, and `operations.log` in the supplied root. The operation log is written while the test runs, so it also survives an interrupted runner. Keep the `.xcresult` alongside the reports; test assertions determine pass/fail. The report includes Xcode/macOS/chip/RAM, labels, process counts, memory before/after, complete apply/restore times, and cleanup results.
5. Remove the temporary scheme environment variables afterward. Each rerun needs a new root. The test deletes its own device even after a thrown error. If the runner is interrupted, `created-uuid.txt` identifies the only cleanup target; use that exact UUID with `simctl --set <root>/Devices`, never `all` or the default device set.

The report’s `beforeMemoryBytes` and `afterMemoryBytes` fields record **Process footprint** for the simulator’s process tree. Both samples use the same fixture app and settling interval. Repeat runs and report sample spread before making performance claims. Verify share-sheet interaction, location, StoreKit, notifications, and other workflows your chosen profile needs separately from the app launch and document retention checks.

<a id="read-the-timings-and-logs"></a>

### 📝 Read the timings and logs

Command Details / Copy Log includes device name, UUID, and operation ID. `PLANNED`, `SAVED`, `APPLIED`, `FAILED`, retry stages, `VERIFIED`, and `RESTORED` distinguish requested transitions, command outcomes, final state, and recovery. Boot-state recovery is explicitly separate from service restoration. The interface retains the latest 10,000 log entries; the live test writes its full trace.

`TIMING operation-total` measures from reservation through queue wait, execution, and its status refresh request (including refresh work when performed by that operation). `TIMING profile-total` includes original-state capture, backup, profile changes, shutdown, boot/readiness, verification, and recovery when attempted. It excludes queue wait, preview, and the later UI refresh. Separate records show `shutdown`, `boot-and-readiness`, `offline-override-write`, and `service-state-read`. `service-commands-only` includes retries but excludes the restart and final verification. Phase timings are nested observations; do not add them to the total. A timing emitted on failure measures the attempted operation, not successful completion.

<a id="measured-service-update-time"></a>

## ⏱️ Measured service-update time

Measured on September 21, 2026: Apple M1 Pro, 16 GB RAM, macOS 27.0, Xcode 27.0, and two newly created, isolated iPhone 18 Pro simulators with iOS 27.0. Both implementations used the same 170 service labels.

**Simulator startup, shutdown, restart, preparation, and final verification are excluded.** This compares the service-command phase, not total time after clicking Restore.

| Operation on an already booted, slim simulator | Original simslim | SwiftSimSlim |
| --- | ---: | ---: |
| Re-enable the same 170 services | approximately 144 s | 24.3 s |

The original measurement runs from its “Re-enabling 170 background services” message to “Rebooting the simulator”, using log timestamps with one-second resolution. Its shell batches confirmed no changes, so all 170 services went through the sequential retry pass. The Swift measurement times `applyServiceChanges` directly, using eight concurrent commands. Both completed, and the restored service state was verified after reboot outside the timer.

This deliberately exercises SwiftSimSlim’s command fallback. Normal profile changes first try the offline merge described above and can avoid those 170 commands entirely. The difference comes from command scheduling and avoiding failed shell batches, not from Swift executing faster than Go.

These are individual local observations, not averages or guaranteed speedups. Mac workload and CoreSimulator response times still affect the commands themselves. Only newly created test simulators were used, and they were deleted afterward.

<a id="development-and-contributions"></a>

## 🛠️ Development and contributions

Open `SwiftSimSlim.xcodeproj` and select **SwiftSimSlim → My Mac**. Use **Cmd-B** to build, **Cmd-R** to run, and **Cmd-U** for ordinary unit tests. Keep generated products in Xcode’s default DerivedData. The app and backend live in one Swift 6 / SwiftUI project; there is no bundled CLI, daemon, or helper service.

Read [AGENTS.md](../AGENTS.md) for project conventions and safety boundaries. The [ordinary checks](#reproduce-ordinary-checks) include the formatting command; [live acceptance](#reproduce-the-live-safety-matrix) is a separate, opt-in procedure using disposable simulators.

Bug reports and pull requests are welcome. [Open an issue](https://github.com/Anywhere-Music-Player/SwiftSimSlim/issues) with the macOS, Xcode, and simulator runtime versions, reproduction steps, and relevant command logs. Remove personal paths or other sensitive details before sharing logs.

For a pull request, explain the behavior change and validation performed. Keep changes focused, preserve upstream attribution and simulator safety boundaries, and report unit tests, live-runtime checks, and visual verification separately. See [UpstreamFollowUp.md](../UpstreamFollowUp.md) for the recorded upstream comparison and follow-up.

<a id="origin-and-license"></a>

## 📜 Origin and license

SwiftSimSlim adapted the initial interface, service catalog and simulator management behavior from [simslim by Interlap / MobAI](https://github.com/MobAI-App/simslim/tree/4ae1659a0c0265787c2a7047fab466b326ba6d7e). The app bundle includes the [MIT license](../LICENSE) with the original Copyright (c) 2026 Interlap notice.
