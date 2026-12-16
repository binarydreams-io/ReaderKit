// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

@testable import Readability
import SwiftSoup
import Testing

/// Tests for ContentExtractor functionality
@Suite("Content Extractor Tests")
struct ContentExtractorTests {

  // MARK: - Basic Extraction Tests

  @Test
  func `extract returns content for valid article`() throws {
    let html = """
    <html><body>
    <div class="article">
        <p>This is a paragraph with enough text to be considered content, and it has commas too.</p>
        <p>Second paragraph with more text content here.</p>
    </div>
    </body></html>
    """
    let doc = try SwiftSoup.parse(html)

    let extractor = ContentExtractor(doc: doc, options: .default)
    let result = try extractor.extract()

    #expect(result.content.tagName().lowercased() == "div")
    let text = try result.content.text()
    #expect(text.count >= 100)
  }

  @Test
  func `extract throws contentTooShort for empty document`() throws {
    let html = "<html><body></body></html>"
    let doc = try SwiftSoup.parse(html)

    let extractor = ContentExtractor(doc: doc, options: .default)

    let error = try #require(throws: ReadabilityError.self) {
      _ = try extractor.extract()
    }
    guard case .contentTooShort = error else {
      Issue.record("Expected .contentTooShort, got \(error)")
      return
    }
  }

  @Test
  func `extract throws tooManyElements when maxElementsToParse is exceeded`() throws {
    let html = """
    <html><body>
    <div class="article">
        <p>This is a paragraph with enough text to be considered content, and it has commas too.</p>
        <p>Second paragraph with more text content here.</p>
    </div>
    </body></html>
    """
    let doc = try SwiftSoup.parse(html)

    let options = ReadabilityOptions(maxElementsToParse: 1)
    let extractor = ContentExtractor(doc: doc, options: options)

    let error = try #require(throws: ReadabilityError.self) {
      _ = try extractor.extract()
    }
    guard case .tooManyElements = error else {
      Issue.record("Expected .tooManyElements, got \(error)")
      return
    }
  }

  @Test
  func `extract succeeds when element count is within maxElementsToParse`() throws {
    let html = """
    <html><body>
    <div class="article">
        <p>This is a paragraph with enough text to be considered content, and it has commas too.</p>
        <p>Second paragraph with more text content here.</p>
    </div>
    </body></html>
    """
    let doc = try SwiftSoup.parse(html)

    let options = ReadabilityOptions(maxElementsToParse: 1000)
    let extractor = ContentExtractor(doc: doc, options: options)
    let result = try extractor.extract()

    #expect(result.content.tagName().lowercased() == "div")
  }

  @Test
  func `inspection explains the longest short attempt and stable ties`() throws {
    let source = "<p>Small post.</p>"
    let (result, report) = try Readability(html: source).parseWithInspection()
    let plain = try Readability(html: source).parse()
    #expect(result.content == plain.content)
    #expect(result.textContent == "Small post.")
    #expect(report.passes.map(\.passNumber) == [1, 2, 3, 4])
    #expect(report.passes.map(\.activeFlags) == [["STRIP", "WEIGHT", "CLEAN"], ["WEIGHT", "CLEAN"], ["CLEAN"], []])
    for pass in report.passes {
      #expect(!pass.isAccepted)
      #expect(pass.contentLength == 11)
      let selected = try #require(pass.finalCandidate)
      #expect(selected.descriptor == pass.candidateContext?.candidateDescriptor)
      #expect(pass.initialWinner == nil)
    }
    #expect(report.selectionReason == .longestAttempt)
    #expect(report.selectedPassNumber == 1)
    #expect(report.finalContentSnapshot?.contentLength == result.textLength)
    #expect(report.cleanupSnapshots.suffix(2).map(\.stage) == ["after-trimBoundaryNonContent", "after-cleanForOutput"])
  }

  @Test(arguments: [0, 500])
  func `empty input never produces an empty ordinary article`(threshold: Int) {
    let options = ReadabilityOptions(minimumCharacterCount: threshold)
    #expect(throws: ReadabilityError.self) { try Readability(html: "", options: options).parse() }
    #expect(throws: ReadabilityError.self) { try Readability(html: "", options: options).parseWithInspection() }
  }

  @Test
  func `extract prefers high scoring elements`() throws {
    let html = """
    <html><body>
    <div class="sidebar">
        <p>Sidebar content with some text.</p>
    </div>
    <article class="main-article">
        <p>This is the main article with much more content, and commas, and length.</p>
        <p>Multiple paragraphs help increase the score significantly.</p>
    </article>
    </body></html>
    """
    let doc = try SwiftSoup.parse(html)

    let extractor = ContentExtractor(doc: doc, options: .default)
    let result = try extractor.extract()

    let text = try result.content.text()
    // Should prefer article content over sidebar
    #expect(text.contains("main article") || text.contains("Multiple paragraphs"))
  }

  @Test
  func `an apparently long enough article can become empty in final cleanup`() throws {
    let source = "<section><p>Advertisement</p></section><p class='related'>Real article.</p>"
    let options = ReadabilityOptions(minimumCharacterCount: 1)
    let (result, report) = try Readability(html: source, options: options).parseWithInspection()
    #expect(result.textContent == "Real article.")
    #expect(report.passes.first?.isAccepted == true)
    #expect(report.passes.count == 2)
    #expect(report.selectedPassNumber == 2)
    #expect(report.selectionReason == .postCleanupRetry)
  }

  @Test
  func `an explicit zero threshold still permits media-only pages`() throws {
    let source = "<article><figure><img src='https://example.org/photo.jpg'></figure></article>"
    let result = try Readability(html: source, options: .init(minimumCharacterCount: 0)).parse()
    #expect(result.content.contains("photo.jpg"))
    #expect(result.textContent.isEmpty)
  }

  // MARK: - Edge Cases

  @Test
  func `extract throws contentTooShort for body-less document`() throws {
    // SwiftSoup auto-inserts an empty <body>, so extraction fails on the
    // content-length check rather than the missing-element guard.
    let html = "<html><head><title>Test</title></head></html>"
    let doc = try SwiftSoup.parse(html)

    let extractor = ContentExtractor(doc: doc, options: .default)

    let error = try #require(throws: ReadabilityError.self) {
      _ = try extractor.extract()
    }
    guard case .contentTooShort = error else {
      Issue.record("Expected .contentTooShort, got \(error)")
      return
    }
  }

  @Test
  func `extract handles hidden content`() throws {
    let html = """
    <html><body>
    <div style="display:none">
        <p>This hidden content should not be considered.</p>
    </div>
    <div>
        <p>Visible content with enough text to be the main article, and commas too.</p>
    </div>
    </body></html>
    """
    let doc = try SwiftSoup.parse(html)

    let extractor = ContentExtractor(doc: doc, options: .default)
    let result = try extractor.extract()

    let text = try result.content.text()
    #expect(!text.contains("hidden content"))
    #expect(text.contains("Visible content"))
  }

  @Test
  func `extract ignores content hidden by hidden attribute`() throws {
    let html = """
    <html><body>
    <div hidden>
        <p>This hidden attribute content should not be considered.</p>
    </div>
    <div>
        <p>Visible content remains candidate text, with enough words and commas.</p>
    </div>
    </body></html>
    """
    let doc = try SwiftSoup.parse(html)

    let extractor = ContentExtractor(doc: doc, options: .default)
    let result = try extractor.extract()

    let text = try result.content.text()
    #expect(!text.contains("hidden attribute content"))
    #expect(text.contains("Visible content"))
  }

  @Test
  func `extract preserves structure during fallback`() throws {
    let html = """
    <html><body>
    <article>
        <p>Paragraph one with text content here.</p>
        <p>Paragraph two with more text content.</p>
    </article>
    </body></html>
    """
    let doc = try SwiftSoup.parse(html)

    let extractor = ContentExtractor(doc: doc, options: .default)
    let result = try extractor.extract()

    // Should have paragraphs
    let paragraphs = try result.content.select("p")
    #expect(paragraphs.count >= 1)
  }

  // MARK: - Configuration Tests

  @Test
  func `threshold controls retries on fresh documents`() throws {
    let source = "<p>Content here.</p><div class='related'><p>Additional paragraph.</p></div>"
    let normal = try Readability(html: source).parseWithInspection()
    let lenient = try Readability(html: source, options: .init(minimumCharacterCount: 13)).parseWithInspection()
    #expect(normal.report.passes.count == 4)
    #expect(normal.result.textContent == "Content here. Additional paragraph.")
    #expect(normal.report.selectedPassNumber == 2)
    #expect(normal.report.selectionReason == .longestAttempt)
    #expect(lenient.report.passes.count == 1)
    #expect(lenient.report.selectedPassNumber == 1)
    #expect(lenient.report.selectionReason == .thresholdMet)
    #expect(lenient.report.passes.first?.preparationSnapshots.isEmpty == false)
    #expect(lenient.report.passes.first?.isAccepted == true)
    #expect(lenient.result.textContent == "Content here.")
    #expect(!lenient.result.content.contains("Additional paragraph."))
  }

  @Test
  func `link density modifier changes which container survives conditional cleanup`() throws {
    func clean(modifier: Double) throws -> String {
      let html = """
      <article><div id="target"><p>Text before <a href="/news">a long inline hyperlink</a> and a little more text.</p></div>
      <div id="control"><p>This article paragraph contains enough prose and has no outgoing links.</p></div></article>
      """
      let doc = try SwiftSoup.parseBodyFragment(html)
      let root = try #require(doc.body())
      let cleaner = ArticleCleaner(options: .init(linkDensityModifier: modifier))
      try cleaner.cleanConditionally(root, tag: "div")
      #expect(try root.select("#control").count == 1)
      return try root.text()
    }
    #expect(try !clean(modifier: 0).contains("a long inline hyperlink"))
    #expect(try clean(modifier: 0.5).contains("a long inline hyperlink"))
  }
}
