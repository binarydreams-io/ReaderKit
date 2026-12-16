// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
@testable import ReaderKit
import Testing

@Suite("Readability.extractContent → RichText.blocks")
struct ExtractToBlocksTests {
  @Test
  func `extractContent preserves a content image through the block pipeline`() throws {
    let html = """
    <html><head><title>My Post — Example</title></head><body>
      <article>
        <h1>My Post</h1>
        <p>First paragraph with enough words to be considered real article content here.</p>
        <figure><img src="https://example.com/photo.jpg" alt="A photo"><figcaption>Cap</figcaption></figure>
        <p>Second paragraph with additional words so the extractor keeps this block intact.</p>
      </article>
    </body></html>
    """
    let url = URL(string: "https://example.com/post")
    let readable = try Readability(html: html, baseURL: url).extractContent()
    let renderBlocks = try RichText(content: readable.content, baseURL: url).blocks()
    let hasImage = renderBlocks.contains {
      if case .image = $0 {
        true
      } else {
        false
      }
    }
    #expect(hasImage, "expected an .image block via extractContent path; got \(renderBlocks)")
  }
}

@Suite("Article Handoff")
struct ArticleHandoffTests {
  private let url = URL(string: "https://example.org/news/1")!
  private let prose = "<p>" + String(
    repeating: "One complete paragraph of useful article body with some necessary context and explanation. ",
    count: 7
  ) + "</p>"

  private func images(in blocks: [ArticleBlock]) -> [String] {
    blocks.compactMap {
      if case let .image(image) = $0 {
        return image.url.absoluteString
      }
      return nil
    }
  }

  @Test
  func `a paragraph image survives direct DOM conversion`() throws {
    let html = "<article>\(prose)<p><img src='p.jpg'></p>\(prose)</article>"
    let readable = try Readability(html: html, baseURL: url).extractContent()
    let blocks = try RichText(content: readable.content, baseURL: url).blocks()
    #expect(images(in: blocks) == ["https://example.org/news/p.jpg"])
  }

  @Test(arguments: [
    ("https://WWW.YOUTUBE.COM/embed/example", true),
    ("https://youtube.com.example.org/embed/example", false),
    ("https://example.org/?url=//youtube.com", false),
    ("https://player.vimeo.com/video/1", true),
    ("https://example.org/frame", false)
  ])
  func `video host decisions use the source URL in both products`(src: String, allowed: Bool) throws {
    let frame = "<iframe src='\(src)' title='https://youtube.com/embed/other'></iframe>"
    let html = "<article>\(prose)\(frame)</article>"
    let result = try Readability(html: html, baseURL: url).parse()
    #expect(result.content.contains("<iframe") == allowed)
    guard case let .embed(embed) = try RichText(html: frame, baseURL: url).blocks().first else {
      Issue.record("Expected a standalone embed")
      return
    }
    #expect((embed.kind != .link) == allowed)
    #expect(embed.url.absoluteString == src)
  }

  @Test
  func `a video skips missing sources`() throws {
    let html = "<video><source type='video/ogg'><source src='clip.mp4'></video>"
    let blocks = try RichText(html: html, baseURL: url).blocks()
    guard case let .embed(embed) = blocks.first else {
      Issue.record("Expected the second source")
      return
    }
    #expect(embed.url.absoluteString == "https://example.org/news/clip.mp4")
  }

  @Test
  func `responsive candidates survive both extraction paths including data URLs`() throws {
    let srcset = "small.jpg, data:image/png;base64,AAAA 1.5x, large.jpg 2x"
    let html = "<base href='/gallery/'><article>\(prose)<figure><img srcset='\(srcset)'></figure></article>"
    let result = try Readability(html: html, baseURL: url).parse()
    #expect(result.content.contains("https://example.org/gallery/small.jpg, data:image/png;base64,AAAA 1.5x, https://example.org/gallery/large.jpg 2x"))
    let dom = try Readability(html: html, baseURL: url).extractContent()
    for renderer in [try RichText(html: result.content, baseURL: url), RichText(content: dom.content, baseURL: url)] {
      #expect(try images(in: renderer.blocks()) == ["https://example.org/gallery/small.jpg"])
    }
  }

  @Test(arguments: [
    ("<p><video src='clip.mp4'></video></p>", "https://example.org/news/clip.mp4"),
    ("<div><video><source src='inside.mp4'></video></div>", "https://example.org/news/inside.mp4"),
    ("<object><param name='movie' value='https://www.youtube.com/embed/demo'></object>", "https://www.youtube.com/embed/demo"),
    ("<object><embed src='https://player.vimeo.com/video/1'></object>", "https://player.vimeo.com/video/1")
  ])
  func `media containers keep the same video in all three paths`(markup: String, expected: String) throws {
    let html = "<article>\(prose)\(markup)\(prose)</article>"
    let article = try Readability(html: html, baseURL: url).parse()
    let dom = try Readability(html: html, baseURL: url).extractContent()
    for renderer in [
      try RichText(html: html, baseURL: url),
      try RichText(html: article.content, baseURL: url),
      RichText(content: dom.content, baseURL: url)
    ] {
      let videos = try renderer.blocks().compactMap { block -> String? in
        guard case let .embed(embed) = block, case .video = embed.kind else { return nil }
        return embed.url.absoluteString
      }
      #expect(videos == [expected])
    }
  }

  @Test
  func `a supported fallback never approves an unrelated object URL`() throws {
    let html = """
      <article>\(prose)
        <object data='https://example.org/ad'></object>
        <embed src='https://example.org/ad'>
        <object data='https://example.org/other'>
          <param name='movie' value='https://player.vimeo.com/video/1'>
        </object>
      </article>
      """
    let result = try Readability(html: html, baseURL: url).parse()
    #expect(!result.content.contains("example.org/ad"))
    #expect(!result.content.contains("example.org/other"))
    #expect(result.content.contains("player.vimeo.com/video/1"))
  }

  @Test
  func `a picture source can supply the only image in an article paragraph`() throws {
    let html = "<article>\(prose)<p><picture><source srcset='photo.jpg 1x'></picture></p>\(prose)</article>"
    let dom = try Readability(html: html, baseURL: url).extractContent()
    let blocks = try RichText(content: dom.content, baseURL: url).blocks()
    #expect(images(in: blocks) == ["https://example.org/news/photo.jpg"])
  }
}
