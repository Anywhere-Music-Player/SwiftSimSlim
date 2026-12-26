import Foundation

enum SlimmingMode: String, CaseIterable, Identifiable {
  case memory = "Memory Use"
  case disk = "Disk Size"

  var id: String { rawValue }
}

struct SimulatorDevice: Sendable, Decodable, Identifiable, Equatable {
  let udid: String
  let name: String
  let state: String
  let osVersion: String
  let managedDisabled: Int?
  let managedTotal: Int
  let statusError: String?
  let memory: SimulatorMeasurement?
  let memoryError: String?
  var deviceSet: String? = nil
  var liveDisabled: Set<String>? = nil

  var id: String { udid }
  var isBooted: Bool { state == "Booted" }
  var canPrepareOffline: Bool {
    state == "Shutdown" && ServiceCatalog.supportsPersistence(osVersion)
  }
}

struct SlimCategory: Sendable, Decodable, Identifiable, Equatable {
  let id: String
  let name: String
  let description: String
  let downside: String
  let approxMemoryMB: Int
  let labels: [String]
  let serviceDescriptions: [String: String]?
  let alwaysEnabled: [AlwaysEnabledService]?

  var alwaysEnabledServices: [AlwaysEnabledService] {
    alwaysEnabled ?? []
  }

  var approximateMemoryText: String {
    "Uses ~\(approxMemoryMB) MB RAM"
  }

  func serviceDescription(for label: String) -> String {
    serviceDescriptions?[label] ?? "Apple background service."
  }
}

struct AlwaysEnabledService: Sendable, Decodable, Identifiable, Equatable {
  let label: String
  let reason: String

  var id: String { label }
}

struct SimulatorMeasurement: Sendable, Decodable, Equatable {
  let processes: Int
  let bytes: Int64
  var residentBytes: Int64? = nil
  var compressedOrSwappedBytes: Int64? = nil
  var sharedCacheUnshared: Bool? = nil
  var runtimeCache: RuntimeCacheStatus? = nil
  var hasCacheWarning: Bool { runtimeCache == .missing || sharedCacheUnshared == true }

  var residentText: String {
    residentBytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .memory) } ?? "N/A"
  }

  var compressedOrSwappedText: String {
    compressedOrSwappedBytes.map {
      ByteCountFormatter.string(fromByteCount: $0, countStyle: .memory)
    }
      ?? "N/A"
  }

  var footprintText: String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory)
  }
}

struct SimulatorDiskMeasurement: Sendable, Decodable, Equatable {
  let bytes: Int64

  var sizeText: String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }
}

struct DiskCleanupCategory: Sendable, Decodable, Identifiable, Equatable {
  let id: String
  let name: String
  let description: String
  let downside: String
  let recovery: String
  let risk: String
  let defaultSelected: Bool
  let canClean: Bool
}

struct SimulatorDiskCleanupMeasurement: Sendable, Decodable, Equatable {
  let id: String
  let bytes: Int64
  let targets: Int

  var sizeText: String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }
}

struct SimulatorDiskStorageMeasurement: Sendable, Decodable, Identifiable, Equatable {
  let id: String
  let name: String
  let description: String
  let bytes: Int64

  var sizeText: String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }

  var systemImage: String {
    switch id {
    case "installed-apps", "apps-and-data": return "app.dashed"
    case "documents": return "doc"
    case "app-data": return "externaldrive"
    case "user-media": return "photo.on.rectangle"
    case "wallpapers": return "photo"
    case "system-assets": return "shippingbox"
    case "other-system-data": return "gearshape"
    default: return "folder"
    }
  }
}

struct SimulatorDiskCleanupPlan: Sendable, Decodable, Equatable {
  let udid: String
  let totalBytes: Int64
  let cleanableBytes: Int64
  let categories: [SimulatorDiskCleanupMeasurement]
  let storage: [SimulatorDiskStorageMeasurement]

  func bytes(for categoryID: String) -> Int64 {
    categories.first(where: { $0.id == categoryID })?.bytes ?? 0
  }

  func storageBytes(for storageID: String) -> Int64 {
    storage.first(where: { $0.id == storageID })?.bytes ?? 0
  }
}

struct SimulatorDiskCleanupResult: Sendable, Decodable, Equatable {
  let udid: String
  let categoryIds: [String]
  let beforeBytes: Int64
  let afterBytes: Int64
  let reclaimedBytes: Int64
  let wasBooted: Bool
  let bootStateRestored: Bool

  var reclaimedText: String {
    ByteCountFormatter.string(fromByteCount: reclaimedBytes, countStyle: .file)
  }
}

struct SimulatorMutationResult: Sendable, Decodable, Equatable {
  let action: String
  let udid: String
  let name: String?
  let sourceUdid: String?
}

enum ServiceSlimState: Equatable {
  case pending
  case mismatch
  case stock
  case partial(disabled: Int, total: Int)
  case full(total: Int)
  case unknown

  var title: String {
    switch self {
    case .pending: return "Pending verification"
    case .mismatch: return "Profile mismatch"
    case .stock: return "Stock"
    case .partial(let disabled, let total): return "Partial (\(disabled)/\(total))"
    case .full(let total): return "Fully slim (\(total)/\(total))"
    case .unknown: return "Unknown while shutdown"
    }
  }

  var systemImage: String {
    switch self {
    case .pending: return "clock"
    case .mismatch: return "exclamationmark.triangle"
    case .stock: return "circle.fill"
    case .partial: return "circle.lefthalf.filled"
    case .full: return "circle"
    case .unknown: return "questionmark.circle"
    }
  }
}

struct BatchProgress: Identifiable, Equatable {
  let id = UUID()
  var completed = 0
  let total: Int
  let action: String
  var isDiskAnalysis = false
  var ticketIDs: Set<UUID> = []
  var stopping = false
  var fraction: Double { total == 0 ? 0 : Double(completed) / Double(total) }
}

struct ActivityEntry: Identifiable, Equatable {
  enum Level {
    case info
    case success
    case failure
  }

  let id = UUID()
  let date = Date()
  let level: Level
  let message: String
}

struct PresentedError: Identifiable {
  let id = UUID()
  let message: String
}
