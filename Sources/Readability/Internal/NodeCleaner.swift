// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Node cleaner for removing noise elements during article extraction
/// Mirrors Mozilla Readability.js cleanup functionality
struct NodeCleaner {
  private let articleTitle: String
  private let rules: SiteRuleRegistry

  init(articleTitle: String = "", rules: SiteRuleRegistry = SiteRuleRegistry()) {
    self.articleTitle = articleTitle
    self.rules = rules
  }

  // MARK: - Unlikely Candidate Removal

  /// Remove unlikely candidate elements from the document
  /// - Parameters:
  ///   - element: Root element to clean
  ///   - stripUnlikelyCandidates: Whether to strip unlikely candidates (FLAG_STRIP_UNLIKELYS)
  /// - Throws: SwiftSoup errors
  func removeUnlikelyCandidates(from element: Element, stripUnlikelyCandidates: Bool) throws {
    guard stripUnlikelyCandidates else { return }

    var node: Element? = element

    while let current = node {
      let matchString = DOMHelpers.getClassAndId(current)

      // Check for unlikely candidates
      if shouldRemoveAsUnlikelyCandidate(current, matchString: matchString) {
        if let rescue = try rules.siblingExtraction(current, beforeRemoval: true) {
          try current.before(rescue.element)
        }
        node = DOMTraversal.removeAndGetNext(current)
        continue
      }

      // Check for unlikely ARIA roles
      if shouldRemoveByRole(current) {
        node = DOMTraversal.removeAndGetNext(current)
        continue
      }

      // Check for empty content elements
      if shouldRemoveEmptyElement(current) {
        node = DOMTraversal.removeAndGetNext(current)
        continue
      }

      node = DOMTraversal.getNextNode(current)
    }
  }

  /// Check if element should be removed as unlikely candidate
  private func shouldRemoveAsUnlikelyCandidate(_ element: Element, matchString: String) -> Bool {
    let tagName = element.tagName().uppercased()

    guard tagName != "BODY", tagName != "A",
          Configuration.unlikelyCandidates.contains(where: { matchString.contains($0) }),
          !Configuration.okMaybeItsACandidate.contains(where: { matchString.contains($0) }) else { return false }

    // Keep explicit schema.org article body containers.
    let itemprop = ((try? element.attr("itemprop")) ?? "").lowercased()
    if itemprop.contains("articlebody") {
      return false
    }

    // Site rules can protect structurally-legitimate content that collides
    // with a generic unlikely-candidate pattern (e.g. Firefox Nightly's
    // "#comments"/"#adjacent-posts" ids, The Verge's "newsletter-wrapper" class).
    if rules.shouldKeepUnlikelyCandidate(element) {
      return false
    }

    // Preserve structured footnote sections. Markdown/static-site generators
    // often use classes like "footnote" which collide with unlikely patterns,
    // but the contained ordered list and backrefs are part of the article body.
    let dataType = (try? element.attr("data-type").lowercased()) ?? ""
    if DOMHelpers.hasStructuredFootnotes(element, identity: matchString, dataType: dataType) ||
      (DOMHelpers.isShareControl(matchString) && DOMHelpers.containsArticleMedia(element))
    {
      return false
    }

    return !DOMTraversal.hasAncestorTag(element, tagName: "table", maxDepth: 3) &&
      !DOMTraversal.hasAncestorTag(element, tagName: "code", maxDepth: 3)
  }

  /// Check if element should be removed by ARIA role
  private func shouldRemoveByRole(_ element: Element) -> Bool {
    guard let role = try? element.attr("role").lowercased(), !role.isEmpty else {
      return false
    }

    return Configuration.unlikelyRoles.contains(role)
  }

  /// Check if element should be removed for being empty
  private func shouldRemoveEmptyElement(_ element: Element) -> Bool {
    let tagName = element.tagName().uppercased()

    // Only check specific container elements
    let checkableTags = ["DIV", "SECTION", "HEADER", "H1", "H2", "H3", "H4", "H5", "H6"]
    guard checkableTags.contains(tagName) else { return false }

    return DOMTraversal.isElementWithoutContent(element)
  }

  // MARK: - Byline Extraction

  struct BylineMatch {
    let text: String
    let removeContainer: Bool
  }

  func bylineMatch(in node: Element) throws -> BylineMatch? {
    let identity = DOMHelpers.getClassAndId(node)
    guard try node.attr("rel").lowercased() == "author" ||
      node.attr("itemprop").lowercased().contains("author") ||
      Configuration.bylinePatterns.contains(where: { identity.contains($0) }) else { return nil }

    let text = try node.text().trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, text.count < 100,
          !shouldRejectBylineNode(node, matchString: identity, text: text.lowercased()) else { return nil }

    let byline = stripTrailingDatelineTime(try authorText(in: node))
    guard !byline.isEmpty, !looksLikeURLText(byline) else { return nil }
    return try BylineMatch(text: byline, removeContainer: !rules.shouldKeepBylineContainer(node))
  }

  private func authorText(in node: Element) throws -> String {
    if let name = findItemPropNameNode(startingAt: node) {
      let value = try name.text().trimmingCharacters(in: .whitespacesAndNewlines)
      if !value.isEmpty {
        return value
      }
    }
    // Preserve original spacing and a leading "By" in non-structured bylines.
    let raw = DOMHelpers.rawText(in: node).trimmingCharacters(in: .whitespacesAndNewlines)
    if raw.lowercased().hasPrefix("by ") {
      return raw
    }
    return findAuthorLinkText(startingAt: node) ?? raw
  }

  /// Find child node with itemprop="name"
  private func findItemPropNameNode(startingAt node: Element) -> Element? {
    // First check the node itself
    let nodeItemprop = (try? node.attr("itemprop").lowercased()) ?? ""
    if nodeItemprop.contains("name") {
      return node
    }

    // Then search children
    var current: Element? = DOMTraversal.getNextNode(node)
    let endOfSearchMarker = DOMTraversal.getNextNode(node, ignoreSelfAndKids: true)

    while let element = current, element !== endOfSearchMarker {
      let itemprop = (try? element.attr("itemprop").lowercased()) ?? ""
      if itemprop.contains("name") {
        return element
      }
      current = DOMTraversal.getNextNode(current)
    }

    return nil
  }

  /// Prefer explicit author link text when byline containers also include role/title text.
  private func findAuthorLinkText(startingAt node: Element) -> String? {
    let selectors = [
      "a[rel=author]",
      "a.author-link",
      "a[class*=author-link]",
      "a[href*=\"/author/\"]"
    ]

    for selector in selectors {
      guard let candidate = (try? node.select(selector).first()) ?? nil else {
        continue
      }
      let text = (try? candidate.text().trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
      if !text.isEmpty, !looksLikeURLText(text) {
        return text
      }
    }
    return nil
  }

  private func shouldRejectBylineNode(_ node: Element, matchString: String, text: String) -> Bool {
    if isWithinCommentsContainer(node, identity: matchString) {
      return true
    }
    if DOMTraversal.hasAncestorTag(node, tagName: "pre") {
      return true
    }
    let nodeID = node.id().trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if nodeID.hasPrefix("ref-") {
      return true
    }
    let nodeName = ((try? node.attr("name")) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
    if nodeName.hasPrefix("ref-") {
      return true
    }
    if matchString.contains("user-bylines") || matchString.contains("byline__title") {
      return true
    }
    let hasRoleTitle = (try? node.select(".byline__title, [class*=byline__title], [class*=author-bio]").isEmpty()) == false
    if hasRoleTitle {
      return true
    }
    return text.contains("buzzfeed news reporter") || text.contains("promoted by")
  }

  private func isWithinCommentsContainer(_ node: Element, identity: String) -> Bool {
    if DOMTraversal.hasAncestorTag(node, tagName: "div", maxDepth: 8, filter: { ancestor in
      ancestor.id().trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "comments"
    }) {
      return true
    }
    if DOMTraversal.hasAncestorTag(node, tagName: "li", maxDepth: 8, filter: { ancestor in
      ancestor.id().trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("comment-")
    }) {
      return true
    }
    return identity.contains("comment-") || identity.contains("comments")
  }

  private func looksLikeURLText(_ text: String) -> Bool {
    let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if normalized.hasPrefix("http://") || normalized.hasPrefix("https://") {
      return true
    }
    if normalized.contains("facebook.com/") || normalized.contains("twitter.com/") {
      return true
    }
    return false
  }

  private func stripTrailingDatelineTime(_ text: String) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.lowercased().contains("updated") {
      return trimmed
    }
    let patterns = [
      "\\s+\\d{1,2}:\\d{2}\\s*(?:a\\.m\\.|p\\.m\\.|am|pm)\\s*(?:[A-Z]{1,5})?$",
      "\\s+\\d{1,2}:\\d{2}\\s*(?:ET|PT|CT|GMT|UTC)$"
    ]
    for pattern in patterns {
      if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        let stripped = regex.stringByReplacingMatches(in: trimmed, options: [], range: range, withTemplate: "")
          .trimmingCharacters(in: .whitespacesAndNewlines)
        if stripped != trimmed, !stripped.isEmpty {
          return stripped
        }
      }
    }
    return trimmed
  }

  // MARK: - Header Duplicate Title Detection

  /// Check if a header (H1/H2) duplicates the article title
  /// - Parameter node: Element to check
  /// - Returns: True if header duplicates title and should be removed
  func headerDuplicatesTitle(_ node: Element) -> Bool {
    let tagName = node.tagName().uppercased()

    // Only check H1 and H2
    guard tagName == "H1" || tagName == "H2" else { return false }

    // Section headings commonly use IDs for anchor links; they should not be
    // treated as duplicated article titles.
    if tagName == "H2",
       !node.id().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    {
      return false
    }

    let heading = (try? node.text())?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

    return textSimilarity(articleTitle, heading) > 0.75
  }

  // MARK: - Text Similarity

  /// Calculate text similarity between two strings
  /// Returns 1.0 for identical text, 0.0 for completely different
  /// Based on Mozilla's _textSimilarity
  func textSimilarity(_ textA: String, _ textB: String) -> Double {
    let tokensA = tokenize(textA)
    let tokensB = tokenize(textB)

    guard !tokensA.isEmpty, !tokensB.isEmpty else { return 0 }

    // Find tokens unique to B
    let uniqueTokensB = tokensB.filter { !tokensA.contains($0) }

    let tokensBString = tokensB.joined(separator: " ")
    let uniqueBString = uniqueTokensB.joined(separator: " ")

    guard !tokensBString.isEmpty else { return 1.0 }

    let distanceB = Double(uniqueBString.count) / Double(tokensBString.count)
    return 1.0 - distanceB
  }

  /// Tokenize text for similarity comparison
  private func tokenize(_ text: String) -> [String] {
    text
      .lowercased()
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty }
  }
}
