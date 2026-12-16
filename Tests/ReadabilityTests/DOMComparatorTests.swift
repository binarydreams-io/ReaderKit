// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

@testable import Readability
import Testing

@Suite("DOM Comparator Tests")
struct DOMComparatorTests {
  @Test
  func `normal text comparison collapses HTML whitespace`() {
    let comparison = DOMComparator.compare(
      "<article><p>Hello    world</p></article>",
      "<article><p>Hello world</p></article>"
    )
    #expect(comparison.isEqual)
  }

  @Test
  func `boolean attributes compare by presence`() {
    let comparison = DOMComparator.compare(
      "<article><iframe allowfullscreen></iframe></article>",
      "<article><iframe allowfullscreen=\"allowfullscreen\"></iframe></article>"
    )
    #expect(comparison.isEqual)
  }

  @Test
  func `pre text comparison preserves indentation`() {
    let comparison = DOMComparator.compare(
      "<article><pre><code><span> return value;</span></code></pre></article>",
      "<article><pre><code><span>    return value;</span></code></pre></article>"
    )
    #expect(!comparison.isEqual)
    #expect(comparison.diff.contains("Text mismatch"))
    #expect(comparison.diff.contains("····return·value;"))
  }

  @Test
  func `pre text comparison preserves blank lines`() {
    let comparison = DOMComparator.compare(
      "<article><pre><code>alpha\nbeta</code></pre></article>",
      "<article><pre><code>alpha\n\nbeta</code></pre></article>"
    )
    #expect(!comparison.isEqual)
    #expect(comparison.diff.contains("Text mismatch"))
    #expect(comparison.diff.contains("alpha\\n\\nbeta"))
  }

  @Test(arguments: [
    ("<div><span>one</span><em>two</em></div>", "<div><span>one</span></div><em>two</em>"),
    ("<p>Hello<strong>world</strong></p>", "<p>Hello <strong>world</strong></p>"),
    ("<p><b>One</b><i>Two</i></p>", "<p><b>One</b> <i>Two</i></p>"),
    ("<p>3 kg</p>", "<p>3&nbsp;kg</p>"),
    ("<textarea>A B</textarea>", "<textarea>A  B</textarea>")
  ])
  func `tree boundaries and visible whitespace affect equality`(actual: String, expected: String) {
    let comparison = DOMComparator.compare(actual, expected)
    #expect(!comparison.isEqual)
    #expect(comparison.diff.contains("/"))
  }

  @Test
  func `indentation around blocks does not change whitespace between inline words`() {
    let a = "<div><p>First <b>word</b></p>\n  <p>Second</p></div>"
    let b = "<div><p>First<b> word</b></p><p>Second</p></div>"
    #expect(DOMComparator.compare(a, b).isEqual)
  }
}
