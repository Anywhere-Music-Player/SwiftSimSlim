import Foundation
import Testing

@testable import SwiftSimSlim

@Test @MainActor func profileFilesRoundTripAndRejectInvalidFilesAtomically() throws {
  let suite = "SwiftSimSlim-profile-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let model = AppModel(deviceSets: [], defaults: defaults)
  let category = try #require(ServiceCatalog.categories.first { $0.id == "widgets" })
  let individual = try #require(
    ServiceCatalog.slimmable.subtracting(category.labels).sorted().first)
  let required = try #require(ServiceCatalog.compatibility.first)
  let profile = try JSONSerialization.data(withJSONObject: [
    "name": "QA", "description": "Test", "except": [" widgets "],
    "keep": [individual, category.labels[0], required],
  ])
  try model.importServiceProfile(profile)
  #expect(model.keptCategoryIDs == ["widgets"])
  #expect(model.keptServiceLabels == [individual])
  let data = try ServiceProfileFile(
    categories: model.keptCategoryIDs, labels: model.keptServiceLabels
  ).data()
  let dictionary = try #require(try JSONSerialization.jsonObject(with: data) as? [String: [String]])
  #expect(dictionary == ["except": ["widgets"], "keep": [individual]])
  for invalid in [
    "{\"category\":[]}", "{\"keep\":[\"com.apple.unknown\"]}", "{\"except\":[42]}", "[]",
    "not JSON",
  ] {
    #expect(throws: (any Error).self) { try model.importServiceProfile(Data(invalid.utf8)) }
    #expect(model.keptCategoryIDs == ["widgets"] && model.keptServiceLabels == [individual])
  }
  let full = try ServiceProfileFile(categories: [], labels: []).data()
  #expect(String(decoding: full, as: UTF8.self) == "{}\n")
  try model.importServiceProfile(full)
  #expect(model.keptCategoryIDs.isEmpty && model.keptServiceLabels.isEmpty)
}
