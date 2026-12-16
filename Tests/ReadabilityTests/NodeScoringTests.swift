// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

@testable import Readability
import SwiftSoup
import Testing

/// Tests for NodeScoring utilities
/// These tests verify the score management functionality needed for Readability
@Suite("Node Scoring Tests")
struct NodeScoringTests {

  @Test(arguments: [
    ("div", 5.0), ("pre", 3), ("td", 3), ("blockquote", 3), ("p", 0), ("article", 0),
    ("address", -3), ("ol", -3), ("ul", -3), ("li", -3), ("h1", -5), ("h6", -5), ("th", -5)
  ])
  func `base score comes from the tag`(tag: String, expected: Double) throws {
    let doc = try SwiftSoup.parseBodyFragment("")
    let element = try doc.createElement(tag)
    let manager = NodeScoringManager()
    #expect(!manager.isInitialized(element))
    #expect(manager.getContentScore(for: element) == 0)
    #expect(manager.initializeNode(element).baseScore == expected)
    #expect(manager.getContentScore(for: element) == expected)
  }

  @Test
  func `initializeNode only initializes once`() throws {
    let manager = NodeScoringManager()
    let html = "<div>Test</div>"
    let doc = try SwiftSoup.parse(html)
    let div = try #require(doc.select("div").first())

    let first = manager.initializeNode(div)
    let second = manager.initializeNode(div)

    // First should set to 5
    #expect(first.contentScore == 5.0)
    // Second should return existing
    #expect(second.contentScore == 5.0)

    // Add to score
    manager.addToScore(10.0, for: div)

    // Third should still return the same (with added score)
    let third = manager.initializeNode(div)
    #expect(third.contentScore == 15.0)
  }

  @Test(arguments: [
    ("article-content", "", 25.0), ("comment-section", "", -25), ("", "sidebar", -25),
    ("article", "sidebar", 0), ("Article", "main", 50), ("foo hid", "", -25), ("orchid", "", 0),
    ("cta-link call-to-action", "", -25), ("octagon", "", 0), ("cta widget", "cta", -75)
  ])
  func `ordinary and inspected scores apply the same attribute weights`(
    css: String, id: String, expected: Double
  ) throws {
    let doc = try SwiftSoup.parseBodyFragment("<div class='\(css)' id='\(id)'>Test</div>")
    let div = try #require(doc.select("div").first())
    let regular = NodeScoringManager().initializeNode(div)
    let inspected = NodeScoringManager(recordComponents: true).initializeNode(div)
    #expect(regular.classWeight == expected)
    #expect(regular.components.isEmpty)
    #expect(inspected.classWeight == expected)
    #expect(inspected.components.reduce(0) { $0 + $1.points } == expected)
    #expect(inspected.contentScore == regular.contentScore)
    #expect(NodeScoringManager(weightClasses: false).initializeNode(div).classWeight == 0)
  }

  // MARK: - getLinkDensity Tests

  @Test
  func `getLinkDensity returns 0 for no links`() throws {
    let html = "<div>Just text without links</div>"
    let doc = try SwiftSoup.parse(html)
    let div = try #require(doc.select("div").first())

    let density = try DOMHelpers.getLinkDensity(div)

    #expect(density == 0)
  }

  @Test
  func `getLinkDensity calculates correctly`() throws {
    let html = "<div>Text <a href='http://example.com'>link text</a> more text</div>"
    let doc = try SwiftSoup.parse(html)
    let div = try #require(doc.select("div").first())

    let density = try DOMHelpers.getLinkDensity(div)

    // Total text: "Text link text more text" = 24 chars
    // Link text: "link text" = 9 chars
    // Density: 9/24 = 0.375
    #expect(density > 0.3 && density < 0.4)
  }

  @Test
  func `getLinkDensity applies hash URL coefficient`() throws {
    let html = """
    <div>
        Text before
        <a href='#anchor'>hash link</a>
        <a href='http://example.com'>normal link</a>
        Text after
    </div>
    """
    let doc = try SwiftSoup.parse(html)
    let div = try #require(doc.select("div").first())

    let density = try DOMHelpers.getLinkDensity(div)

    let length = try DOMHelpers.getInnerText(div).count
    #expect(density == (9.0 * 0.3 + 11.0) / Double(length))
  }

  @Test
  func `getLinkDensity returns 0 for empty element`() throws {
    let html = "<div></div>"
    let doc = try SwiftSoup.parse(html)
    let div = try #require(doc.select("div").first())

    let density = try DOMHelpers.getLinkDensity(div)

    #expect(density == 0)
  }

  @Test(arguments: [(24, 0.0), (25, 2), (99, 2), (100, 3), (300, 5), (500, 5)])
  func `paragraph length contributes whole points to ancestors only`(length: Int, expected: Double) throws {
    let text = String(repeating: "a", count: length)
    let doc = try SwiftSoup.parseBodyFragment("<article><p>\(text)</p></article>")
    let paragraph = try #require(doc.select("p").first())
    let parent = try #require(paragraph.parent())
    let manager = NodeScoringManager()
    try manager.scoreAncestors(of: paragraph)
    #expect(!manager.isInitialized(paragraph))
    #expect(manager.getContentScore(for: parent) == expected)
  }

  @Test
  func `commas of both widths contribute but hidden paragraphs do not`() throws {
    let html = """
    <article class="content">
      <p>One complete paragraph, with two，distinct delimiters.</p>
      <p hidden>Hidden text with enough characters for scoring.</p>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let manager = NodeScoringManager()
    for paragraph in try doc.select("p") {
      try manager.scoreAncestors(of: paragraph)
    }
    let article = try #require(doc.select("article").first())
    #expect(manager.getContentScore(for: article) == 29)
  }

  @Test
  func `the first five ancestors share the paragraph score`() throws {
    let text = "Content with enough text for scoring"
    let html = String(repeating: "<section>", count: 6) + "<p>\(text)</p>" + String(repeating: "</section>", count: 6)
    let doc = try SwiftSoup.parseBodyFragment(html)
    let child = try #require(doc.select("p").first())
    let manager = NodeScoringManager()
    try manager.scoreAncestors(of: child)
    let actual = try doc.select("section").reversed().map { manager.getContentScore(for: $0) }
    #expect(actual == [2.0, 1, 2.0 / 6, 2.0 / 9, 2.0 / 12, 0])
  }

  // MARK: - TopCandidates Tests

  @Test
  func `TopCandidates maintains sorted order`() throws {
    let html = "<div><p id='a'></p><p id='b'></p><p id='c'></p></div>"
    let doc = try SwiftSoup.parse(html)
    let pa = try #require(doc.select("p#a").first())
    let pb = try #require(doc.select("p#b").first())
    let pc = try #require(doc.select("p#c").first())

    let top = TopCandidates(maxCount: 3)
    top.add(Candidate(element: pb, score: 20))
    top.add(Candidate(element: pa, score: 30))
    top.add(Candidate(element: pc, score: 10))

    #expect(top.all[0].score == 30)
    #expect(top.all[1].score == 20)
    #expect(top.all[2].score == 10)
  }

  @Test
  func `TopCandidates respects max count`() throws {
    let html = "<div><p id='a'></p><p id='b'></p><p id='c'></p><p id='d'></p></div>"
    let doc = try SwiftSoup.parse(html)
    let pa = try #require(doc.select("p#a").first())
    let pb = try #require(doc.select("p#b").first())
    let pc = try #require(doc.select("p#c").first())
    let pd = try #require(doc.select("p#d").first())

    let top = TopCandidates(maxCount: 2)
    top.add(Candidate(element: pa, score: 10))
    top.add(Candidate(element: pb, score: 20))
    top.add(Candidate(element: pc, score: 30))
    top.add(Candidate(element: pd, score: 5))

    #expect(top.all.count == 2)
    #expect(top.all[0].score == 30)
    #expect(top.all[1].score == 20)
  }

  @Test
  func `TopCandidates best returns highest`() throws {
    let html = "<div><p id='a'></p><p id='b'></p></div>"
    let doc = try SwiftSoup.parse(html)
    let pa = try #require(doc.select("p#a").first())
    let pb = try #require(doc.select("p#b").first())

    let top = TopCandidates(maxCount: 3)
    top.add(Candidate(element: pa, score: 10))
    top.add(Candidate(element: pb, score: 50))

    #expect(top.all.first?.score == 50)
  }

  @Test
  func `TopCandidates isEmpty when no candidates`() {
    let top = TopCandidates(maxCount: 5)

    #expect(top.all.isEmpty == true)
  }

  @Test
  func `TopCandidates handles same score elements`() throws {
    let html = "<div><p id='a'></p><p id='b'></p></div>"
    let doc = try SwiftSoup.parse(html)
    let pa = try #require(doc.select("p#a").first())
    let pb = try #require(doc.select("p#b").first())

    let top = TopCandidates(maxCount: 2)
    top.add(Candidate(element: pa, score: 10))
    top.add(Candidate(element: pb, score: 10))

    #expect(top.all.map { $0.element.id() } == ["a", "b"])
  }
}
