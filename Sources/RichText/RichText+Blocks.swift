// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
import ReaderKitMedia
import SwiftSoup

extension RichText {
  /// One buffer per paragraph/heading, shared by every nested inline element.
  /// A block or an image flushes the buffer without losing the enclosing style.
  func parseBlocks(in element: Element, attributes: AttributeContainer = .init(), heading: Int? = nil) throws -> [ArticleBlock] {
    try parseNodes(element.getChildNodes()[...], attributes: attributes, heading: heading)
  }

  private func parseNodes(_ nodes: ArraySlice<Node>, attributes: AttributeContainer, heading: Int? = nil) throws -> [ArticleBlock] {
    var blocks: [ArticleBlock] = []
    var text = InlineText()

    func visit(_ node: Node, style: AttributeContainer) throws {
      try Task.checkCancellation()
      if let leaf = node as? TextNode {
        text.append(leaf.getWholeText(), attributes: style)
        return
      }
      guard let child = node as? Element else { return }
      let tag = child.tagName().lowercased()
      switch tag {
      case "br":
        text.lineBreak()
      case "script", "style", "template", "source":
        break
      case "p", "h1", "h2", "h3", "h4", "h5", "h6", "div", "section", "article", "main",
           "header", "footer", "aside", "figcaption", "address", "dl", "dt", "dd", "details", "summary":
        text.flush(into: &blocks, heading: heading)
        let level = tag.count == 2 && tag.first == "h" ? Int(tag.dropFirst()) : nil
        try blocks.append(contentsOf: parseBlocks(in: child, attributes: style, heading: level))
      default:
        if let content = try standaloneBlocks(child, tag: tag, attributes: style) {
          guard !content.isEmpty else { return }
          text.flush(into: &blocks, heading: heading)
          blocks.append(contentsOf: content)
          return
        }
        let inherited = try inlineAttributes(for: child, inheriting: style)
        for descendant in child.getChildNodes() {
          try visit(descendant, style: inherited)
        }
      }
    }

    for node in nodes {
      try visit(node, style: attributes)
    }
    text.flush(into: &blocks, heading: heading)
    return blocks
  }

  /// A nil result means the element is inline. An empty array means a
  /// recognized block has no usable content, such as an image without a URL.
  private func standaloneBlocks(_ element: Element, tag: String, attributes: AttributeContainer) throws -> [ArticleBlock]? {
    let block: ArticleBlock?
    switch tag {
    case "figure": return try figureBlocks(element, attributes: attributes)
    case "table": return try tableBlocks(element, attributes: attributes)
    case "ul", "ol": return try listBlocks(element, ordered: tag == "ol", attributes: attributes)
    case "hr": block = .thematicBreak
    case "pre": block = try codeBlock(in: element)
    case "img", "picture": block = try imageBlock(element, link: attributes.link)
    case "iframe", "video", "object", "embed": block = try embedBlock(from: element)
    case "blockquote":
      let quote = try parseBlocks(in: element, attributes: attributes)
      block = quote.isEmpty ? nil : .blockquote(quote)
    default: return nil
    }
    return block.map { [$0] } ?? []
  }

  /// Legacy HTML can put paragraphs and inline content directly inside a list.
  /// Only actual items receive markers. Whitespace between items keeps them together.
  private func listBlocks(_ list: Element, ordered: Bool, attributes: AttributeContainer) throws -> [ArticleBlock] {
    let nodes = list.getChildNodes()
    var start = nodes.startIndex
    var items: [[ArticleBlock]] = []
    var result: [ArticleBlock] = []
    func flushItems() {
      guard !items.isEmpty else { return }
      result.append(.list(ordered: ordered, items: items))
      items = []
    }
    func appendInterveningContent(until end: Int) throws {
      guard start < end else { return }
      let content = try parseNodes(nodes[start ..< end], attributes: attributes)
      if !content.isEmpty {
        flushItems()
        result.append(contentsOf: content)
      }
    }

    for (index, node) in nodes.enumerated() {
      guard let item = node as? Element, item.tagName() == "li" else { continue }
      try appendInterveningContent(until: index)
      let content = try parseBlocks(in: item, attributes: attributes)
      if !content.isEmpty {
        items.append(content)
      }
      start = index + 1
    }
    try appendInterveningContent(until: nodes.endIndex)
    flushItems()
    return result
  }

  private func figureBlocks(_ figure: Element, attributes: AttributeContainer) throws -> [ArticleBlock] {
    let blocks = try parseBlocks(in: figure, attributes: attributes)
    // A folded caption appears below its image. Preserve reading order
    // and inline attributes in all other cases, including galleries.
    guard blocks.count == 2, case let .image(image) = blocks[0], case let .paragraph(text) = blocks[1],
          let caption = figure.children().first(where: { $0.tagName().lowercased() == "figcaption" }),
          text.runs.allSatisfy({ $0.link == nil && $0.inlinePresentationIntent == nil }),
          try caption.text() == String(text.characters) else { return blocks }
    return [.image(ArticleImage(url: image.url, altText: image.altText, caption: String(text.characters), linkURL: image.linkURL))]
  }

  private func imageBlock(_ element: Element, link: URL?) throws -> ArticleBlock? {
    let picture = element.tagName().lowercased() == "picture"
    let img = try picture ? element.select("img").first() : element
    var source: URL?
    if let img {
      source = try url(for: "src", in: img) ?? responsiveImage(in: img)
    }
    if source == nil, picture {
      for child in element.children() where child.tagName().lowercased() == "source" {
        source = try responsiveImage(in: child)
        if source != nil {
          break
        }
      }
    }
    guard let source else { return nil }
    let alt = try img?.attr("alt").trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return .image(ArticleImage(url: source, altText: alt.isEmpty ? nil : alt, linkURL: link))
  }

  private func responsiveImage(in element: Element) throws -> URL? {
    for source in try ImageSource.candidates(in: element.attr("srcset")) {
      if let url = resolve(String(source.url), in: element) {
        return url
      }
    }
    return nil
  }

  private func tableBlocks(_ table: Element, attributes: AttributeContainer) throws -> [ArticleBlock] {
    var blocks: [ArticleBlock] = []
    var position = 0
    var rows: [[[ArticleBlock]]] = []
    var hasHeader = false
    for child in table.children() {
      let tag = child.tagName().lowercased()
      if tag == "caption" {
        try blocks.append(contentsOf: parseBlocks(in: child, attributes: attributes))
        continue
      }
      let section = ["thead", "tbody", "tfoot"].contains(tag) ? child.children().array() : [child]
      for row in section where row.tagName().lowercased() == "tr" {
        let cells = row.children().filter { ["td", "th"].contains($0.tagName().lowercased()) }
        guard !cells.isEmpty else { continue }
        if rows.isEmpty {
          position = blocks.count
          hasHeader = cells.allSatisfy { $0.tagName().lowercased() == "th" }
        }
        try rows.append(cells.map { try parseBlocks(in: $0, attributes: attributes) })
      }
    }
    if !rows.isEmpty {
      blocks.insert(.table(ArticleTable(cellBlocks: rows, hasHeaderRow: hasHeader)), at: position)
    }
    return blocks
  }
}
