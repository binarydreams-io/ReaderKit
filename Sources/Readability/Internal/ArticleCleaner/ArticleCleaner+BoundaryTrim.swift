// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// Trimming of non-content residue from the leading and trailing edges of
/// the extracted article after all other cleanup stages have run.
extension ArticleCleaner {
  /// Content-bearing element tags that always stop boundary trimming,
  /// even if they appear empty (e.g. an empty `<figure>` or `<ul>` at
  /// the edge of the article is preserved).
  private static let meaningfulContentTags: Set<String> = [
    "img", "picture", "video", "audio", "svg",
    "figure", "table", "ul", "ol", "blockquote", "pre", "code", "iframe",
    "object", "embed", "canvas", "math",
    "article"
  ]

  /// Container tags that boundary trimming may recurse into.
  /// These are structural wrappers that can harbour trailing/leading
  /// residue *inside* themselves even when the wrapper itself is not
  /// removable.
  private static let boundaryContainerTags: Set<String> = [
    "div", "section", "aside", "header", "footer",
    "article", "main"
  ]

  /// Structural wrapper tags that may be removed entirely when all
  /// their descendants are boundary residue. This is a subset of
  /// `boundaryContainerTags` — tags such as `article` and `main` are
  /// recursed into but never deleted as empty husks.
  private static let removableWrapperTags: Set<String> = [
    "div", "section", "aside", "header", "footer"
  ]

  /// Trims non-content residue from the leading and trailing boundaries
  /// of the extracted article. This pass runs after all other cleanup
  /// stages because residue often appears only once surrounding content
  /// blocks (ads, nav, subscribe) have been removed.
  ///
  /// The pass only touches the article edges and stops as soon as it
  /// encounters meaningful content. Internal separators are preserved.
  func trimBoundaryNonContent(_ root: Element) throws {
    var changed: Bool
    repeat {
      let leading = try trim(.leading, from: root)
      let trailing = try trim(.trailing, from: root)
      changed = leading || trailing
    } while changed
  }

  private enum Edge {
    case leading, trailing

    func node(in element: Element) -> Node? {
      let children = element.getChildNodes()
      return self == .leading ? children.first : children.last
    }
  }

  /// Follow just one edge. The opposite edge of a nested wrapper may
  /// contain a separator inside the article.
  private func trim(_ edge: Edge, from element: Element) throws -> Bool {
    var changed = false
    while let node = edge.node(in: element) {
      if let wrapper = node as? Element, Self.boundaryContainerTags.contains(wrapper.tagName()) {
        if try trim(edge, from: wrapper) {
          changed = true
        }
        guard Self.removableWrapperTags.contains(wrapper.tagName()), !hasContent(wrapper) else { break }
      } else if !isDirectResidue(node) {
        break
      }
      try node.remove()
      changed = true
    }
    return changed
  }

  /// Only trim known residue directly. An empty arbitrary tag can still
  /// carry an anchor or an attribute with meaning to the caller.
  private func isDirectResidue(_ node: Node) -> Bool {
    if node is TextNode || node is Comment {
      return !hasContent(node)
    }
    guard let element = node as? Element else { return false }
    switch element.tagName().lowercased() {
    case "hr", "br": return true
    case "p", "h1", "h2", "h3", "h4", "h5", "h6": return !hasContent(element)
    default: return false
    }
  }

  private func hasContent(_ node: Node) -> Bool {
    switch node {
    case let text as TextNode:
      !text.getWholeText().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    case let element as Element:
      Self.meaningfulContentTags.contains(element.tagName().lowercased()) || element.getChildNodes().contains(where: hasContent)
    case is Comment:
      false
    default:
      true
    }
  }
}
