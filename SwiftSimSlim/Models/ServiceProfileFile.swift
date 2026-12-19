import Foundation

/// The service selection used by upstream's simslim on --profile.
struct ServiceProfileFile: Codable {
  let name: String?
  let description: String?
  let except: [String]?
  let keep: [String]?

  init(categories: Set<String>, labels: Set<String>) {
    name = nil
    description = nil
    except = categories.isEmpty ? nil : categories.sorted()
    let covered = ServiceCatalog.categories.filter { categories.contains($0.id) }.flatMap(\.labels)
    let individual = labels.subtracting(covered)
    keep = individual.isEmpty ? nil : individual.sorted()
  }

  func data() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    if except == nil && keep == nil { return Data("{}\n".utf8) }
    return try encoder.encode(self) + Data([10])
  }

  static func selection(from data: Data) throws -> (categories: Set<String>, labels: Set<String>) {
    guard let fields = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      Set(fields.keys).isSubset(of: ["name", "description", "except", "keep"])
    else { throw SimulatorError("Select a simslim service profile JSON file.") }
    let profile = try JSONDecoder().decode(Self.self, from: data)
    func entries(_ strings: [String]?) -> Set<String> {
      Set(
        (strings ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter {
          !$0.isEmpty
        })
    }
    let categories = entries(profile.except)
    let labels = entries(profile.keep)
    _ = try ServiceCatalog.desired(except: categories, keep: labels)
    let covered = ServiceCatalog.categories.filter { categories.contains($0.id) }.flatMap(\.labels)
    return (categories, labels.subtracting(covered).subtracting(ServiceCatalog.compatibility))
  }
}

extension AppModel {
  func importServiceProfile(_ data: Data) throws {
    let selection = try ServiceProfileFile.selection(from: data)
    settings.disabledHighRisk = []
    keptCategoryIDs = selection.categories
    keptServiceLabels = selection.labels
  }
}
