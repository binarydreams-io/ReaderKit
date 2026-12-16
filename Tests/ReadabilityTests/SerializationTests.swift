// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
@testable import Readability
import SwiftSoup
import Testing

@Suite("Serialization Tests")
struct SerializationTests {
  @Test
  func `parse preserves pre code whitespace inside syntax highlight spans`() throws {
    let html = """
    <html>
    <body>
      <article>
        <h1>Code Sample</h1>
        <p>This is a sufficiently long paragraph, with commas, to satisfy scoring and extraction behavior.</p>
        <figure><pre><code><span class="line"><span class="kw">pub</span> fn main() {</span>
    <span class="line">    <span class="kw">return</span> value;</span>
    <span class="line">        deeperIndent();</span></code></pre></figure>
        <p>This trailing paragraph keeps the article shape stable for extraction.</p>
      </article>
    </body>
    </html>
    """

    let readability = try Readability(html: html)
    let result = try readability.parse()

    #expect(result.content.contains("<span>    <span>return</span> value;</span>"))
    #expect(result.content.contains("<span>        deeperIndent();</span>"))
    #expect(result.content.contains("</span>\n<span>    <span>return</span>"))
  }

  @Test
  func `short lines retain their paragraphs in a nested article`() throws {
    let source = "<article><div><div><p>First line</p><p>Second line</p><p>Third line</p></div></div></article>"
    let result = try Readability(html: source).parse()
    #expect(result.content.contains("First line</p><p>Second line</p><p>Third line"))
  }

  @Test
  func `print notes retain spaces punctuation and neighboring article text`() throws {
    let source = """
    <article><p>Opening paragraph with useful information and enough detail to read.</p>
    <div><div><p>A version of this article appears in print on </p><p>June 10</p><p>, 2026.</p></div></div>
    <p>Separate paragraph of the article that should stay separate.</p></article>
    """
    let (result, report) = try Readability(html: source, baseURL: URL(string: "https://www.nytimes.com/news")).parseWithInspection()
    #expect(report.finalContentSnapshot?.contentLength == result.textLength)
    #expect(result.content.contains("appears in print on June 10, 2026.</p>"))
    #expect(result.textContent.contains("appears in print on June 10, 2026."))
    #expect(result.textContent == (try SwiftSoup.parseBodyFragment(result.content).text()))
    #expect(result.content.contains("<p>Separate paragraph"))
  }

  @Test
  func `inline comments cannot introduce fake paragraph breaks`() throws {
    let source = "<article><div>Ab<!-- -->cd<!-- --> and <!-- -->ef<!-- -->.</div></article>"
    let result = try Readability(html: source).parse()
    #expect(result.content.contains("<p>Abcd and ef.</p>"))
  }

  @Test
  func `a nonbreaking space following an inline element survives trimming`() throws {
    let result = try Readability(html: "<article><p>Context <b>here</b>&nbsp;</p></article>").parse()
    #expect(result.content.contains("</b>&nbsp;</p>") || result.content.contains("</b>\u{a0}</p>"))
  }
}
