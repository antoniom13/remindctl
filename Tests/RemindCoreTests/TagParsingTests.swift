import Testing
@testable import RemindCore

@Suite("Tag Parsing")
struct TagParsingTests {
  @Test("extracts hashtags from title")
  func extractTags() {
    let tags = TagParsing.extractTags(from: "Buy groceries #errands #urgent")
    #expect(tags == ["errands", "urgent"])
  }

  @Test("returns empty array when no tags")
  func noTags() {
    let tags = TagParsing.extractTags(from: "Buy groceries")
    #expect(tags == [])
  }

  @Test("strips tags from title")
  func stripTags() {
    let title = TagParsing.stripTags(from: "Buy groceries #errands #urgent")
    #expect(title == "Buy groceries")
  }

  @Test("does not match hashtags inside URLs")
  func urlSafety() {
    let tags = TagParsing.extractTags(from: "Check https://example.com#section")
    #expect(tags == [])
  }

  @Test("matches tag at start of string")
  func tagAtStart() {
    let tags = TagParsing.extractTags(from: "#urgent Buy groceries")
    #expect(tags == ["urgent"])
  }

  @Test("appends tags to title")
  func appendTags() {
    let title = TagParsing.applyTags(to: "Buy groceries", tags: ["errands", "urgent"])
    #expect(title == "Buy groceries #errands #urgent")
  }

  @Test("handles tag followed by punctuation")
  func tagWithPunctuation() {
    // Tags should only match word characters, punctuation is left in title
    let tags = TagParsing.extractTags(from: "Buy groceries #errands!")
    #expect(tags == ["errands"])
  }

  @Test("adds and removes tags from existing title")
  func modifyTags() {
    let title = TagParsing.modifyTags(
      in: "Buy groceries #errands #urgent",
      adding: ["weekly"],
      removing: ["urgent"]
    )
    #expect(title == "Buy groceries #errands #weekly")
  }
}
