// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// DOM traversal utilities for Readability
/// Mirrors Mozilla Readability.js traversal functions
enum DOMTraversal {
  private static let phrasingTags = Set(Configuration.phrasingElements.map { $0.uppercased() })
  private static let phrasingContainerTags: Set<String> = ["A", "DEL", "INS"]

  /// Check if node is phrasing content (inline content).
  /// Canonical implementation shared by `ArticleCleaner`, `ContentExtractor`,
  /// and `Readability.prepDocument` — the tag sets are computed once here
  /// rather than being rebuilt on every call.
  static func isPhrasingContent(_ node: Node) -> Bool {
    // Text nodes are phrasing content
    if node is TextNode {
      return true
    }

    guard let element = node as? Element else { return false }

    let tagName = element.tagName().uppercased()

    // Direct phrasing elements
    if phrasingTags.contains(tagName) {
      return true
    }

    // A, DEL, INS are phrasing if all their children are phrasing
    if phrasingContainerTags.contains(tagName) {
      for child in element.children() where !isPhrasingContent(child) {
        return false
      }
      return true
    }

    return false
  }

  /// Get the next node in a depth-first traversal
  /// - Parameters:
  ///   - node: Current node
  ///   - ignoreSelfAndKids: If true, skip the current node and its children
  /// - Returns: Next node in traversal order, or nil if at end
  static func getNextNode(_ node: Element?, ignoreSelfAndKids: Bool = false) -> Element? {
    guard let node else { return nil }

    // First check for kids if those aren't being ignored
    if !ignoreSelfAndKids, let firstChild = node.children().first {
      return firstChild
    }

    // Then for siblings
    if let nextSibling = try? node.nextElementSibling() {
      return nextSibling
    }

    // And finally, move up the parent chain and find a sibling
    var current: Element? = node
    while let parent = current?.parent() {
      if let sibling = try? parent.nextElementSibling() {
        return sibling
      }
      current = parent
    }

    return nil
  }

  /// Remove a node and return the next node for traversal
  /// - Parameter node: Node to remove
  /// - Returns: Next node in traversal order
  @discardableResult
  static func removeAndGetNext(_ node: Element) -> Element? {
    let nextNode = getNextNode(node, ignoreSelfAndKids: true)
    try? node.remove()
    return nextNode
  }

  /// Get ancestors of a node up to a maximum depth
  /// - Parameters:
  ///   - node: Starting node
  ///   - maxDepth: Maximum number of ancestors to collect (0 = unlimited)
  /// - Returns: Array of ancestor elements, ordered from immediate parent to root
  static func getNodeAncestors(_ node: Element, maxDepth: Int = 0) -> [Element] {
    var ancestors: [Element] = []
    var current: Element? = node
    var depth = 0

    while let parent = current?.parent() {
      ancestors.append(parent)
      depth += 1
      if maxDepth > 0, depth >= maxDepth {
        break
      }
      current = parent
    }

    return ancestors
  }

  /// Check if a node has an ancestor with the given tag name
  /// - Parameters:
  ///   - node: Node to check
  ///   - tagName: Tag name to look for (case-insensitive)
  ///   - maxDepth: Maximum depth to search (0 = unlimited, default 3)
  ///   - filter: Optional filter function for the ancestor
  /// - Returns: True if matching ancestor found
  static func hasAncestorTag(
    _ node: Element,
    tagName: String,
    maxDepth: Int = 3,
    filter: ((Element) -> Bool)? = nil
  ) -> Bool {
    let upperTagName = tagName.uppercased()
    var current: Element? = node
    var depth = 0

    while let parent = current?.parent() {
      if maxDepth > 0, depth > maxDepth {
        return false
      }

      if parent.tagName().uppercased() == upperTagName {
        if let filter {
          if filter(parent) {
            return true
          }
        } else {
          return true
        }
      }

      depth += 1
      current = parent
    }

    return false
  }

  /// Check if a node has a single tag inside it
  /// - Parameters:
  ///   - element: Element to check
  ///   - tag: Tag name to look for (case-insensitive)
  /// - Returns: True if element has exactly one child with the given tag and no text content
  static func hasSingleTagInsideElement(_ element: Element, tag: String) -> Bool {
    let children = element.children()

    return children.count == 1 && children.first?.tagName().uppercased() == tag.uppercased()
      && element.textNodes().allSatisfy(isWhitespace)
  }

  private static let blockTags = Set(Configuration.divToPElements)

  static func hasChildBlockElement(_ element: Element) -> Bool {
    element.children().contains { blockTags.contains($0.tagName().uppercased()) || hasChildBlockElement($0) }
  }

  /// Group contiguous inline nodes once. Comments are invisible boundaries
  /// inside a run (some publishers put one between every word).
  static func wrapPhrasingContent(in element: Element) throws {
    let children = element.getChildNodes()
    var run: [Node] = []

    func finishRun(before next: Node?) throws {
      defer { run.removeAll(keepingCapacity: true) }
      var content = run[...]
      while let first = content.first, isWhitespace(first) {
        try first.remove()
        content = content.dropFirst()
      }
      while let last = content.last, isWhitespace(last) {
        try last.remove()
        content = content.dropLast()
      }
      guard !content.isEmpty else { return }
      let paragraph = try (element.ownerDocument() ?? Document("")).createElement("p")
      if let next {
        try next.before(paragraph)
      } else {
        try element.appendChild(paragraph)
      }
      for node in content {
        try paragraph.appendChild(node)
      }
    }

    for child in children {
      if child is Comment {
        try child.remove()
      } else if isPhrasingContent(child) {
        run.append(child)
      } else if !run.isEmpty {
        try finishRun(before: child)
      }
    }
    if !run.isEmpty {
      try finishRun(before: nil)
    }
  }

  /// Check if element has no meaningful content
  /// - Parameter node: Element to check
  /// - Returns: True if element has no text content or only contains br/hr elements
  static func isElementWithoutContent(_ node: Element) -> Bool {
    let textContent = (try? node.text()) ?? ""
    let trimmedText = textContent.trimmingCharacters(in: .whitespacesAndNewlines)

    // No text content
    if trimmedText.isEmpty {
      let children = node.children()

      // No children at all
      if children.isEmpty {
        return true
      }

      // Only br/hr elements
      let nonBreakChildren = children.filter { child in
        let tag = child.tagName().lowercased()
        return tag != "br" && tag != "hr"
      }

      return nonBreakChildren.isEmpty
    }

    return false
  }

  /// Check if node is a whitespace node (empty text or br element)
  /// - Parameter node: Node to check
  /// - Returns: True if node is whitespace
  static func isWhitespace(_ node: Node) -> Bool {
    if let textNode = node as? TextNode {
      return textNode.getWholeText().unicodeScalars.allSatisfy { [9, 10, 12, 13, 32].contains($0.value) }
    }
    if let element = node as? Element {
      return element.tagName().lowercased() == "br"
    }
    return false
  }
}
