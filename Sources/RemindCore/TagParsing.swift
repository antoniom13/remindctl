import Foundation

public enum TagParsing: Sendable {
  nonisolated(unsafe) private static let tagPattern = /(?:^|\s)#(\w+)/

  public static func extractTags(from title: String) -> [String] {
    title.matches(of: tagPattern).map { String($0.output.1) }
  }

  public static func stripTags(from title: String) -> String {
    var result = title
    for match in title.matches(of: tagPattern).reversed() {
      result.removeSubrange(match.range)
    }
    return result.trimmingCharacters(in: .whitespaces)
  }

  public static func applyTags(to title: String, tags: [String]) -> String {
    guard !tags.isEmpty else { return title }
    let tagSuffix = tags.map { "#\($0)" }.joined(separator: " ")
    return "\(title) \(tagSuffix)"
  }

  public static func modifyTags(
    in title: String,
    adding tagsToAdd: [String],
    removing tagsToRemove: [String]
  ) -> String {
    var existingTags = extractTags(from: title)
    let cleanTitle = stripTags(from: title)
    existingTags.removeAll { tagsToRemove.contains($0) }
    for tag in tagsToAdd where !existingTags.contains(tag) {
      existingTags.append(tag)
    }
    return applyTags(to: cleanTitle, tags: existingTags)
  }
}
