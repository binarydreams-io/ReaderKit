// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Removes `mksite` lead publication metadata that leaks into article content.
///
/// The mksite template renders a leading metadata line that may include:
/// - `<b title="Publication"><time>` — original publication date
/// - `<b title="Last edit"><time>` — last-edit date
/// - separator text (` — `) between dates
/// - bracketed `<em>` labels such as `[Photo]`, `[Article]`
/// - `<a href="/tags/...">` taxonomy links
/// - `<note-box>` wrappers with skip links
///
/// This rule removes the entire metadata line, regardless of which combination
/// of these elements is present, so the article starts with body content.
///
/// SiteRule Metadata:
/// - Scope: `mksite`-generated pages with a leading publication badge
/// - Phase: `unwanted` cleanup
/// - Trigger: `meta[name=generator*='mksite']` plus leading direct children shaped like
///   `b[title=Publication] > time`, optionally followed by `/tags/...` links
/// - Evidence: `CLI/.staging/maurycyz`, `CLI/.staging/maurycyz-2`
/// - Risk if misplaced: legitimate lead metadata could be removed on unrelated generators
enum MksiteLeadingPublicationRule: ArticleCleanerSiteRule {
  static let id = "mksite-leading-publication"
  static let hosts: [String]? = ["maurycyz.com"]

  static func clean(_ articleContent: Element) throws {
    let childNodes = articleContent.getChildNodes()
    guard let publicationIndex = leadingPublicationNodeIndex(in: childNodes),
          let publication = childNodes[publicationIndex] as? Element,
          try isLeadingPublicationElement(publication)
    else {
      return
    }

    var cursor = publicationIndex + 1
    var sawTagLink = false
    while cursor < childNodes.count {
      let node = childNodes[cursor]
      if let element = node as? Element, try isLeadingTagLink(element) {
        sawTagLink = true
      } else if try !isPublicationMetadata(node, afterTag: sawTagLink) {
        break
      }
      cursor += 1
    }

    if sawTagLink {
      guard let next = nextSignificantElement(in: childNodes, from: cursor),
            try isLeadMediaElement(next) else { return }
    }
    for node in childNodes[publicationIndex ..< cursor].reversed() where node.parent() != nil {
      try node.remove()
    }
  }

  private static func isPublicationMetadata(_ node: Node, afterTag: Bool) throws -> Bool {
    if let text = node as? TextNode {
      return isIgnorableSeparatorText(text.getWholeText())
    }
    if node is Comment {
      return true
    }
    guard let element = node as? Element else { return false }
    if !afterTag, try isLeadingBracketedLabel(element) {
      return true
    }
    return try isLeadingDateElement(element) || isIgnorableMetadataWrapper(element) || isIgnorableEmptyParagraph(element)
  }

  static func matchesLayout(in document: Document) -> Bool {
    guard let generators = try? document.select("meta[name=generator]"), !generators.isEmpty() else { return true }
    return generators.contains { ((try? $0.attr("content")) ?? "").lowercased().contains("mksite") }
  }

  private static func leadingPublicationNodeIndex(in nodes: [Node]) -> Int? {
    guard let firstIndex = nextSignificantNodeIndex(in: nodes, from: 0) else {
      return nil
    }

    if let dateEl = nodes[firstIndex] as? Element,
       (try? isLeadingDateElement(dateEl)) == true
    {
      return firstIndex
    }

    guard let heading = nodes[firstIndex] as? Element,
          isHeadingElement(heading),
          let secondIndex = nextSignificantNodeIndex(in: nodes, from: firstIndex + 1),
          let dateEl = nodes[secondIndex] as? Element,
          (try? isLeadingDateElement(dateEl)) == true
    else {
      return nil
    }

    return secondIndex
  }

  private static func nextSignificantNodeIndex(in nodes: [Node], from startIndex: Int) -> Int? {
    guard startIndex < nodes.count else { return nil }

    for index in startIndex ..< nodes.count {
      let node = nodes[index]

      if let textNode = node as? TextNode {
        let text = textNode.getWholeText().trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
          continue
        }
        return index
      }

      if node.nodeName() == "#comment" {
        continue
      }

      return index
    }

    return nil
  }

  private static func nextSignificantElement(in nodes: [Node], from startIndex: Int) -> Element? {
    guard startIndex < nodes.count else { return nil }

    for index in startIndex ..< nodes.count {
      let node = nodes[index]

      if let textNode = node as? TextNode {
        let text = textNode.getWholeText()
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          continue
        }
        return nil
      }

      if node.nodeName() == "#comment" {
        continue
      }

      return node as? Element
    }

    return nil
  }

  private static func isLeadingPublicationElement(_ element: Element) throws -> Bool {
    guard element.tagName().lowercased() == "b" else { return false }
    let title = ((try? element.attr("title")) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    guard title.caseInsensitiveCompare("Publication") == .orderedSame else { return false }
    return (try? element.select("time").isEmpty()) == false
  }

  private static func isHeadingElement(_ element: Element) -> Bool {
    ["h1", "h2", "h3", "h4", "h5", "h6"].contains(element.tagName().lowercased())
  }

  private static func isLeadingTagLink(_ element: Element) throws -> Bool {
    guard element.tagName().lowercased() == "a" else { return false }
    let href = ((try? element.attr("href")) ?? "").lowercased()
    return href.contains("/tags/")
  }

  private static func isLeadingBracketedLabel(_ element: Element) throws -> Bool {
    guard element.tagName().lowercased() == "em" else { return false }
    let text = (try? element.text())?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return text.hasPrefix("[") && text.hasSuffix("]")
  }

  private static func isLeadingDateElement(_ element: Element) throws -> Bool {
    guard element.tagName().lowercased() == "b" else { return false }
    let title = ((try? element.attr("title")) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let recognized = ["Publication", "Last edit"]
    guard recognized.contains(where: { title.caseInsensitiveCompare($0) == .orderedSame }) else {
      return false
    }
    return (try? element.select("time").isEmpty()) == false
  }

  /// Matches wrappers like `<note-box>` that contain only a skip/action link
  /// and are part of the lead metadata line.
  private static func isIgnorableMetadataWrapper(_ element: Element) throws -> Bool {
    let tag = element.tagName().lowercased()
    guard tag == "note-box" else { return false }
    let links = try element.select("a")
    guard !links.isEmpty() else { return false }
    let text = (try? element.text())?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let linkText = links.array().compactMap { try? $0.text() }
      .joined(separator: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return text == linkText || text.isEmpty
  }

  private static func isIgnorableEmptyParagraph(_ element: Element) throws -> Bool {
    guard element.tagName().lowercased() == "p" else { return false }
    let text = ((try? DOMHelpers.getInnerText(element)) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.isEmpty else { return false }
    return (try? element.select("img, picture, figure, video, iframe, object, embed").isEmpty()) != false
  }

  private static func isLeadMediaElement(_ element: Element) throws -> Bool {
    let tagName = element.tagName().lowercased()
    if ["img", "figure", "picture"].contains(tagName) {
      return true
    }

    if tagName == "center" {
      return (try? element.select("a, img").isEmpty()) == false
    }

    return false
  }

  private static func isIgnorableSeparatorText(_ text: String) -> Bool {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return true }
    return trimmed.range(of: #"^[()\[\],:;|/\-–—]+$"#, options: .regularExpression) != nil
  }
}
