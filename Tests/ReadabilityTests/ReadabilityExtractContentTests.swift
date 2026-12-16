// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: Apache-2.0

import Foundation
@testable import Readability
import SwiftSoup
import Testing

@Suite("Readability.extractContent")
struct ReadabilityExtractContentTests {
  private static let html = """
  <html><head><title>My Post — Example</title></head><body>
    <article>
      <h1>My Post</h1>
      <p>First paragraph with enough words to be considered real article content here.</p>
      <p>Second paragraph with additional words so the extractor keeps this block intact.</p>
    </article>
  </body></html>
  """

  @Test
  func `extractContent returns a non-empty cleaned element`() throws {
    let readability = try Readability(html: Self.html, baseURL: URL(string: "https://example.com/post"))
    let readable = try readability.extractContent()
    #expect(readable.title.isEmpty == false)
    let text = try readable.content.text()
    #expect(text.contains("First paragraph"))
    #expect(text.contains("Second paragraph"))
  }

  @Test
  func `the DOM handoff preserves parsed structure and metadata`() throws {
    let base = URL(string: "https://example.com/post")
    let parsed = try Readability(html: Self.html, baseURL: base).parse()
    let readable = try Readability(html: Self.html, baseURL: base).extractContent()
    let comparison = DOMComparator.compare(try readable.content.html(), parsed.content)
    #expect(comparison.isEqual, "\(comparison.diff)")
    #expect(readable.title == parsed.title)
    #expect(readable.textContent == parsed.textContent)
    #expect(readable.excerpt == parsed.excerpt)
  }
}
