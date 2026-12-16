// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
@testable import Readability
import SwiftSoup

/// DOM comparison utility for Mozilla compatibility assertions.
enum DOMComparator {
  private struct Entry {
    let node: Node
    let depth: Int
    let text: String?

    var path: String {
      InspectionDOMHelpers.nodePath(node)
    }
  }

  /// A preorder traversal with depth encodes sibling and parent boundaries.
  /// Compare the first differing entry so long articles remain easy to debug.
  static func compare(_ actualHTML: String, _ expectedHTML: String) -> (isEqual: Bool, diff: String) {
    do {
      let actual = try entries(in: SwiftSoup.parse(actualHTML))
      let expected = try entries(in: SwiftSoup.parse(expectedHTML))
      for (lhs, rhs) in zip(actual, expected) {
        if let message = mismatch(lhs, rhs) {
          return (false, "\(message). Expected path: \(rhs.path). Actual path: \(lhs.path).")
        }
      }
      if actual.count != expected.count {
        let index = min(actual.count, expected.count)
        let extra = actual.count > expected.count ? actual[index] : expected[index]
        return (false, "Node count mismatch at \(extra.path). Expected \(expected.count), got \(actual.count).")
      }
      return (true, "DOM structures match")
    } catch {
      return (false, "DOM comparison error: \(error)")
    }
  }

  private static func mismatch(_ lhs: Entry, _ rhs: Entry) -> String? {
    guard lhs.depth == rhs.depth, lhs.node.nodeName() == rhs.node.nodeName() else {
      return "Structure mismatch at depth \(lhs.depth), expected \(rhs.depth)"
    }
    if lhs.text != rhs.text {
      return "Text mismatch. Expected '\(preview(rhs.text ?? ""))', got '\(preview(lhs.text ?? ""))'"
    }
    guard let a = lhs.node as? Element, let b = rhs.node as? Element else { return nil }
    let actual = attributesForNode(a)
    let expected = attributesForNode(b)
    if actual != expected {
      let names = Set(actual.keys).union(expected.keys).filter { actual[$0] != expected[$0] }
      return "Attribute mismatch: \(names.sorted().joined(separator: ", "))"
    }
    return nil
  }

  private static func entries(in root: Node) -> [Entry] {
    var entries: [Entry] = []
    var hasInlineContent = false
    var pendingSpace = false

    func visit(_ node: Node, depth: Int, verbatim: Bool) {
      if let leaf = node as? TextNode {
        let raw = leaf.getWholeText().replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var text = raw
        if !verbatim {
          text = ""
          for scalar in raw.unicodeScalars {
            switch scalar.value {
            case 9, 10, 12, 13, 32:
              pendingSpace = hasInlineContent
            default:
              if pendingSpace {
                text.append(" ")
              }
              text.unicodeScalars.append(scalar)
              hasInlineContent = true
              pendingSpace = false
            }
          }
        }
        if !text.isEmpty {
          entries.append(Entry(node: node, depth: depth, text: text))
        }
        return
      }

      let tag = node.nodeName().lowercased()
      let boundary = (node as? Element)?.isBlock() == true || tag == "br"
      if boundary {
        hasInlineContent = false
        pendingSpace = false
      }
      entries.append(Entry(node: node, depth: depth, text: nil))
      for child in node.getChildNodes() {
        visit(child, depth: depth + 1, verbatim: verbatim || tag == "pre" || tag == "textarea")
      }
      if boundary {
        hasInlineContent = false
        pendingSpace = false
      }
    }

    visit(root, depth: 0, verbatim: false)
    return entries
  }

  private static func attributesForNode(_ element: Element) -> [String: String] {
    var attrs: [String: String] = [:]
    guard let attributes = element.getAttributes() else { return attrs }

    for attr in attributes {
      let key = attr.getKey()
      if isValidXMLAttributeName(key) {
        attrs[key] = normalizedAttributeValue(attr.getValue(), forKey: key)
      }
    }
    return attrs
  }

  private static func normalizedAttributeValue(_ value: String, forKey key: String) -> String {
    if htmlBooleanAttributeNames.contains(key.lowercased()) {
      return ""
    }
    return value
  }

  private static let htmlBooleanAttributeNames: Set<String> = [
    "allowfullscreen",
    "async",
    "autofocus",
    "autoplay",
    "checked",
    "controls",
    "default",
    "defer",
    "disabled",
    "formnovalidate",
    "hidden",
    "inert",
    "ismap",
    "itemscope",
    "loop",
    "multiple",
    "muted",
    "nomodule",
    "novalidate",
    "open",
    "playsinline",
    "readonly",
    "required",
    "reversed",
    "selected"
  ]

  private static func isValidXMLAttributeName(_ name: String) -> Bool {
    let pattern = "^[A-Za-z_][A-Za-z0-9._:-]*$"
    return name.range(of: pattern, options: .regularExpression) != nil
  }

  private static func preview(_ text: String, limit: Int = 80) -> String {
    let prefix = text.prefix(limit)
    let visible = String(prefix)
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\t", with: "\\t")
      .replacingOccurrences(of: " ", with: "·")
      .replacingOccurrences(of: "\u{A0}", with: "\\u{A0}")
      .replacingOccurrences(of: "\n", with: "\\n")
    return prefix.endIndex == text.endIndex ? visible : visible + "..."
  }
}
