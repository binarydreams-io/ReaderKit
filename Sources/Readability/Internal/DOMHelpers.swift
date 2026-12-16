// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Helper functions for DOM manipulation
enum DOMHelpers {
  /// Get inner text of an element (similar to textContent in JS)
  static func getInnerText(_ element: Element, normalizeSpaces: Bool = true) throws -> String {
    let text = try element.text()
    if normalizeSpaces {
      return text.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }
    return text
  }

  static func rawText(in element: Element) -> String {
    func collect(from node: Node, into output: inout String) {
      if let textNode = node as? TextNode {
        output.append(textNode.getWholeText())
        return
      }
      if let childElement = node as? Element {
        for child in childElement.getChildNodes() {
          collect(from: child, into: &output)
        }
      }
    }

    var raw = ""
    for node in element.getChildNodes() {
      collect(from: node, into: &raw)
    }
    return raw
  }

  /// Determine if a node should be considered for content extraction
  static func isProbablyVisible(_ element: Element) -> Bool {
    VisibilityRules.isProbablyVisibleForScoring(element)
  }

  /// Get the class name and id as a single string for pattern matching
  static func getClassAndId(_ element: Element) -> String {
    let className = (try? element.className()) ?? ""
    let id = element.id()
    return "\(className) \(id)".lowercased()
  }

  static func isAnonymousDiv(_ element: Element) -> Bool {
    element.tagName() == "div" && (element.getAttributes()?.size() ?? 0) == 0
  }

  static func hasContainerIdentity(_ element: Element) -> Bool {
    if !element.id().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return true
    }
    let className = ((try? element.className()) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return !className.isEmpty
  }

  static func isShareControl(_ identity: String) -> Bool {
    identity.contains("share") && identity.firstMatch(of: /(^|[\s_-])(share|sharedaddy)([\s_-]|$)/) != nil
  }

  /// Use the same attributes when deciding whether to keep an image during
  /// preprocessing and when promoting its lazy sources after extraction.
  static func lazyImageSources(in element: Element) -> (src: String?, srcset: String?) {
    var src: String?
    var srcset: String?
    guard let attributes = element.getAttributes() else { return (nil, nil) }
    for attribute in attributes {
      let key = attribute.getKey().lowercased()
      guard !["src", "srcset", "alt", "class", "id", "style", "title"].contains(key) else { continue }
      let value = attribute.getValue().trimmingCharacters(in: .whitespacesAndNewlines)
      guard !value.isEmpty, value != "null" else { continue }
      if key == "data-srcset" || value.firstMatch(of: /\.(?:jpe?g|png|webp)\S*\s+\d/.ignoresCase()) != nil {
        srcset = srcset ?? value
      } else if key == "data-src" || value.wholeMatch(of: /\S+\.(?:jpe?g|png|webp)\S*/.ignoresCase()) != nil {
        src = src ?? value
      }
    }
    return (src, srcset)
  }

  static let articleMediaSelector = "figure, picture, img, video, audio, iframe, object, embed"

  static func containsArticleMedia(_ element: Element) -> Bool {
    (try? element.select(articleMediaSelector).isEmpty()) == false
  }

  static func hasStructuredFootnotes(_ element: Element, identity: String, dataType: String) -> Bool {
    guard identity.contains("footnote") || dataType.contains("footnote") else { return false }
    return (try? element.select("li[id^=fn], a[href^='#fnref']").isEmpty()) == false
  }

  /// Change an element's tag name, preserving attributes and child order.
  /// Retagging into `<p>` strips Mozilla-noise attributes that shouldn't
  /// survive into readable output: purely-numeric auto-generated ids, and
  /// `data-media-type`/`data-media-meta` left over from media placeholders.
  /// Canonical implementation shared by `ArticleCleaner` and `ContentExtractor`
  /// (distinct from the simpler, generic `setTagName` above, which has none
  /// of this `<p>`-specific stripping).
  static func setNodeTag(_ element: Element, newTag: String) throws -> Element {
    let normalizedTag = newTag.lowercased()
    let newElement = try setTagName(element, newTag: normalizedTag)
    if normalizedTag == "p" {
      let idValue = element.id().trimmingCharacters(in: .whitespacesAndNewlines)
      if idValue.range(of: "^[0-9]{6,}$", options: [.regularExpression]) != nil {
        try newElement.removeAttr("id")
      }

      // Media placeholders can be retagged into paragraphs.
      // Strip non-content media metadata attributes to match Mozilla output.
      let hasMediaType = element.hasAttr("data-media-type")
      let hasMediaMeta = element.hasAttr("data-media-meta")
      if hasMediaType || hasMediaMeta {
        try newElement.removeAttr("data-media-type")
        try newElement.removeAttr("data-media-meta")
      }
    }
    return newElement
  }

  /// Link density = length of link text / total text length.
  /// Hash URLs (`#...`) count at a reduced 0.3 weight, matching upstream's
  /// treatment of in-page anchor links as less "linky" than real navigation.
  /// Canonical implementation shared by `ArticleCleaner`, `ContentExtractor`,
  /// `Readability.prepDocument`, and `NodeScoringManager`.
  static func getLinkDensity(_ element: Element, knownTextLength: Int? = nil) throws -> Double {
    let textLength = try knownTextLength ?? getInnerText(element).count
    if textLength == 0 {
      return 0
    }

    let links = try element.select("a")
    var linkLength = 0.0
    for link in links {
      let href = (try? link.attr("href")) ?? ""
      let coefficient = href.hasPrefix("#") ? 0.3 : 1.0
      try linkLength += Double(getInnerText(link).count) * coefficient
    }

    return linkLength / Double(textLength)
  }

  /// Preserve a figure's inner wrapper div rather than letting later cleanup
  /// collapse it into a bare `<p>`. `hasFigureAncestor` is computed by the
  /// caller since `ArticleCleaner` and `ContentExtractor` each run at a
  /// different pipeline stage with their own (deliberately unlimited-depth)
  /// ancestor search.
  ///
  /// Canonical implementation shared by `ArticleCleaner` and `ContentExtractor`,
  /// which had quietly diverged: only `ContentExtractor` recognized the
  /// `aspectRatioPlaceholder` class used by some lazy-loading layouts to
  /// reserve image space. That check is a real, site-independent signal, so
  /// it now applies at both pipeline stages.
  static func shouldPreserveFigureImageWrapper(_ element: Element, hasFigureAncestor: Bool) -> Bool {
    guard hasFigureAncestor else { return false }
    let hasImageMedia = ((try? element.select("img, picture").isEmpty()) == false)
    guard hasImageMedia else { return false }

    let className = ((try? element.className()) ?? "").lowercased()
    if className.contains("aspectratioplaceholder") {
      return true
    }

    // Preserve single-child figure wrappers to avoid collapsing image-only
    // figure structure into a bare <p> in late cleanup.
    if let parent = element.parent(),
       parent.tagName().lowercased() == "figure",
       parent.children().count == 1
    {
      return true
    }

    // Preserve wrappers that carry explicit syndicated-media metadata.
    let contenteditable = ((try? element.attr("contenteditable")) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let syndicationRights = ((try? element.attr("data-syndicationrights")) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if !contenteditable.isEmpty || !syndicationRights.isEmpty {
      return true
    }

    // Also preserve wrappers when parent figure declares syndicated media metadata.
    if let parent = element.parent(), parent.tagName().lowercased() == "figure" {
      let figureContentEditable = ((try? parent.attr("contenteditable")) ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()
      let figureSyndicationRights = ((try? parent.attr("data-syndicationrights")) ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      if figureContentEditable == "false" || !figureSyndicationRights.isEmpty {
        return true
      }
    }

    return false
  }

  /// Runs a CSS selector under `root` and excludes `root` itself from the
  /// results (by reference identity), since SwiftSoup's `select` includes the
  /// context element itself when it matches the selector — unlike a browser's
  /// `querySelectorAll`, which only searches descendants.
  static func selectExcludingRoot(_ selector: String, in root: Element) throws -> [Element] {
    try root.select(selector).array().filter { $0 !== root }
  }

  /// Set element tag name by replacing the element
  static func setTagName(_ element: Element, newTag: String) throws -> Element {
    let doc = element.ownerDocument() ?? Document("")
    let replacement = try doc.createElement(newTag.lowercased())
    try copyAttributes(from: element, to: replacement)
    while let firstChild = element.getChildNodes().first {
      try replacement.appendChild(firstChild)
    }
    try element.replaceWith(replacement)
    return replacement
  }

  /// Copy all attributes from source to target.
  static func copyAttributes(from source: Element, to target: Element) throws {
    if let attributes = source.getAttributes() {
      for attr in attributes {
        try target.attr(attr.getKey(), attr.getValue())
      }
    }
  }

  /// Clone all child nodes from source into target preserving node order.
  static func cloneChildNodes(from source: Element, to target: Element, in doc: Document) throws {
    for node in source.getChildNodes() {
      if let childElement = node as? Element {
        let childClone = try cloneElement(childElement, in: doc)
        try target.appendChild(childClone)
      } else if let textNode = node as? TextNode {
        // Preserve original whitespace; TextNode.text() normalizes spaces.
        let textClone = TextNode(textNode.getWholeText(), doc.location())
        try target.appendChild(textClone)
      }
    }
  }

  /// Clone an element into document context
  /// Preserves the original order of child nodes (elements and text)
  /// - Parameters:
  ///   - element: Element to clone
  ///   - doc: Document for creating the clone
  /// - Returns: Cloned element with proper document ownership
  static func cloneElement(_ element: Element, in doc: Document) throws -> Element {
    let clone = try doc.createElement(element.tagName())
    try copyAttributes(from: element, to: clone)
    try cloneChildNodes(from: element, to: clone, in: doc)

    return clone
  }

  /// Only compare siblings selected by a site rule. Matching a URL alone
  /// would lose different captions, alt text and links to the original.
  static func removeDuplicateChildren(of parent: Element, matching matches: (Element) throws -> Bool) throws {
    var previous: Element?
    for node in parent.getChildNodes() {
      if let text = node as? TextNode, text.isBlank() {
        continue
      }
      guard let child = node as? Element, try matches(child) else {
        previous = nil
        continue
      }
      if let previous, try previous.outerHtml() == child.outerHtml() {
        try child.remove()
      } else {
        previous = child
      }
    }
  }
}
