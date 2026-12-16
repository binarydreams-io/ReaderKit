// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: Apache-2.0

import Foundation
@testable import Readability
import SwiftSoup
import Testing

@Suite("Article Preservation")
struct ArticlePreservationTests {
  private let url = URL(string: "https://example.org/news/1")!
  private let prose = "<p>" + String(
    repeating: "One complete paragraph of useful article body with some necessary context and explanation. ",
    count: 7
  ) + "</p>"

  private func parse(_ body: String, head: String = "", options: ReadabilityOptions = .default) throws -> ReadabilityResult {
    let source = "<head><title>Introduction</title>\(head)</head><body>\(body)</body>"
    return try Readability(html: source, baseURL: url, options: options).parse()
  }

  @Test
  func `a canonical URL cannot turn an ordinary story into a photo post`() throws {
    let widget = """
    <div class="tgme_widget_message" data-post="channel/7">
    <a class="tgme_widget_message_photo_wrap" style="background-image:url('https://cdn.example/photo.jpg')"></a>
    </div>
    """
    let result = try parse("<article>\(prose)</article>\(widget)", head: "<link rel='canonical' href='https://t.me/channel/7'>")
    #expect(result.textContent.contains("One complete paragraph"))
  }

  @Test
  func `short paragraphs keep their boundaries`() throws {
    let result = try parse("<div><p>First line</p><p>Second line</p><p>Third line</p><p>Fourth line</p></div>")
    let doc = try SwiftSoup.parseBodyFragment(result.content)
    let paragraphs = try doc.select("p").map { try $0.text() }
    #expect(paragraphs == ["First line", "Second line", "Third line", "Fourth line"])
  }

  @Test
  func `removing a discussion preserves surrounding text`() throws {
    let result = try parse("<article>\(prose)<div>Original part of the text<div id='disqus_thread'>Comments</div></div></article>")
    #expect(result.textContent.contains("Original part of the text"))
  }

  @Test
  func `removing the gallery keeps its siblings`() throws {
    let html = """
    <article>\(prose)<div><p>Original section</p><div data-scald-gallery='1'><ul><li>Gallery</li></ul></div>
    <p>Second section</p></div></article>
    """
    let result = try parse(html)
    #expect(result.textContent.contains("Original section") && result.textContent.contains("Second section"))
  }

  @Test
  func `a figure with a share class is still an illustration`() throws {
    let html = "<article>\(prose)<figure class='share-image'><img src='photo.jpg'><figcaption>Original caption</figcaption></figure></article>"
    let result = try parse(html)
    #expect(result.content.contains("photo.jpg") && result.textContent.contains("Original caption"))
  }

  @Test(arguments: [3, 9])
  func `disabled class weights also apply to promoted ancestors`(depth: Int) throws {
    func scores(_ name: String) throws -> [InspectionReport.Candidate] {
      let text = "<p>Here is a short sentence, with small enough text to try each pass.</p>"
      let content = String(repeating: "<section>", count: depth) + text + String(repeating: "</section>", count: depth)
      let html = "<div class='\(name)'>\(content)</div>"
      let report = try Readability(html: html, baseURL: url).parseWithInspection().report
      try #require(report.passes.count == 4)
      return try report.passes.map { try #require($0.finalCandidate) }
    }
    let positive = try scores("content")
    let neutral = try scores("untitled")
    for index in positive.indices {
      let candidate = positive[index]
      let expectedBonus: Double = index < 2 ? 25 : 0
      #expect(candidate.score == neutral[index].score + expectedBonus)
      #expect(candidate.classWeightTotal == expectedBonus)
      #expect(candidate.childrenScore == neutral[index].childrenScore)
    }
  }

  @Test
  func `inspected scores separate contributions from link density`() throws {
    let html = "<article><p>Here is a short sentence with <a href='https://example.org'>some links</a>.</p></article>"
    let report = try Readability(html: html, baseURL: url).parseWithInspection().report
    let winner = try #require(report.passes.first?.initialWinner)
    #expect(winner.childrenScore == 2)
    #expect(winner.linkDensityAdjustment < 0)
    #expect(winner.score == winner.childrenScore + winner.linkDensityAdjustment)
  }

  @Test
  func `empty video pattern means default after assignment too`() throws {
    let html = """
    <article>\(prose)<iframe src='https://example.org/widget'></iframe>
      <iframe src='https://www.youtube.com/embed/demo'></iframe></article>
    """
    var options = ReadabilityOptions(allowedVideoURLPattern: "example.org")
    options.allowedVideoURLPattern = ""
    let first = try parse(html, options: .init(allowedVideoURLPattern: "")).content
    let second = try parse(html, options: options).content
    for content in [first, second] {
      #expect(content.contains("youtube.com/embed/demo"))
      #expect(!content.contains("example.org/widget"))
    }
  }

  @Test
  func `resolve srcset candidate without descriptor`() throws {
    let html = "<article>\(prose)<figure><img src='p.jpg' srcset='small.jpg, large.jpg 2x'></figure></article>"
    let result = try parse(html)
    #expect(result.content.contains("https://example.org/news/small.jpg"))
  }

  @Test
  func `use a publisher fallback declared by the parser`() throws {
    let result = try parse("<article>\(prose)</article>", head: "<meta name='dc:publisher' content='Journal'>")
    #expect(result.siteName == "Journal")
  }

  @Test
  func `retained author profile still supplies a byline`() throws {
    let profile = """
    <div data-type="AuthorProfile"><a href="profile"><img src="pic.jpg"></a><span class="author">Chris</span>
    <time datetime="2026-03-04">March</time></div>
    """
    let html = "<head><title>Introduction</title></head><body><article>\(profile)\(prose)</article></body>"
    let result = try Readability(html: html, baseURL: URL(string: "https://ehow.com/news/1")).parse()
    #expect(result.byline == "Chris")
    #expect(result.textContent.contains("Chris"))
    let control = try parse("<article>\(profile)\(prose)</article>")
    #expect(control.byline == "Chris")
    #expect(!control.textContent.contains("Chris"))
  }

  @Test
  func `first valid author wins unless metadata already supplied one`() throws {
    let article = """
    <article>
      <span class="byline">https://example.org/</span>
      <pre><span rel="author">Example</span></pre>
      <div id="comments"><span rel="author">Visitor</span></div>
      <span rel="author">First Author</span><span rel="author">Second Author</span>
      \(prose)
    </article>
    """
    let result = try parse(article)
    #expect(result.byline == "First Author")
    #expect(result.textContent.contains("Second Author"))
    #expect(try parse(article, head: "<meta name='author' content='Editor'>").byline == "Editor")
  }

  @Test(arguments: ["display:\tnone", " VISIBILITY :\nhidden !important ", "display: NONE; color:red"])
  func `hidden containers tolerate CSS whitespace`(style: String) throws {
    let html = "<article>\(prose)<div style='\(style)'><p>Invisible</p></div>\(prose)</article>"
    #expect(try !parse(html).textContent.contains("Invisible"))
  }

  @Test
  func `hidden subtrees are detached without cleaning their descendants or adjacent content`() throws {
    let doc = try SwiftSoup.parse("""
      <article><aside hidden><div aria-hidden='true'>Private caption</div></aside>
      <p>Visible</p><p style='visibility:hidden'>Hidden</p></article><p hidden>Outside</p>
      """)
    let article = try #require(doc.select("article").first())
    let aside = try #require(article.select("aside").first())
    try VisibilityRules.removeHiddenElements(from: article)
    #expect(try article.text() == "Visible")
    #expect(try aside.text() == "Private caption")
    #expect(try doc.select("body > p[hidden]").text() == "Outside")
  }

  @Test(arguments: ["--display:none", "visibility:hiddenly", "display: no ne"])
  func `unrelated declarations leave the text intact`(style: String) throws {
    let html = "<article>\(prose)<p style='\(style)'>Visible text</p>\(prose)</article>"
    #expect(try parse(html).textContent.contains("Visible text"))
  }

  @Test(arguments: [-1, 0, 1, 5])
  func `candidate limits also apply after mutation`(limit: Int) throws {
    let html = "<article>\(prose)</article>"
    var options = ReadabilityOptions()
    options.topCandidateCount = limit
    for configuration in [ReadabilityOptions(topCandidateCount: limit), options] {
      let result = try parse(html, options: configuration)
      #expect(result.textContent.contains("One complete paragraph"))
    }
  }

  @Test(arguments: ["twitter:site", "dc:publisher", "dc.publisher", "dcterm:publisher", "dcterms.publisher"])
  func `publisher fallbacks support canonical spellings and punctuation`(key: String) throws {
    let head = "<meta name='\(key)' content='Journal'>"
    #expect(try parse("<article>\(prose)</article>", head: head).siteName == "Journal")
  }

  @Test
  func `metadata ignores bare property author and prefers nonempty higher priority values`() throws {
    let head = """
    <meta property='author' content='Noise'><meta name='twitter:site' content='Secondary'>
    <meta property='og:other\tog:site_name' content='Primary'><meta name='og:site_name' content='  '>
    """
    let result = try parse("<article>\(prose)</article>", head: head)
    #expect(result.siteName == "Primary")
    #expect(result.byline == nil)
    #expect(try parse("<article>\(prose)</article>", head: head + "<meta name='author' content='By Ada'>").byline == "Ada")
  }

  @Test(arguments: [
    #"[{"@type":"Product","headline":"Product"},{"@type":"TechArticle","headline":"Selected"}]"#,
    #"{"@graph":[{"@type":"Organization","name":"Company"},{"@type":["Report","NewsArticle"],"headline":"Selected"}]}"#,
    #"{"@graph":[{"@type":"https://schema.org/Article","headline":"Selected"}]}"#,
    #"[{"@type":"WebPage","headline":"Page"},{"@type":"BlogPosting","headline":"Selected"}]"#
  ])
  func `article metadata takes precedence over unrelated JSON objects`(payload: String) throws {
    let head = """
    <meta name="og:title" content="Fallback">
    <script type="application/ld+json">{bad}</script>
    <script type="application/json">{"@type":"NewsArticle","headline":"Not linked data"}</script>
    <script type=" Application/LD+JSON ">\(payload)</script>
    """
    let html = "<article>\(prose)</article>"
    #expect(try parse(html, head: head).title == "Selected")
    #expect(try parse(html, head: head, options: .init(parsesJSONLD: false)).title == "Fallback")
  }

  @Test(arguments: ["<script>noop()</script>", "<div hidden>Hidden</div>", "<i>Visible</i>"])
  func `element limits count nodes before cleanup`(node: String) throws {
    let html = "<article>\(prose)\(String(repeating: node, count: 24))</article>"
    do {
      _ = try parse(html, options: .init(maxElementsToParse: 10))
      Issue.record("Expected to reject the original document")
    } catch let ReadabilityError.tooManyElements(count, limit) {
      #expect(limit == 10)
      #expect(count >= 24)
    }
  }

  @Test
  func `a cancelled task stops before checking the size of the document`() async {
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return try parse(prose, options: .init(maxElementsToParse: 1))
    }
    await #expect(throws: CancellationError.self) { try await task.value }
  }
}
