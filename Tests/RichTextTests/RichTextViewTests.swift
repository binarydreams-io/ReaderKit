// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import RichText
import SwiftUI
import Testing

@MainActor
@Suite("Native rendering")
struct RichTextViewTests {
  private func height(_ blocks: [ArticleBlock], fontSize: CGFloat = 18, typeSize: DynamicTypeSize = .large) throws -> Int {
    let reader = RichTextView(blocks: blocks, style: ReaderStyle(baseFontSize: fontSize))
      .dynamicTypeSize(typeSize)
      .frame(width: 290)
      .fixedSize(horizontal: false, vertical: true)
    let renderer = ImageRenderer(content: reader)
    renderer.scale = 1
    return try #require(renderer.cgImage?.height)
  }

  @Test
  func `type size reaches every level of a nested article`() throws {
    let text = AttributedString("Reading comfortably with native text at different sizes.")
    let paragraph = ArticleBlock.paragraph(text)
    let blocks: [ArticleBlock] = [
      paragraph, .heading(level: 2, text), .blockquote([paragraph]), .list(ordered: true, items: [[paragraph]]),
      .table(ArticleTable(rows: [[text]], hasHeaderRow: true)), .codeBlock(code: "let x = 1", language: "swift")
    ]
    for block in blocks {
      let regular = try height([block])
      #expect(regular > 0)
      #expect(try height([block], fontSize: 32) > regular)
      #if os(iOS)
      #expect(try height([block], typeSize: .accessibility5) > regular)
      #endif
    }
  }

  @Test
  func `changing the reader style updates an existing layout`() throws {
    let paragraph = ArticleBlock.paragraph("A line of text long enough to wrap across several lines in this column.")
    func article(_ size: CGFloat, spacing: CGFloat) -> some View {
      RichTextView(blocks: [paragraph], style: ReaderStyle(baseFontSize: size, lineSpacing: spacing))
        .frame(width: 190)
        .fixedSize(horizontal: false, vertical: true)
    }
    let renderer = ImageRenderer(content: article(14, spacing: 4))
    // A thumbnail should use the same point sizes as a full-scale layout.
    renderer.scale = 0.25
    let small = try #require(renderer.cgImage?.height)
    renderer.content = article(17, spacing: 4)
    let large = try #require(renderer.cgImage?.height)
    #expect(large > small)
    renderer.content = article(17, spacing: 16)
    #expect(try #require(renderer.cgImage?.height) > large)
  }

  @Test
  func `media occupies space inside table cells`() throws {
    let destination = try #require(URL(string: "https://example.org/article"))
    let image = ArticleImage(url: URL(fileURLWithPath: "/sample.jpg"), altText: "Description", caption: "Caption", linkURL: destination)
    let text = ArticleBlock.paragraph(AttributedString("Details"))
    let media: [ArticleBlock] = [
      .image(image), .embed(ArticleEmbed(url: destination, kind: .video(posterURL: nil))),
      .embed(ArticleEmbed(url: destination, kind: .link, title: "Original"))
    ]
    let plain = ArticleTable(cellBlocks: [[[text]]], hasHeaderRow: false)
    let baseline = try height([.table(plain)])
    for block in media {
      let table = ArticleTable(cellBlocks: [[[text, block]]], hasHeaderRow: false)
      #expect(try height([.table(table)]) > baseline)
    }
  }
}
