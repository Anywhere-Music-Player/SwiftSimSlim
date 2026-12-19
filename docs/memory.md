# 📊 Measuring memory use

[SwiftSimSlim](../README.md) · [Quick start](../README.md#quick-start)

<a id="how-much-ram-can-it-save"></a>

## 📉 How much RAM can it save?

For a sense of scale, the original **simslim** project measured one simulator at **4.0 GB stock and 0.9 GB slimmed** on a 16 GB M1 Pro, with the same settling time. That 3.1 GB difference is an upstream measurement. Your result in SwiftSimSlim depends on the runtime, the services already running, the profile, and the app under test. [Upstream benchmark](https://github.com/MobAI-App/simslim/blob/7c52e891021e0bef13401f8c8ef0a10ced6e7eec/README.md#numbers)

To measure savings on your Mac, run your app in a booted simulator and note **Resident RAM**. Apply a profile in **Memory Use**, reopen the same app, allow the same settling time, then choose **Refresh RAM** from the row menu. Compare the two **Resident RAM** readings.

<a id="reading-the-ram-column"></a>

### 📊 Reading the RAM column

Click **Resident RAM** to open the breakdown for a running simulator. These three readings came from the same iPhone Duo sample on iOS 27.3 with 51 processes.

| Reading | Example | What it measures |
| --- | ---: | --- |
| **Resident RAM** | 174.7 MB | Estimated memory currently resident for the simulator’s process tree. Pages shared within that tree count once. Other simulators can share some of the same pages. |
| **Compressed or swapped** | 1.76 GB | Original size of pages that macOS compressed or moved to swap. macOS reports them together. The physical space occupied by this simulator’s compressed pages is unknown. |
| **Process footprint** | 1.94 GB | Sum of the memory that macOS charges to the individual processes, including compressed pages. This was the main RAM reading in earlier releases. |

The readings overlap. Use **Resident RAM** for a before-and-after comparison, or **Process footprint** when comparing with earlier releases. [Resident RAM release notes](releases/26.2.2.md)

- When an orange triangle appears next to **Resident RAM**, click it to see why macOS may keep private copies of library pages. If optional services are still enabled, **Review Optional Services…** previews changes for that simulator. A fully slim device shows that all managed optional services are already disabled. [RAM warning release notes](releases/26.2.1.md)

**Rebuild Shared Cache** appears when SwiftSimSlim confirms that the cache is missing. The cache is shared by all devices using that runtime. See the [26.3 notes](releases/26.3.md).
