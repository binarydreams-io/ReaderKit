// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
@testable import RichText
import Testing

@Suite("RichText blocks")
struct RichTextBlockTests {
  private func blocks(_ html: String) throws -> [ArticleBlock] {
    try RichText(html: html, baseURL: URL(string: "https://example.com")).blocks()
  }

  @Test
  func `paragraph becomes a paragraph block`() throws {
    let result = try blocks("<p>Hello world</p>")
    #expect(result == [.paragraph(AttributedString("Hello world"))])
  }

  @Test(arguments: [("h1", 1), ("h2", 2), ("h3", 3), ("h4", 4), ("h5", 5), ("h6", 6)])
  func `heading tag maps to its level`(tag: String, level: Int) throws {
    let result = try blocks("<\(tag)>Title</\(tag)>")
    #expect(result == [.heading(level: level, AttributedString("Title"))])
  }

  @Test
  func `wrapper divs are flattened into their block children in order`() throws {
    let result = try blocks("<div><div><p>One</p><p>Two</p></div></div>")
    #expect(result == [.paragraph(AttributedString("One")), .paragraph(AttributedString("Two"))])
  }

  @Test
  func `loose inline text is wrapped as a paragraph`() throws {
    let result = try blocks("<div>Just text</div>")
    #expect(result == [.paragraph(AttributedString("Just text"))])
  }

  @Test
  func `empty paragraphs are skipped and real content survives`() throws {
    let result = try blocks("<p>   </p><p>Real</p>")
    #expect(result == [.paragraph(AttributedString("Real"))])
  }

  @Test
  func `hr becomes a thematic break`() throws {
    #expect(try blocks("<hr>") == [.thematicBreak])
  }

  @Test(arguments: [("ul", false), ("ol", true)])
  func `list tag maps to its ordered flag`(tag: String, ordered: Bool) throws {
    let result = try blocks("<\(tag)><li>One</li><li>Two</li></\(tag)>")
    guard case let .list(isOrdered, items) = result.first else { Issue.record("not a list")
      return
    }
    #expect(isOrdered == ordered)
    #expect(items.count == 2)
    let firstItem = try #require(items.first)
    #expect(firstItem == [.paragraph(AttributedString("One"))])
  }

  @Test
  func `bare list content retains links and the order of real items`() throws {
    let source = """
      <ul><i><a href="/reference">Source</a></i> below
      <li>One</li> <!-- separator --> <li>Two</li>
      <img src="/chart.jpg"><li>Three</li>End</ul>
      """
    let result = try blocks(source)
    try #require(result.count == 5)
    guard case let .paragraph(intro) = result[0], case let .image(image) = result[2] else {
      Issue.record("Expected an introduction and a chart between list groups")
      return
    }
    #expect(String(intro.characters) == "Source below")
    #expect(intro.runs.first?.link?.absoluteString == "https://example.com/reference")
    #expect(result[1] == .list(ordered: false, items: [[.paragraph("One")], [.paragraph("Two")]]))
    #expect(image.url.absoluteString == "https://example.com/chart.jpg")
    #expect(result[3] == .list(ordered: false, items: [[.paragraph("Three")]]))
    #expect(result[4] == .paragraph("End"))
  }

  @Test
  func `nested list is preserved inside its parent item`() throws {
    let result = try blocks("<ul><li>Outer<ul><li>Inner</li></ul></li></ul>")
    guard case let .list(_, items) = result.first else { Issue.record("no list")
      return
    }
    let firstItem = try #require(items.first)
    let hasNestedList = firstItem.contains {
      if case .list = $0 {
        true
      } else {
        false
      }
    }
    #expect(hasNestedList)
  }

  @Test
  func `blockquote wraps its child blocks`() throws {
    let result = try blocks("<blockquote><p>Quoted</p></blockquote>")
    #expect(result == [.blockquote([.paragraph(AttributedString("Quoted"))])])
  }

  @Test
  func `blockquote with only text wraps it as a paragraph`() throws {
    let result = try blocks("<blockquote>Bare quote</blockquote>")
    #expect(result == [.blockquote([.paragraph(AttributedString("Bare quote"))])])
  }

  @Test
  func `pre becomes a code block preserving text`() throws {
    let result = try blocks("<pre><code>let x = 1\nlet y = 2</code></pre>")
    guard case let .codeBlock(code, _) = result.first else { Issue.record("not code")
      return
    }
    #expect(code == "let x = 1\nlet y = 2")
  }

  @Test
  func `img becomes an image block with absolute url`() throws {
    let result = try blocks(#"<img src="https://example.com/a.png" alt="Alt">"#)
    guard case let .image(image) = result.first else { Issue.record("not an image")
      return
    }
    #expect(image.url.absoluteString == "https://example.com/a.png")
    #expect(image.altText == "Alt")
  }

  @Test
  func `relative img src resolves against the base url`() throws {
    let result = try blocks(#"<img src="/a.png">"#)
    guard case let .image(image) = result.first else { Issue.record("not an image")
      return
    }
    #expect(image.url.absoluteString == "https://example.com/a.png")
  }

  @Test
  func `figure yields an image with its figcaption`() throws {
    let result = try blocks("""
    <figure><img src="https://example.com/b.png"><figcaption>A caption</figcaption></figure>
    """)
    guard case let .image(image) = result.first else { Issue.record("not an image")
      return
    }
    #expect(image.url.absoluteString == "https://example.com/b.png")
    #expect(image.caption == "A caption")
  }

  @Test
  func `img without a resolvable src is dropped`() throws {
    let result = try blocks(#"<img alt="no src">"#)
    #expect(result.isEmpty)
  }

  @Test
  func `picture yields an image block from its inner img`() throws {
    let result = try blocks(#"""
    <picture><source srcset="https://example.com/p.webp"><img src="https://example.com/p.jpg" alt="Pic"></picture>
    """#)
    guard case let .image(image) = result.first else { Issue.record("not an image")
      return
    }
    #expect(image.url.absoluteString == "https://example.com/p.jpg")
    #expect(image.altText == "Pic")
  }

  @Test
  func `picture nested in a div still yields an image block`() throws {
    let result = try blocks(#"<div><picture><img src="https://example.com/q.png"></picture></div>"#)
    let hasImage = result.contains {
      if case .image = $0 {
        true
      } else {
        false
      }
    }
    #expect(hasImage)
  }

  @Test
  func `table yields rows and cells`() throws {
    let result = try blocks("""
    <table><thead><tr><th>H1</th><th>H2</th></tr></thead>
    <tbody><tr><td>a</td><td>b</td></tr></tbody></table>
    """)
    guard case let .table(table) = result.first else { Issue.record("not a table")
      return
    }
    #expect(table.hasHeaderRow == true)
    #expect(table.rows.count == 2)
    #expect(table.rows[0].map { String($0.characters) } == ["H1", "H2"])
    #expect(table.rows[1].map { String($0.characters) } == ["a", "b"])
  }

  @Test
  func `table without th has no header row`() throws {
    let result = try blocks("<table><tr><td>x</td></tr></table>")
    guard case let .table(table) = result.first else { Issue.record("not a table")
      return
    }
    #expect(table.hasHeaderRow == false)
    #expect(table.rows.count == 1)
  }
}

@Suite("Mixed Content")
struct MixedContentTests {
  private let url = URL(string: "https://example.org/news/1")!

  private func images(in blocks: [ArticleBlock]) -> [String] {
    blocks.compactMap {
      if case let .image(image) = $0 {
        return image.url.absoluteString
      }
      return nil
    }
  }

  @Test
  func `two images in one figure keep their order`() throws {
    let html = "<figure><img src='a.jpg'><img src='b.jpg'><figcaption>Both</figcaption></figure>"
    let blocks = try RichText(html: html, baseURL: url).blocks()
    #expect(images(in: blocks) == ["https://example.org/news/a.jpg", "https://example.org/news/b.jpg"])
  }

  @Test
  func `text and inline siblings form one styled paragraph`() throws {
    let html = "Hello <strong>world</strong> <a href='/out'>link</a>!"
    let blocks = try RichText(html: html, baseURL: url).blocks()
    try #require(blocks.count == 1)
    guard case let .paragraph(value) = blocks.first else {
      Issue.record("Expected a text paragraph")
      return
    }
    #expect(String(value.characters) == "Hello world link!")
    #expect(value.runs.contains { $0.link?.absoluteString == "https://example.org/out" })
    #expect(value.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
  }

  @Test
  func `a table caption keeps formatting and media before the rows`() throws {
    let source = """
      <table><caption><em>Figure 1</em><img src="diagram.jpg"></caption>
      <tr><th>Title</th></tr><tr><td>Value</td></tr></table>
      """
    let blocks = try RichText(html: source, baseURL: url).blocks()
    try #require(blocks.count == 3)
    guard case let .paragraph(caption) = blocks[0], case let .table(table) = blocks[2] else {
      Issue.record("Expected a caption followed by a diagram and its table")
      return
    }
    #expect(String(caption.characters) == "Figure 1")
    #expect(caption.inlinePresentationIntent == .emphasized)
    #expect(images(in: blocks) == ["https://example.org/news/diagram.jpg"])
    #expect(table.rows == [["Title"], ["Value"]])
  }

  @Test
  func `nested table does not duplicate its row`() throws {
    let html = "<table><tr><td>O<table><tr><td>I</td></tr></table></td></tr></table>"
    let blocks = try RichText(html: html, baseURL: url).blocks()
    guard case let .table(table) = blocks.first else {
      Issue.record("Expected a table")
      return
    }
    #expect(table.rows == [["O\nI"]])
  }

  @Test
  func `table media stays in the corresponding cell`() throws {
    let source = "<table><tr><td>A</td><td><img src='hero.jpg' alt='Cover'></td></tr></table>"
    guard case let .table(table) = try RichText(html: source, baseURL: url).blocks().first else {
      Issue.record("Expected a table")
      return
    }
    #expect(table.rows == [["A", "Cover"]])
    #expect(images(in: table.cellBlocks[0][1]) == ["https://example.org/news/hero.jpg"])
  }

  @Test
  func `pre preserves the first indentation`() throws {
    let blocks = try RichText(html: "<pre><code>    a\n    b\n</code></pre>", baseURL: url).blocks()
    guard case let .codeBlock(code, _) = blocks.first else {
      Issue.record("Expected a code block")
      return
    }
    #expect(code.hasPrefix("    a\n    b"))
  }

  @Test
  func `nested wrapper cannot discard visible siblings`() throws {
    let html = "<p>Before</p><div id='readability-page-1'><p>Inside</p></div><p>After</p>"
    let blocks = try RichText(html: html, baseURL: url).blocks()
    #expect(blocks.count == 3)
  }

  @Test
  func `inline media preserves text order and formatting around it`() throws {
    let source = """
    <p><b>Before<img src="p.jpg">After</b><iframe src="/post"></iframe>Last</p>
    """
    let blocks = try RichText(html: source, baseURL: url).blocks()
    try #require(blocks.count == 5)
    guard case let .paragraph(before) = blocks[0], case let .image(image) = blocks[1],
          case let .paragraph(after) = blocks[2], case let .embed(video) = blocks[3]
    else {
      Issue.record("Expected alternating paragraphs and media")
      return
    }
    #expect(String(before.characters) == "Before")
    #expect(image.url.absoluteString == "https://example.org/news/p.jpg")
    #expect(String(after.characters) == "After")
    #expect(after.inlinePresentationIntent == .stronglyEmphasized)
    #expect(video.url.absoluteString == "https://example.org/post")
    #expect(blocks[4] == .paragraph("Last"))
  }

  @Test
  func `a linked picture stays between the quoted paragraphs`() throws {
    let source = "<blockquote>One<a href='/full'><picture><img src='p.jpg'></picture></a>Two</blockquote>"
    let blocks = try RichText(html: source, baseURL: url).blocks()
    guard case let .blockquote(quote) = blocks.first else {
      Issue.record("Expected a quotation")
      return
    }
    #expect(images(in: quote) == ["https://example.org/news/p.jpg"])
    try #require(quote.count == 3)
    if case let .image(image) = quote[1] {
      #expect(image.linkURL?.absoluteString == "https://example.org/full")
    }
    #expect(quote.first == .paragraph("One"))
    #expect(quote.last == .paragraph("Two"))
  }

  @Test
  func `a list keeps the link before a nested list`() throws {
    let source = "<ol><li><a href='more'>First</a> item<ul><li>Second</li></ul></li></ol>"
    let blocks = try RichText(html: source, baseURL: url).blocks()
    guard case let .list(true, items) = blocks.first, case let .paragraph(line) = items.first?.first else {
      Issue.record("Expected an ordered list")
      return
    }
    #expect(items[0].count == 2)
    #expect(String(line.characters) == "First item")
    #expect(line.runs.first?.link?.absoluteString == "https://example.org/news/more")
  }

  @Test
  func `empty rows do not prevent header detection`() throws {
    let source = "<table><thead><tr></tr><tr><th>Title</th></tr></thead><tr><td>Row</td></tr></table>"
    let blocks = try RichText(html: source).blocks()
    guard case let .table(table) = blocks.first else {
      Issue.record("Expected a table")
      return
    }
    #expect(table.hasHeaderRow)
    #expect(table.rows == [["Title"], ["Row"]])
  }

  @Test
  func `preformatted code retains tabs line breaks and language`() throws {
    let html = "<pre><code class='highlight language-swift'>\tlet value = 5<br>    print(value)\n</code></pre>"
    #expect(try RichText(html: html).blocks() == [.codeBlock(code: "\tlet value = 5\n    print(value)\n", language: "swift")])
  }

  @Test(arguments: [
    "<img srcset='small.jpg, large.jpg 2x'>",
    "<img srcset='small.jpg 320w, large.jpg 640w'>",
    "<picture><source srcset='small.jpg 1x'><img></picture>"
  ])
  func `use a source set when the image has no source`(markup: String) throws {
    #expect(try images(in: RichText(html: markup, baseURL: url).blocks()) == ["https://example.org/news/small.jpg"])
  }

  @Test
  func `article whitespace collapses across elements but preserves nonbreaking spaces`() throws {
    let html = "<p>A  <em> B </em>  3&nbsp;kg<br>  End </p>"
    guard case let .paragraph(text) = try RichText(html: html).blocks().first else {
      Issue.record("Expected a paragraph")
      return
    }
    #expect(String(text.characters) == "A B 3\u{a0}kg\nEnd")
  }

  @Test(arguments: ["s", "del"])
  func `deleted text keeps emphasis and the link`(tag: String) throws {
    let html = "<\(tag)><a href='/new'><em>changed</em></a></\(tag)>"
    guard case let .paragraph(text) = try RichText(html: html, baseURL: url).blocks().first else {
      Issue.record("Expected deleted text")
      return
    }
    #expect(text.inlinePresentationIntent == [.emphasized, .strikethrough])
    #expect(text.link?.absoluteString == "https://example.org/new")
  }

  @Test
  func `a leading or styled caption keeps its position and formatting`() throws {
    let source = """
      <figure><figcaption>Before</figcaption><img src="first.jpg"></figure>
      <figure><img src="second.jpg"><figcaption><em>After</em></figcaption></figure>
      """
    let blocks = try RichText(html: source, baseURL: url).blocks()
    try #require(blocks.count == 4)
    guard case let .paragraph(before) = blocks[0], case .image = blocks[1],
          case .image = blocks[2], case let .paragraph(after) = blocks[3]
    else {
      Issue.record("Expected leading and trailing captions in source order")
      return
    }
    #expect(String(before.characters) == "Before")
    #expect(after.inlinePresentationIntent?.contains(.emphasized) == true)
  }

  @Test
  func `script links keep their contents without attaching a destination`() throws {
    let html = "<a href='JavaScript:void(0)'>Label<img src='image.jpg'></a>"
    let blocks = try RichText(html: html, baseURL: url).blocks()
    try #require(blocks.count == 2)
    guard case let .paragraph(text) = blocks[0], case let .image(image) = blocks[1] else {
      Issue.record("Expected text and image")
      return
    }
    #expect(String(text.characters) == "Label")
    #expect(text.link == nil)
    #expect(image.linkURL == nil)
  }

  @Test
  func `a cancelled task can skip HTML parsing`() async {
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      _ = try RichText(html: "<p>Example</p>")
    }
    await #expect(throws: CancellationError.self) { try await task.value }
  }
}
