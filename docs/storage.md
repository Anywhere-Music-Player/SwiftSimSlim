# 💾 Managing simulator storage

[SwiftSimSlim](../README.md) · [Quick start](../README.md#quick-start)

**Review the selection before confirming.** All regular cleanup categories start selected. Large app removal is a separate action and starts with nothing selected. [Restoring a service profile](guide.md#preview-save-export-and-restore) cannot recover deleted files.

[![Disk Cleanup categories](images/swiftsimslim-settings-disk.webp)](images/swiftsimslim-settings-disk.webp)

<a id="disk-analysis-and-cleanup"></a>

## 🧹 Disk analysis and cleanup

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

<a id="full-slim--clean"></a>

## 🪄 Full Slim & Clean

Click **Full Slim & Clean** in the toolbar to open its confirmation directly, or use the same action in the **Simulator** menu. The resizable confirmation uses your saved service exceptions and cleanup choices. Adjusting the checkboxes here affects just this run. With the service profile selected, the app saves the original service state and applies and verifies the profile before cleaning the selected categories. A backup or profile failure stops before cleanup. Previously booted devices can be reopened afterward.

**Stop Idle Services** is available in the confirmation when the profile disables all optional services. You can also select simulators and change it directly under **Memory Use** without cleaning the disk. Checks require the full disabled profile. SwiftSimSlim remembers this setting per device and checks only while the app is running. Applying another service profile turns monitoring off.

Inspired by [simslim’s idle timeout](https://github.com/MobAI-App/simslim/pull/85), SwiftSimSlim keeps the full disabled profile in place. It samples launchd every 15 seconds and requests a stop only for a disabled, allowlisted service with the same PID and zero active references for the selected idle interval (30 seconds by default). It skips checks while a third-party UIKit app is detected. Sampling can miss activity between checks. No services are re-enabled on demand, and no additional simulator libraries are installed.

Apps, Documents, photos, and app settings are preserved. This is not an Erase, does not promise zero RAM use, and cannot prevent all future downloads. The required compatibility services remain enabled. If you need selective cleanup, use **Clean Disk…** instead.

<a id="large-apps"></a>

## 📦 Uninstall large apps across simulators

In **Disk Size**, select one or more simulators. Use the checkbox above the device list to select all visible simulators. Open **Review Large Apps…** in the sidebar or **Large Apps** in the toolbar when multiple simulators are selected.

The list shows each developer-installed copy over 100 MB (100,000,000 bytes), largest first. The size includes the app bundle, Documents and other private data on that simulator. Hard links within an installation count once. Shared App Groups and separate extension containers are excluded. Apps with incomplete measurements are skipped. The estimate uses allocated blocks, so APFS sharing can reduce the space actually freed.

Choose individual copies or use **Select All**, review the combined size, then choose **Uninstall Selected…** and confirm. **This permanently deletes the selected apps and their private data without a backup.** Neither Clean Disk nor Full Slim & Clean includes this action.

Scanning does not boot simulators. Uninstalling may temporarily boot each affected simulator. SwiftSimSlim rechecks the size and container registration before uninstalling each reviewed copy. If iOS queues the app's files for deletion, SwiftSimSlim waits up to 90 seconds for the matching containers to disappear before restoring the original boot state. If files are still queued, boot the simulator to let iOS finish. **Stop** cancels remaining work. Completed removals cannot be undone. Refresh to check any unconfirmed results.

<a id="inspect-apps-and-selectively-delete-private-data"></a>

## 📱 Inspect apps and selectively delete private data

Select one simulator and open **Apps & Data** from the Disk toolbar, **Manage Apps & Data…** inside the **Apps & Data** card under Retained Storage, or the row menu. The searchable list shows developer-installed apps, largest first, with allocated bundle, Documents, other private data, and known total sizes. Inspection works while the simulator is shutdown and does not boot it. System runtime apps are excluded. Shared App Groups and User Media are reported separately; extension data containers are not attributed to their parent app. Unknown sizes remain marked unknown. APFS sharing and changing app files mean these totals are not guaranteed reclaimed space.

Select one app, choose an action, and confirm with the red deletion button:

- **Uninstall App** uses CoreSimulator to remove that app and its private data. Shared group data may remain.
- **Delete Documents** clears only that app's Documents contents.
- **Clear App Data** clears its other private files, including preferences, databases, caches, and temporary files. Documents and shared containers remain.

These operations permanently delete the selected data and have no automatic backup. A simulator clone is the recovery option before deletion; saved service-state snapshots cannot restore files. The backend resolves the exact UUID and device set, revalidates the app's container registration through CoreSimulator, and shuts down before direct file deletion. It restores the original boot state even after an operation fails or is cancelled; a partial deletion is not rolled back. Previously shutdown simulators can briefly boot for validation or uninstall.

**Open Photos in Simulator** starts the selected simulator and opens Photos for selecting and deleting media there. The app does not directly remove Photos database files or shared App Group contents. The existing routine disk cleanup still excludes app bundles, Documents, and user media.

Validation covers temporary-fixture size accounting, selective deletion, container identity/path rejection, shutdown-before-clear, uninstall routing, and boot-state recovery. The UI test opens the inventory and deletion confirmation using temporary sample apps, then cancels; it does not delete real simulator apps.

Earlier release notes cover [wallpaper controls](releases/26.1.2.md), [device management services](releases/26.1.1.md), and [Full Slim & Clean](releases/26.1.md).
